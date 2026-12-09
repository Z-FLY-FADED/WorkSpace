import 'dart:math' as math;

import 'market_sessions.dart';

class DailyCandle {
  const DailyCandle._(
    this.date,
    this.day,
    this.open,
    this.close,
    this.high,
    this.low,
  );

  final String date;
  final DateTime day;
  final double open, close, high, low;

  List<Object> toJson() => [date, open, close, high, low];

  static List<DailyCandle> read(Object? value) {
    final byDate = <String, DailyCandle>{};
    if (value is List) {
      for (final row in value.whereType<List>()) {
        if (row.length < 5) continue;
        final date = row[0].toString();
        final parsed = DateTime.tryParse('${date}T00:00:00Z');
        if (parsed == null ||
            !parsed.toIso8601String().startsWith('${date}T')) {
          continue;
        }
        final open = marketPrice(row[1]);
        final close = marketPrice(row[2]);
        final high = marketPrice(row[3]);
        final low = marketPrice(row[4]);
        if (open == null ||
            close == null ||
            high == null ||
            low == null ||
            high < math.max(open, close) ||
            low > math.min(open, close)) {
          continue;
        }
        byDate[date] = DailyCandle._(date, parsed, open, close, high, low);
      }
    }
    return byDate.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  static List<DailyCandle> closed(
    Object? value,
    MarketSession market,
    DateTime at,
  ) => read(value).where((bar) => market.hasClosed(bar.day, at)).toList();
}

double? marketNumber(Object? value) {
  final number = double.tryParse(value?.toString() ?? '');
  return number != null && number.isFinite ? number : null;
}

double? marketPrice(Object? value) {
  final price = marketNumber(value);
  return price != null && price > 0 ? price : null;
}

enum StockObservation { preferred, cautious, pending, insufficient }

enum PriceAgreement { matches, missing, conflict }

class MarketSeries {
  const MarketSeries({this.tencent = const [], this.eastmoney = const []});

  final List<DailyCandle> tencent, eastmoney;

  factory MarketSeries.cached({
    required String id,
    required MarketSession market,
    required Map<String, dynamic> tencent,
    required Map<String, dynamic> tencentClosedThrough,
    required Map<String, dynamic> eastmoney,
    required DateTime now,
  }) {
    final through = tencentClosedThrough[id];
    return MarketSeries(
      tencent: through is String
          ? DailyCandle.closed(
              tencent[id],
              market,
              now,
            ).where((bar) => bar.date.compareTo(through) <= 0).toList()
          : const [],
      eastmoney: DailyCandle.closed(eastmoney[id], market, now),
    );
  }

  bool get _usesTencent {
    if (eastmoney.isEmpty) return true;
    if (tencent.isEmpty) return false;
    final order = tencent.last.date.compareTo(eastmoney.last.date);
    return order > 0 || (order == 0 && tencent.length >= eastmoney.length);
  }

  List<DailyCandle> get bars => _usesTencent ? tencent : eastmoney;

  String get sourceLabel => _usesTencent ? '腾讯行情' : '东方财富';

  PriceAgreement agreement(Iterable<DailyCandle> window) {
    final other = {
      for (final bar in (_usesTencent ? eastmoney : tencent))
        bar.date: bar.close,
    };
    var missing = false;
    for (final bar in window) {
      final comparison = other[bar.date];
      if (comparison == null) {
        missing = true;
      } else if ((comparison - bar.close).abs() /
              math.max(comparison, bar.close) >
          .01) {
        return PriceAgreement.conflict;
      }
    }
    return missing ? PriceAgreement.missing : PriceAgreement.matches;
  }
}

class StockReview {
  const StockReview(this.observation, this.evidence);

  final StockObservation observation;
  final String evidence;
}

StockReview stockReview({
  required MarketSession market,
  required MarketSeries stock,
  required MarketSeries benchmark,
  required DateTime now,
}) {
  final bars = stock.bars;
  final index = benchmark.bars;
  if (bars.length < 21 || index.length < 21) {
    return StockReview(
      StockObservation.insufficient,
      '需要个股和${market.benchmark}各至少 21 根已收盘日线。',
    );
  }
  final end = index.last;
  if (_outOfDate(end, now) || bars.last.date != end.date) {
    return StockReview(
      StockObservation.pending,
      '个股与${market.benchmark}的近期收盘日期待对齐。',
    );
  }
  final baseline = index.sublist(index.length - 21);
  final sameSessions = _align(bars, baseline);
  if (sameSessions.length < baseline.length) {
    return const StockReview(
      StockObservation.insufficient,
      '近 21 个基准交易日的个股日线不完整。',
    );
  }
  final tickerAgreement = stock.agreement(sameSessions);
  final indexAgreement = benchmark.agreement(baseline);
  if (tickerAgreement == PriceAgreement.conflict ||
      indexAgreement == PriceAgreement.conflict) {
    return const StockReview(
      StockObservation.pending,
      '同交易日收盘价的两源差异超过 1%，等待核验。',
    );
  }
  if (tickerAgreement == PriceAgreement.missing ||
      indexAgreement == PriceAgreement.missing) {
    return const StockReview(StockObservation.pending, '等待另一来源补齐同交易日收盘价。');
  }

  final ma5 = _meanClose(sameSessions, 5);
  final ma20 = _meanClose(sameSessions, 20);
  final trending = sameSessions.last.close > ma20 && ma5 > ma20;
  final relative = (_return(sameSessions) - _return(baseline)) * 100;
  final range = _normalizedRange(sameSessions, 14);
  final preferred = trending && relative > 0 && range <= 5;
  return StockReview(
    preferred ? StockObservation.preferred : StockObservation.cautious,
    '${end.date} 收盘 · ${market.benchmark}\n'
    '${trending ? '收盘价和 MA5 均高于 MA20' : '均线趋势条件未同时满足'}\n'
    '20 日相对收益 ${relative.toStringAsFixed(2)} 个百分点\n'
    'NATR(14) ${range.toStringAsFixed(2)}% · 观察阈值 5% · 两源已核验',
  );
}

enum MarketMood { strong, mixed, weak, pending, insufficient }

class MarketBreadth {
  const MarketBreadth({
    required this.mood,
    required this.total,
    this.date,
    this.up = 0,
    this.flat = 0,
    this.down = 0,
    this.aboveAverage = 0,
    this.trendCoverage = 0,
    this.benchmarkAboveAverage,
    this.scope = '目录样本',
    this.source,
  });

