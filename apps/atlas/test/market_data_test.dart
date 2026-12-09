import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atlas_workspace/features/market/market_analysis.dart';
import 'package:atlas_workspace/features/market/market_breadth_controller.dart';
import 'package:atlas_workspace/features/market/market_breadth_service.dart';
import 'package:atlas_workspace/features/market/market_indicators.dart';
import 'package:atlas_workspace/features/market/market_sessions.dart';
import 'package:atlas_workspace/features/market/quote_service.dart';
import 'package:atlas_workspace/features/workspace/entity.dart';
import 'package:atlas_workspace/features/workspace/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'controller_test.dart' show FakeRepository;

const stock = {'market': '港股', 'quoteCode': '00700', 'secid': '116.00700'};
const stockId = '116.00700';
const prior = ['2026-11-27', 97, 99, 100, 95];
const latest = ['2026-11-30', 99, 100, 102, 97];

http.Response response(Map<String, Object?> data) =>
    http.Response.bytes(utf8.encode(jsonEncode(data)), 200);

http.Response tencent(String symbol, List<List<Object>> bars) => response({
  'data': {
    symbol: {'qfqday': bars},
  },
});

http.Response eastmoney(String id, List<List<Object>> bars) {
  final parts = id.split('.');
  return response({
    'data': {
      'market': int.parse(parts.first),
      'code': parts.last,
      'klines': bars.map((row) => row.join(',')).toList(),
    },
  });
}

List<List<Object>> history({double slope = 1, double spread = 2}) {
  final dates = <DateTime>[];
  for (
    var day = DateTime.utc(2026, 11, 30);
    dates.length < 21;
    day = day.subtract(const Duration(days: 1))
  ) {
    if (day.weekday <= DateTime.friday) dates.add(day);
  }
  return dates.reversed.indexed.map((entry) {
    final (index, day) = entry;
    final close = 100 + index * slope;
    return <Object>[
      day.toIso8601String().substring(0, 10),
      close,
      close,
      close + spread,
      close - spread,
    ];
  }).toList();
}

MarketSeries series(
  List<List<Object>> rows, {
  List<List<Object>>? alternate,
  bool oneSource = false,
}) => MarketSeries(
  tencent: DailyCandle.read(rows),
  eastmoney: oneSource ? const [] : DailyCandle.read(alternate ?? rows),
);

