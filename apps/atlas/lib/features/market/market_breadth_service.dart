import 'dart:async';

import 'package:http/http.dart' as http;

import '../planning/planning.dart' show jsonObject;
import 'market_analysis.dart';
import 'market_http.dart';
import 'market_sessions.dart';
import 'quote_service.dart';

enum MainlandBreadthSource {
  dateData('沪深京 A 股', 'DateData'),
  ashareApi('A 股涨跌统计', 'A 股数据 API');

  const MainlandBreadthSource(this.scope, this.label);
  final String scope, label;
}

class MainlandBreadthSnapshot {
  const MainlandBreadthSnapshot._({
    required this.day,
    required this.source,
    required this.total,
    required this.up,
    required this.flat,
    required this.down,
    this.aboveAverage,
    this.benchmarkAboveAverage,
    this.benchmarkDay,
  });

  final DateTime day;
  final MainlandBreadthSource source;
  final int total, up, flat, down;
  final int? aboveAverage;
  final bool? benchmarkAboveAverage;
  final DateTime? benchmarkDay;

  bool get complete => aboveAverage != null && benchmarkAboveAverage != null;
  String get date => _isoDay(day);

  MarketBreadth evaluate(DateTime now, {DateTime? catalogBenchmarkDay}) =>
      MarketBreadth.scored(
        date: date,
        total: total,
        up: up,
        flat: flat,
        down: down,
        aboveAverage: aboveAverage ?? 0,
        trendCoverage: aboveAverage == null ? 0 : total,
        benchmarkAboveAverage: benchmarkAboveAverage,
        pending:
            (benchmarkDay?.isAfter(day) ?? false) ||
            (catalogBenchmarkDay?.isAfter(day) ?? false) ||
            now.toUtc().difference(day) >= const Duration(days: 8),
        scope: source.scope,
        source: source.label,
      );

  MainlandBreadthSnapshot preferTo(MainlandBreadthSnapshot? current) {
    if (current == null) return this;
    final order = day.compareTo(current.day);
    if (order > 0) return this;
    if (order < 0) return current;

    final preferred = _quality >= current._quality ? this : current;
    final other = identical(preferred, this) ? current : this;
    final otherBenchmarkDay = other.benchmarkDay;
    if (otherBenchmarkDay == null ||
        (preferred.benchmarkDay?.isBefore(otherBenchmarkDay) == false)) {
      return preferred;
    }
    return MainlandBreadthSnapshot._(
      day: preferred.day,
      source: preferred.source,
      total: preferred.total,
      up: preferred.up,
      flat: preferred.flat,
      down: preferred.down,
      aboveAverage: preferred.aboveAverage,
      benchmarkAboveAverage: preferred.benchmarkAboveAverage,
      benchmarkDay: otherBenchmarkDay,
    );
  }

  int get _quality =>
      (aboveAverage == null ? 0 : 4) +
      (source == MainlandBreadthSource.dateData ? 2 : 0) +
      (benchmarkAboveAverage == null ? 0 : 1);

  MainlandBreadthSnapshot _withTrend(int? above, MarketSeries benchmark) =>
      MainlandBreadthSnapshot._(
        day: day,
        source: source,
        total: total,
        up: up,
        flat: flat,
        down: down,
        aboveAverage: above,
        benchmarkAboveAverage: benchmarkAboveAverageOn(benchmark, day),
        benchmarkDay: benchmark.bars.lastOrNull?.day,
      );

  Map<String, Object?> toJson() => {
    'date': date,
    'source': source.name,
    'total': total,
    'up': up,
    'flat': flat,
    'down': down,
    'above_average': aboveAverage,
    'benchmark_above_average': benchmarkAboveAverage,
    'benchmark_date': benchmarkDay == null ? null : _isoDay(benchmarkDay!),
  };

  static MainlandBreadthSnapshot? fromJson(Object? value, DateTime now) {
    final row = jsonObject(value);
    final source = MainlandBreadthSource.values
        .where((source) => source.name == row['source'])
        .firstOrNull;
    return source == null ? null : _read(row, source, now);
  }

  static MainlandBreadthSnapshot? _read(
    Map<String, dynamic> row,
    MainlandBreadthSource source,
    DateTime at,
  ) {
    final day = _parseDay(row['date']);
    final benchmarkDay = _parseDay(row['benchmark_date']);
    final total = _count(row['total']);
    final up = _count(row['up']);
    final flat = _count(row['flat']);
    final down = _count(row['down']);
    final above = _count(row['above_average']);
    final benchmark = row['benchmark_above_average'];
    if (day == null ||
        !MarketSession.mainland.hasClosed(day, at.toUtc()) ||
        // These feeds report a market universe with thousands of listings.
        total == null ||
        total < 1000 ||
        up == null ||
        flat == null ||
        down == null ||
        up + flat + down > total ||
        up + flat + down == 0) {
      return null;
    }
    return MainlandBreadthSnapshot._(
      day: day,
      source: source,
      total: total,
      up: up,
      flat: flat,
      down: down,
      aboveAverage:
          source == MainlandBreadthSource.dateData &&
              above != null &&
              above <= total
          ? above
          : null,
      benchmarkAboveAverage: benchmark is bool ? benchmark : null,
      benchmarkDay:
          benchmarkDay != null &&
              MarketSession.mainland.hasClosed(benchmarkDay, at.toUtc())
          ? benchmarkDay
          : null,
    );
  }
}