  final MarketMood mood;
  final String scope;
  final String? date, source;
  final int total, up, flat, down, aboveAverage, trendCoverage;
  final bool? benchmarkAboveAverage;
  int get coverage => up + flat + down;

  factory MarketBreadth.scored({
    required String date,
    required int total,
    required int up,
    required int flat,
    required int down,
    required int aboveAverage,
    required int trendCoverage,
    required bool? benchmarkAboveAverage,
    required bool pending,
    String scope = '目录样本',
    String? source,
  }) {
    final coverage = up + flat + down;
    final minimum = math.max(3, (total + 1) ~/ 2);
    var mood = MarketMood.insufficient;
    if (pending) {
      mood = MarketMood.pending;
    } else if (coverage >= minimum &&
        trendCoverage >= minimum &&
        benchmarkAboveAverage != null) {
      final netBreadth = (up - down) / coverage;
      final trendShare = aboveAverage / trendCoverage;
      mood = switch ((netBreadth, trendShare, benchmarkAboveAverage)) {
        (>= .20, >= .60, true) => MarketMood.strong,
        (<= -.20, <= .40, false) => MarketMood.weak,
        _ => MarketMood.mixed,
      };
    }
    return MarketBreadth(
      mood: mood,
      date: date,
      total: total,
      up: up,
      flat: flat,
      down: down,
      aboveAverage: aboveAverage,
      trendCoverage: trendCoverage,
      benchmarkAboveAverage: benchmarkAboveAverage,
      scope: scope,
      source: source,
    );
  }
}

MarketBreadth marketBreadth({
  required List<MarketSeries> stocks,
  required MarketSeries benchmark,
  required DateTime now,
}) {
  final index = benchmark.bars;
  if (index.length < 2) {
    return MarketBreadth(mood: MarketMood.insufficient, total: stocks.length);
  }
  final end = index.last;
  final pair = index.sublist(index.length - 2);
  final window = index.length >= 20
      ? index.sublist(index.length - 20)
      : const <DailyCandle>[];
  final benchmarkAbove = window.isEmpty
      ? null
      : end.close > _meanClose(window, 20);
  var up = 0, flat = 0, down = 0, trendCoverage = 0, above = 0;
  var newerStocks = false;
  for (final stock in stocks) {
    final bars = stock.bars;
    if (bars.isEmpty) continue;
    if (bars.last.date.compareTo(end.date) > 0) newerStocks = true;
    final aligned = _align(bars, pair);
    if (aligned.length < 2 ||
        stock.agreement(aligned) == PriceAgreement.conflict) {
      continue;
    }
    final change = aligned.last.close.compareTo(aligned.first.close);
    if (change > 0) {
      up++;
    } else if (change < 0) {
      down++;
    } else {
      flat++;
    }
    final alignedTrend = _align(bars, window);
    if (alignedTrend.length == 20 &&
        stock.agreement(alignedTrend) != PriceAgreement.conflict) {
      trendCoverage++;
      if (alignedTrend.last.close > _meanClose(alignedTrend, 20)) above++;
    }
  }
  return MarketBreadth.scored(
    total: stocks.length,
    date: end.date,
    up: up,
    flat: flat,
    down: down,
    aboveAverage: above,
    trendCoverage: trendCoverage,
    benchmarkAboveAverage: benchmarkAbove,
    pending:
        _outOfDate(end, now) ||
        newerStocks ||
        benchmark.agreement(window.isEmpty ? pair : window) ==
            PriceAgreement.conflict,
  );
}

bool? benchmarkAboveAverageOn(MarketSeries benchmark, DateTime day) {
  final bars = benchmark.bars.where((bar) => !bar.day.isAfter(day)).toList();
  if (bars.length < 20 || bars.last.day != day) return null;
  final window = bars.sublist(bars.length - 20);
  if (benchmark.agreement(window) == PriceAgreement.conflict) return null;
  return bars.last.close > _meanClose(window, 20);
}

bool _outOfDate(DailyCandle bar, DateTime now) =>
    now.toUtc().difference(bar.day) >= const Duration(days: 8);

List<DailyCandle> _align(List<DailyCandle> bars, List<DailyCandle> sessions) {
  final byDate = {for (final bar in bars) bar.date: bar};
  return sessions
      .map((session) => byDate[session.date])
      .whereType<DailyCandle>()
      .toList();
}

double _meanClose(List<DailyCandle> bars, int length) =>
    bars.reversed.take(length).fold<double>(0, (sum, bar) => sum + bar.close) /
    length;

double _return(List<DailyCandle> bars) =>
    bars.last.close / bars.first.close - 1;

double _normalizedRange(List<DailyCandle> bars, int length) {
  // LEAN's NATR uses the simple mean of True Range divided by the latest close.
  var sum = 0.0;
  for (var i = bars.length - length; i < bars.length; i++) {
    final bar = bars[i], prior = bars[i - 1].close;
    sum += math.max(bar.high, prior) - math.min(bar.low, prior);
  }
  return sum / length / bars.last.close * 100;
}
