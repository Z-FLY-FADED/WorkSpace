import 'dart:async';
import 'package:http/http.dart' as http;
import '../planning/planning.dart';
import 'market_analysis.dart';
import 'market_http.dart';
import 'market_sessions.dart';

typedef _Target = ({MarketSession market, String id, String tencentSymbol});

const _historyLength = 65;

class QuoteService {
  static Future<Map<String, dynamic>> fetch(
    List<Map> instruments, {
    Map<String, dynamic> previous = const {},
    http.Client? client,
    DateTime? collectedAt,
  }) async {
    // Use the start time so a crawl that spans the close cannot certify a partial bar.
    final started = (collectedAt ?? DateTime.now()).toUtc();
    final stocks = <String, _Target>{};
    for (final instrument in instruments) {
      final market = MarketSession.fromLabel(instrument['market']);
      final id = instrument['secid']?.toString() ?? '';
      final code = instrument['quoteCode']?.toString() ?? '';
      if (market == null || id.isEmpty || code.isEmpty) continue;
      final symbol = switch (market) {
        MarketSession.mainland => '${code.startsWith('6') ? 'sh' : 'sz'}$code',
        MarketSession.hongKong => 'hk$code',
        MarketSession.nasdaq => 'us$code.OQ',
      };
      stocks[id] = (market: market, id: id, tencentSymbol: symbol);
    }
    final markets = stocks.values.map((stock) => stock.market).toSet();
    final targets = [
      ...stocks.values,
      for (final market in markets) _benchmark(market),
    ];
    final session = client ?? http.Client();
    try {
      final (quotes, tencent, eastmoney) = await (
        _crawlQuotes(session, stocks.keys.toSet(), started),
        _crawlHistory(
          targets,
          (target) => _tencentDays(session, target, started),
        ),
        _crawlHistory(
          targets,
          (target) => _eastmoneyDays(session, target, started),
        ),
      ).wait;
      if (quotes.isEmpty && tencent.isEmpty && eastmoney.isEmpty) {
        throw const FormatException('行情来源暂不可用，请稍后重试。');
      }
      final daily = jsonObject(previous['daily_candles']);
      final closedThrough = jsonObject(previous['tencent_closed_through']);
      final secondSource = jsonObject(previous['eastmoney_daily_candles']);
      for (final entry in tencent.entries) {
        final oldDay = closedThrough[entry.key];
        if (oldDay is String &&
            !_acceptHistory(daily[entry.key], entry.value, through: oldDay)) {
          continue;
        }
        daily[entry.key] = entry.value.map((bar) => bar.toJson()).toList();
        closedThrough[entry.key] = entry.value.last.date;
      }
      for (final entry in eastmoney.entries) {
        if (!_acceptHistory(secondSource[entry.key], entry.value)) continue;
        secondSource[entry.key] = entry.value
            .map((bar) => bar.toJson())
            .toList();
      }
      final cachedQuotes = jsonObject(previous['quotes']);
      for (final entry in quotes.entries) {
        final oldTime = _providerTime(cachedQuotes[entry.key]);
        final newTime = _providerTime(entry.value);
        if (oldTime != null && (newTime == null || oldTime.isAfter(newTime))) {
          continue;
        }
        cachedQuotes[entry.key] = entry.value;
      }
      final refreshed = {...tencent.keys, ...eastmoney.keys};
      return {
        ...previous,
        if (quotes.isNotEmpty) ...{
          'quotes': cachedQuotes,
          'fetched_at': started.toIso8601String(),
          'source': '东方财富公开行情',
        },
        'daily_candles': daily,
        'tencent_closed_through': closedThrough,
        'eastmoney_daily_candles': secondSource,
        'collected_at': started.toIso8601String(),
        'collection': {
          'quotes': quotes.length,
          'stocks': stocks.keys.where(refreshed.contains).length,
          'benchmarks': markets
              .where((market) => refreshed.contains(market.indexId))
              .length,
        },
      };
    } finally {
      if (client == null) session.close();
    }
  }

  static _Target _benchmark(MarketSession market) =>
      (market: market, id: market.indexId, tencentSymbol: market.tencentIndex);

  static Future<MarketSeries> fetchBenchmark(
    MarketSession market,
    http.Client client,
    DateTime collectedAt,
  ) async {
    final target = _benchmark(market);
    final (tencent, eastmoney) = await (
      _tencentDays(client, target, collectedAt),
      _eastmoneyDays(client, target, collectedAt),
    ).wait;
    return MarketSeries(tencent: tencent, eastmoney: eastmoney);
  }