DateTime lastPossibleMainlandClose(DateTime now) {
  final utc = now.toUtc();
  final china = utc.add(const Duration(hours: 8));
  var day = DateTime.utc(china.year, china.month, china.day);
  while (!MarketSession.mainland.hasClosed(day, utc)) {
    day = day.subtract(const Duration(days: 1));
  }
  return day;
}

class MarketBreadthService {
  static Future<MainlandBreadthSnapshot?> fetch(
    DateTime collectedAt, {
    http.Client? client,
  }) async {
    final session = client ?? http.Client();
    final started = collectedAt.toUtc();
    try {
      final (daily, benchmark) = await (
        _dateDataCounts(session, started),
        QuoteService.fetchBenchmark(MarketSession.mainland, session, started),
      ).wait;
      final latestBenchmark = benchmark.bars.lastOrNull?.day;
      if (daily == null || (latestBenchmark?.isAfter(daily.day) ?? false)) {
        final backup = await _apiCounts(session, started);
        if (backup != null &&
            (daily == null || backup.day.isAfter(daily.day))) {
          return backup._withTrend(null, benchmark);
        }
      }
      if (daily == null) return null;
      final above = await _dateDataTrend(session, daily);
      return daily._withTrend(above, benchmark);
    } finally {
      if (client == null) session.close();
    }
  }

  static Future<MainlandBreadthSnapshot?> _dateDataCounts(
    http.Client client,
    DateTime at,
  ) async {
    final payload = await _dateData(client, {
      'chart': 'dashboard',
      'date': _compactDay(lastPossibleMainlandClose(at)),
    });
    final dashboard = jsonObject(payload['dashboard']);
    final counts = jsonObject(dashboard['breadth']);
    // The site reports separate board totals including the Beijing exchange.
    if ((_count(counts['board_bj']) ?? 0) == 0) return null;
    return MainlandBreadthSnapshot._read(
      {...counts, 'date': payload['final_date'] ?? payload['date']},
      MainlandBreadthSource.dateData,
      at,
    );
  }

  static Future<int?> _dateDataTrend(
    http.Client client,
    MainlandBreadthSnapshot daily,
  ) async {
    final compact = _compactDay(daily.day);
    final trend = await _dateData(client, {
      'chart': 'strategy_trend',
      'days': '30',
      'date': compact,
      'v': '4',
    });
    final dates = trend['dates'];
    final counts = trend['raw_ma20'] ?? trend['ma20'];
    final returnedDay = trend['final_date'] ?? trend['date'];
    if (returnedDay != null && _parseDay(returnedDay) != daily.day) return null;
    if (dates is! List || counts is! List || dates.length != counts.length) {
      return null;
    }
    final last = dates.lastOrNull?.toString();
    if (last != compact.substring(4) && _parseDay(last) != daily.day) {
      return null;
    }
    final above = _count(counts.lastOrNull);
    return above != null && above <= daily.total ? above : null;
  }

  static Future<Map<String, dynamic>> _dateData(
    http.Client client,
    Map<String, String> query,
  ) => fetchMarketJson(
    client,
    Uri.https('datedata.cn', '/a/dashboard/chart-data', query),
    headers: const {'referer': 'https://datedata.cn/a/dashboard/'},
    timeout: const Duration(seconds: 18),
  );

  static Future<MainlandBreadthSnapshot?> _apiCounts(
    http.Client client,
    DateTime at,
  ) async {
    final result = await fetchMarketJson(
      client,
      Uri.https('api.ashareapi.com', '/v1/market-overview', {'type': 'updown'}),
    );
    final rows = result['structured'];
    final description = result['data'];
    if (result['ok'] != true || rows is! List || description is! String) {
      return null;
    }
    final date = RegExp(
      r'数据日期\s*`(\d{4}-\d{2}-\d{2})`',
    ).firstMatch(description)?.group(1);
    final counts = {
      for (final row in rows.whereType<Map>()) row['指标']: row['数值'],
    };
    return MainlandBreadthSnapshot._read(
      {
        'date': date,
        'total': counts['A股股票数'],
        'up': counts['A股上涨股票数'],
        'down': counts['A股下跌股票数'],
        'flat': counts['A股平盘股票数'],
      },
      MainlandBreadthSource.ashareApi,
      at,
    );
  }
}

String _isoDay(DateTime day) => day.toIso8601String().substring(0, 10);
String _compactDay(DateTime day) => _isoDay(day).replaceAll('-', '');

DateTime? _parseDay(Object? value) {
  final text = value?.toString() ?? '';
  final date = RegExp(r'^\d{8}$').hasMatch(text)
      ? '${text.substring(0, 4)}-${text.substring(4, 6)}-${text.substring(6)}'
      : text;
  final parsed = DateTime.tryParse('${date}T00:00:00Z');
  return parsed != null && _isoDay(parsed) == date ? parsed : null;
}

int? _count(Object? value) {
  final count = int.tryParse(value?.toString() ?? '');
  return count != null && count >= 0 ? count : null;
}