void main() {
  test(
    'Crawler joins both providers by identity and drops unclosed or invalid bars at collection',
    () async {
      final requested = <String>{};
      final time = DateTime.utc(2026, 11, 30, 8, 14);
      final client = MockClient((request) async {
        final url = request.url;
        if (url.host == 'push2.eastmoney.com') {
          expect(url.queryParameters['secids'], stockId);
          return response({
            'data': {
              'diff': [
                {
                  'f12': '00700',
                  'f13': 116,
                  'f2': 100,
                  'f3': 0,
                  'f124': time.millisecondsSinceEpoch ~/ 1000,
                },
                {'f12': '00800', 'f13': 116, 'f2': 20, 'f3': 3},
              ],
            },
          });
        }
        if (url.host == 'web.ifzq.gtimg.cn') {
          final param = url.queryParameters['param']!;
          final symbol = param.split(',').first;
          requested.add(symbol);
          expect(param, '$symbol,day,,,65,qfq');
          return tencent(symbol, [
            latest,
            prior,
            ['2026-11-26', 99, 100, 98, 97],
          ]);
        }
        final id = url.queryParameters['secid']!;
        requested.add(id);
        expect(url.queryParameters['klt'], '101');
        return eastmoney(id, [latest, prior]);
      });
      addTearDown(client.close);
      final result = await QuoteService.fetch(
        [stock],
        client: client,
        collectedAt: time,
      );
      final bars = result['daily_candles'];
      expect(requested, {'hk00700', 'hkHSI', stockId, '100.HSI'});
      expect(bars[stockId], [prior]);
      expect(bars['100.HSI'], [prior]);
      expect(result['eastmoney_daily_candles'][stockId], [prior]);
      expect(result['tencent_closed_through'][stockId], prior.first);
      expect(result['quotes'].keys, [stockId]);
      expect(result['quotes'][stockId]['change'], 0.0);
      expect(result['collection'], {'quotes': 1, 'stocks': 1, 'benchmarks': 1});
    },
  );

  test(
    'Partial collection preserves newer timestamped quotes and closed history',
    () async {
      final client = MockClient((request) async {
        final url = request.url;
        if (url.host == 'push2.eastmoney.com') {
          return response({
            'data': {
              'diff': [
                {
                  'f12': '00700',
                  'f13': 116,
                  'f2': 99,
                  'f124':
                      DateTime.utc(2026, 11, 27, 8).millisecondsSinceEpoch ~/
                      1000,
                },
              ],
            },
          });
        }
        if (url.host == 'web.ifzq.gtimg.cn') {
          return tencent(url.queryParameters['param']!.split(',').first, [
            prior,
          ]);
        }
        return http.Response('Unavailable', 503);
      });
      addTearDown(client.close);
      const previous = <String, dynamic>{
        'quotes': {
          stockId: {'price': 100, 'provider_time': '2026-11-30T08:09:00Z'},
        },
        'daily_candles': {
          stockId: [latest],
        },
        'tencent_closed_through': {stockId: '2026-11-30'},
        'eastmoney_daily_candles': {
          stockId: [latest],
        },
      };
      final result = await QuoteService.fetch(
        [stock],
        previous: previous,
        client: client,
        collectedAt: DateTime.utc(2026, 11, 30, 9),
      );
      expect(result['quotes'], previous['quotes']);
      expect(result['daily_candles'][stockId], [latest]);
      expect(
        result['eastmoney_daily_candles'],
        previous['eastmoney_daily_candles'],
      );
      expect(result['tencent_closed_through'][stockId], latest.first);
    },
  );

  test('Legacy chart cache has no closed-session attestation', () {
    final cached = MarketSeries.cached(
      id: stockId,
      market: MarketSession.hongKong,
      tencent: const {
        stockId: [latest],
      },
      tencentClosedThrough: const {},
      eastmoney: const {},
      now: DateTime.utc(2026, 11, 30, 10),
    );
    expect(cached.bars, isEmpty);
  });

  test(
    'Session cutoff is exchange-specific and accounts for New York summer time',
    () {
      final november = DateTime.utc(2026, 11, 30);
      final july = DateTime.utc(2026, 7, 20);
      final market = MarketSession.nasdaq;
      expect(
        market.hasClosed(november, DateTime.utc(2026, 11, 30, 21, 9)),
        isFalse,
      );
      expect(
        market.hasClosed(november, DateTime.utc(2026, 11, 30, 21, 10)),
        isTrue,
      );
      expect(market.hasClosed(july, DateTime.utc(2026, 7, 20, 20, 10)), isTrue);
      expect(market.hasClosed(DateTime.utc(2026, 11, 29), november), isFalse);
    },
  );

  test(
    'Stock review calculates aligned relative return and NATR before applying the label',
    () {
      final index = series(history(slope: .2));
      final rows = history();
      StockReview evaluate(MarketSeries instrument, {DateTime? now}) =>
          stockReview(
            market: MarketSession.hongKong,
            stock: instrument,
            benchmark: index,
            now: now ?? DateTime.utc(2026, 11, 30, 9),
          );
      final reviewed = evaluate(series(rows));
      expect(reviewed.observation, StockObservation.preferred);
      expect(reviewed.evidence, contains('16.00 个百分点'));
      expect(reviewed.evidence, contains('NATR(14) 3.33%'));
      expect(
        evaluate(series(history(spread: 6))).observation,
        StockObservation.cautious,
      );
      expect(
        evaluate(series(history(slope: .1))).observation,
        StockObservation.cautious,
      );
      expect(
        evaluate(series(rows, oneSource: true)).observation,
        StockObservation.pending,
      );
      expect(
        evaluate(series(rows, alternate: history(slope: 2))).observation,
        StockObservation.pending,
      );
      expect(
        evaluate(series(rows.take(5).toList())).observation,
        StockObservation.insufficient,
      );
      expect(
        evaluate(series(rows), now: DateTime.utc(2026, 12, 10)).observation,
        StockObservation.pending,
      );
    },
  );

  test(
    'Market breadth uses matched sessions, minimum coverage and an aligned benchmark',
    () {
      final rising = series(history());
      final falling = series(history(slope: -.5));
      final flat = series(history(slope: 0));
      final newerDate = series([
        ...history(),
        ['2026-12-01', 120, 121, 123, 119],
      ]);
      final mismatch = series(history().sublist(0, 20));
      final stocks = [rising, rising, rising, falling, flat, mismatch];
      MarketBreadth evaluate(List<MarketSeries> stocks, MarketSeries index) =>
          marketBreadth(
            stocks: stocks,
            benchmark: index,
            now: DateTime.utc(2026, 12, 1, 10),
          );
      final strong = evaluate(stocks, rising);
      expect(strong.mood, MarketMood.strong);
      expect((strong.up, strong.flat, strong.down), (3, 1, 1));
      expect((strong.coverage, strong.total), (5, 6));
      expect(strong.aboveAverage, 3);
      expect(evaluate(stocks, falling).mood, MarketMood.mixed);
      expect(
        evaluate([
          falling,
          falling,
          falling,
          rising,
          flat,
          mismatch,
        ], falling).mood,
        MarketMood.weak,
      );
      expect(
        evaluate([rising, falling, mismatch, mismatch, mismatch], rising).mood,
        MarketMood.insufficient,
      );
      expect(evaluate([...stocks, newerDate], rising).mood, MarketMood.pending);
    },
  );

  test(
    'Mainland breadth matches the daily aggregate, MA20 and benchmark',
    () async {
      final time = DateTime.utc(2026, 11, 30, 9);
      final requests = <String>[];
      final client = MockClient((request) async {
        final uri = request.url;
        requests.add(uri.host);
        if (uri.host == 'datedata.cn') {
          expect(uri.queryParameters['date'], '20261130');
          if (uri.queryParameters['chart'] == 'dashboard') {
            return response({
              'date': 20261130,
              'dashboard': {
                'breadth': {
                  'total': 5600,
                  'up': 3800,
                  'flat': 200,
                  'down': 1590,
                  'board_bj': 350,
                },
              },
            });
          }
          return response({
            'dates': ['1127', '1130'],
            'raw_ma20': [2500, 3600],
            'total': 2,
          });
        }
        return uri.host == 'web.ifzq.gtimg.cn'
            ? tencent('sh000300', history())
            : eastmoney('1.000300', history());
      });
      addTearDown(client.close);

      final daily = (await MarketBreadthService.fetch(time, client: client))!;
      final breadth = daily.evaluate(time);
      expect(breadth.scope, '沪深京 A 股');
      expect((breadth.coverage, breadth.total), (5590, 5600));
      expect((breadth.aboveAverage, breadth.trendCoverage), (3600, 5600));
      expect(breadth.benchmarkAboveAverage, isTrue);
      expect(breadth.mood, MarketMood.strong);
      expect(requests, isNot(contains('api.ashareapi.com')));
      expect(
        daily
            .evaluate(time, catalogBenchmarkDay: DateTime.utc(2026, 12, 1))
            .mood,
        MarketMood.pending,
      );
    },
  );

  test(
    'Mainland fallback accepts only a dated, closed and consistent tally',
    () async {
      var closed = '2026-11-30';
      var flat = '180';
      final client = MockClient((request) async {
        if (request.url.host != 'api.ashareapi.com') {
          return http.Response('Unavailable', 503);
        }
        expect(request.url.queryParameters['type'], 'updown');
        return response({
          'ok': true,
          'data': '> 数据日期 `$closed` · 字段 23 个',
          'structured': [
            {'指标': 'A股股票数', '数值': '5580'},
            {'指标': 'A股上涨股票数', '数值': '3800'},
            {'指标': 'A股下跌股票数', '数值': '1600'},
            {'指标': 'A股平盘股票数', '数值': flat},
          ],
        });
      });
      addTearDown(client.close);
      final afterClose = DateTime.utc(2026, 11, 30, 8);
      final result = await MarketBreadthService.fetch(
        afterClose,
        client: client,
      );
      expect(result?.source, MainlandBreadthSource.ashareApi);
      expect(result?.evaluate(afterClose).coverage, 5580);
      expect(result?.evaluate(afterClose).trendCoverage, 0);
      expect(result?.evaluate(afterClose).mood, MarketMood.insufficient);
      expect(
        await MarketBreadthService.fetch(
          DateTime.utc(2026, 11, 30, 7, 4),
          client: client,
        ),
        isNull,
      );
      flat = '181';
      expect(
        await MarketBreadthService.fetch(afterClose, client: client),
        isNull,
      );
      closed = '2026-11-29';
      flat = '180';
      expect(
        await MarketBreadthService.fetch(afterClose, client: client),
        isNull,
      );
    },
  );

  test(
    'Mainland refresh coalesces requests and retains the latest usable cache',
    () async {
      final dir = await Directory.systemTemp.createTemp('atlas-breadth-test-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/breadth.json');
      final repo = FakeRepository();
      final workspace = WorkspaceController(repo);
      addTearDown(workspace.dispose);
      var now = DateTime.utc(2026, 11, 30, 6, 59);
      final dates = <DateTime>[];
      final previous = <String, Object>{
        'date': '2026-11-27',
        'source': 'dateData',
        'total': 5600,
        'up': 3000,
        'flat': 100,
        'down': 2300,
        'above_average': 2750,
        'benchmark_above_average': true,
      };
      await file.writeAsString(jsonEncode(previous));
      var fresh = Completer<MainlandBreadthSnapshot?>();
      final controller = MarketBreadthController(
        workspace: workspace,
        cacheFile: () async => file,
        clock: () => now,
        fetch: (at) async {
          dates.add(at);
          return fresh.future;
        },
      );
      addTearDown(controller.dispose);

      await workspace.refresh();
      await controller.refresh();
      expect(controller.snapshot?.date, '2026-11-27');
      expect(dates, isEmpty);
      now = DateTime.utc(2026, 11, 30, 7, 5);
      final one = controller.refresh();
      final two = controller.refresh(force: true);
      fresh.complete(
        MainlandBreadthSnapshot.fromJson({
          ...previous,
          'date': '2026-11-30',
        }, now),
      );
      await Future.wait([one, two]);
      expect(dates, [now]);
      expect(controller.snapshot?.date, '2026-11-30');
      expect(jsonDecode(await file.readAsString())['date'], '2026-11-30');

      fresh = Completer<MainlandBreadthSnapshot?>();
      final partial = controller.refresh(force: true);
      fresh.complete(
        MainlandBreadthSnapshot.fromJson({
          ...previous,
          'date': '2026-11-30',
          'above_average': null,
        }, now),
      );
      await partial;
      expect(controller.snapshot?.aboveAverage, 2750);
      expect(jsonDecode(await file.readAsString())['above_average'], 2750);

      repo.rows.add(
        const WorkspaceEntity(
          id: 'offline',
          kind: 'workspace_settings',
          payload: {
            'key': 'runtime-policy',
            'value': {'mode': 'offline'},
          },
        ),
      );
      now = DateTime.utc(2026, 12, 1, 8);
      await workspace.refresh();
      await controller.refresh(force: true);
      expect(dates, hasLength(2));
      expect(controller.snapshot?.date, '2026-11-30');
    },
  );

  testWidgets('The barometer shows market coverage and the same-day MA20', (
    tester,
  ) async {
    final tallies = MarketBreadth.scored(
      date: '2026-12-02',
      total: 5582,
      up: 3803,
      flat: 177,
      down: 1598,
      aboveAverage: 2239,
      trendCoverage: 5582,
      benchmarkAboveAverage: false,
      pending: false,
      scope: '沪深京 A 股',
      source: 'DateData',
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final width in [390.0, 900.0]) {
      tester.view.physicalSize = Size(width, 600);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarketBarometer(markets: {MarketSession.mainland: tallies}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('覆盖 5578/5582'), findsOneWidget);
      expect(find.text('2239/5582 家高于 MA20'), findsOneWidget);
      expect(find.text('沪深京 A 股'), findsOneWidget);
      expect(find.text('DateData'), findsOneWidget);
    }
  });
}