  static DateTime? _providerTime(Object? quote) =>
      DateTime.tryParse(jsonObject(quote)['provider_time']?.toString() ?? '');

  static bool _acceptHistory(
    Object? cached,
    List<DailyCandle> incoming, {
    String? through,
  }) {
    final old = DailyCandle.read(cached)
        .where((bar) => through == null || bar.date.compareTo(through) <= 0)
        .toList();
    if (old.isEmpty) return true;
    final order = incoming.last.date.compareTo(old.last.date);
    return order > 0 || (order == 0 && incoming.length >= old.length);
  }

  static Future<Map<String, dynamic>> _crawlQuotes(
    http.Client client,
    Set<String> ids,
    DateTime started,
  ) async {
    if (ids.isEmpty) return {};
    final uri = Uri.https('push2.eastmoney.com', '/api/qt/ulist.np/get', {
      'fltt': '2',
      'invt': '2',
      'fields': 'f12,f13,f14,f2,f3,f124',
      'secids': ids.join(','),
    });
    final payload = await fetchMarketJson(client, uri);
    final rows = jsonObject(payload['data'])['diff'];
    if (rows is! List) return {};
    final quotes = <String, dynamic>{};
    for (final row in rows.whereType<Map>()) {
      final id = '${row['f13']}.${row['f12']}';
      if (!ids.contains(id)) continue;
      final price = marketPrice(row['f2']);
      if (price == null) continue;
      final seconds = int.tryParse(row['f124']?.toString() ?? '');
      final timestamp =
          seconds != null &&
              seconds > 0 &&
              seconds <=
                  started
                          .add(const Duration(minutes: 10))
                          .millisecondsSinceEpoch ~/
                      1000
          ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true)
          : null;
      quotes[id] = {
        'price': price,
        'change': marketNumber(row['f3']),
        'provider_time': timestamp?.toIso8601String(),
      };
    }
    return quotes;
  }

  static Future<Map<String, List<DailyCandle>>> _crawlHistory(
    List<_Target> targets,
    Future<List<DailyCandle>> Function(_Target) crawl,
  ) async {
    const batchSize = 6;
    final history = <String, List<DailyCandle>>{};
    for (var offset = 0; offset < targets.length; offset += batchSize) {
      final entries = await Future.wait(
        targets.skip(offset).take(batchSize).map((target) async {
          return MapEntry(target.id, await crawl(target));
        }),
      );
      history.addEntries(entries.where((entry) => entry.value.isNotEmpty));
    }
    return history;
  }

  static Future<List<DailyCandle>> _tencentDays(
    http.Client client,
    _Target target,
    DateTime started,
  ) async {
    final symbol = target.tencentSymbol;
    final uri = Uri.https('web.ifzq.gtimg.cn', '/appstock/app/fqkline/get', {
      'param': '$symbol,day,,,$_historyLength,qfq',
    });
    final payload = await fetchMarketJson(
      client,
      uri,
      headers: const {'referer': 'https://gu.qq.com/'},
    );
    final node = jsonObject(jsonObject(payload['data'])[symbol]);
    final adjusted = DailyCandle.closed(node['qfqday'], target.market, started);
    return adjusted.isNotEmpty
        ? adjusted
        : DailyCandle.closed(node['day'], target.market, started);
  }

  static Future<List<DailyCandle>> _eastmoneyDays(
    http.Client client,
    _Target target,
    DateTime started,
  ) async {
    final uri = Uri.https('push2his.eastmoney.com', '/api/qt/stock/kline/get', {
      'fields1': 'f1,f2,f3',
      'fields2': 'f51,f52,f53,f54,f55,f56',
      'klt': '101',
      'fqt': '1',
      'lmt': '$_historyLength',
      'end': '20500101',
      'secid': target.id,
    });
    final payload = await fetchMarketJson(client, uri);
    final data = jsonObject(payload['data']);
    if ('${data['market']}.${data['code']}' != target.id) return [];
    final rows = data['klines'];
    if (rows is! List) return [];
    return DailyCandle.closed(
      rows.whereType<String>().map((row) => row.split(',')).toList(),
      target.market,
      started,
    );
  }

  static String identity(Map instrument) {
    final market = instrument['market'];
    final code = instrument['quoteCode'].toString();
    final region = market == 'A股'
        ? 'CN'
        : market == '港股'
        ? 'HK'
        : 'US';
    final exchange = market == 'A股'
        ? (code.startsWith('6')
              ? 'SSE'
              : RegExp(r'^[48]').hasMatch(code)
              ? 'BSE'
              : 'SZSE')
        : market == '港股'
        ? 'HKEX'
        : 'NASDAQ';
    return '$region:$exchange:$code';
  }
}
