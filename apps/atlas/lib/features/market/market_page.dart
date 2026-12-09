import 'dart:convert';
import '../explore/source_inbox.dart';
import '../../shared/models/list_filters.dart';
import '../../shared/widgets/list_filter_button.dart';
import 'market_analysis.dart';
import 'market_breadth_controller.dart';
import 'market_filters.dart';
import 'market_indicators.dart';
import 'market_sessions.dart';
import 'package:flutter/material.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../../core/asset_catalog.dart';
import '../../core/runtime_policy.dart';
import '../../shared/widgets/collection_page.dart';
import '../../shared/widgets/entity_editor.dart';
import '../planning/planning.dart';
import '../workspace/catalog.dart';
import '../workspace/entity.dart';
import '../workspace/workspace_controller.dart';
import 'quote_service.dart';

class MarketPage extends StatefulWidget {
  const MarketPage({super.key, required this.controller, this.mainlandBreadth});
  final WorkspaceController controller;
  final MarketBreadthController? mainlandBreadth;
  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  final _catalog = AssetCatalog.load();
  final _search = TextEditingController();
  String _market = '全部';
  ListFilters _filters = const ListFilters();
  bool _busy = false;
  Map<String, dynamic>? _latest;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 10),
          child: AtlasPageHeader(title: '市场观察', subtitle: '跨市场报价、收盘趋势和自选标的。'),
        ),
        const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: EdgeInsets.symmetric(horizontal: 8),
          tabs: [
            Tab(text: '跨市场目录'),
            Tab(text: '我的自选'),
            Tab(text: '自选分组'),
            Tab(text: '金十与财经资讯'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              FutureBuilder<Map<String, dynamic>>(
                future: _catalog,
                initialData: AssetCatalog.cached,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final all = (snapshot.data!['market'] as List).cast<Map>();
                  final settings = widget.controller
                      .items('workspace_settings')
                      .where((e) => e.text('key') == 'market-cache');
                  final cacheRecord = settings.firstOrNull;
                  final cached = jsonObject(cacheRecord?.payload['value']);
                  final data = _latest ?? cached;
                  final quotes = jsonObject(data['quotes']);
                  final dailyCandles = jsonObject(data['daily_candles']);
                  final closedThrough = jsonObject(
                    data['tencent_closed_through'],
                  );
                  final eastmoney = jsonObject(data['eastmoney_daily_candles']);
                  final now = DateTime.now();
                  final seriesCache = <String, MarketSeries>{};
                  MarketSeries series(String id, MarketSession market) =>
                      seriesCache.putIfAbsent(
                        id,
                        () => MarketSeries.cached(
                          id: id,
                          market: market,
                          tencent: dailyCandles,
                          tencentClosedThrough: closedThrough,
                          eastmoney: eastmoney,
                          now: now,
                        ),
                      );
                  final weather = {
                    for (final market in MarketSession.values)
                      if (_market == '全部' || market.label == _market)
                        market: market == MarketSession.mainland
                            ? _mainlandWeather(
                                now,
                                series(market.indexId, market),
                              )
                            : marketBreadth(
                                stocks: [
                                  for (final stock in all)
                                    if (stock['market'] == market.label)
                                      series(stock['secid'].toString(), market),
                                ],
                                benchmark: series(market.indexId, market),
                                now: now,
                              ),
                  };
                  final watched = widget.controller
                      .items('watchlist_items')
                      .map((e) => e.text('instrument_id'))
                      .toSet();
                  final query = _search.text.trim().toLowerCase();
                  final rows = all
                      .where(
                        (e) =>
                            matchesMarket(
                              e,
                              _filters,
                              watched: watched.contains(
                                QuoteService.identity(e),
                              ),
                              quote: jsonObject(quotes[e['secid']]),
                            ) &&
                            '${e['name']} ${e['code']} ${e['industry']} ${e['subIndustry']}'
                                .toLowerCase()
                                .contains(query),
                      )
                      .toList();
                  return _stockGrid(
                    rows,
                    cardFor: (context, stock) {
                      final id = stock['secid'].toString();
                      final market = MarketSession.fromLabel(stock['market']);
                      final stockSeries = market == null
                          ? const MarketSeries()
                          : series(id, market);
                      final bars = stockSeries.bars;
                      return _stockCard(
                        context,
                        stock,
                        jsonObject(quotes[id]),
                        bars.isEmpty
                            ? DailyCandle.read(dailyCandles[id])
                            : bars,
                        bars.isEmpty ? '历史缓存' : stockSeries.sourceLabel,
                        market == null
                            ? const StockReview(
                                StockObservation.insufficient,
                                '暂无该市场的基准指数。',
                              )
                            : stockReview(
                                market: market,
                                stock: stockSeries,
                                benchmark: series(market.indexId, market),
                                now: now,
                              ),
                      );
                    },
                    controls: _catalogControls(
                      instruments: all,
                      count: rows.length,
                      data: data,
                      weather: weather,
                      onRefresh: () => runAction(
                        context,
                        () => _refreshMarket(all, data, cacheRecord),
                      ),
                    ),
                  );
                },
              ),
              CollectionPage(
                embedded: true,
                controller: widget.controller,
                kind: 'watchlist_items',
              ),
              CollectionPage(controller: widget.controller, kind: 'watchlists'),
              SourceInbox(controller: widget.controller, purpose: 'market'),
            ],
          ),
        ),
      ],
    ),
  );

  MarketBreadth _mainlandWeather(DateTime now, MarketSeries benchmark) {
    final mainland = widget.mainlandBreadth;
    return mainland?.snapshot?.evaluate(
          now,
          catalogBenchmarkDay: benchmark.bars.lastOrNull?.day,
        ) ??
        MarketBreadth(
          mood: mainland?.refreshing == true
              ? MarketMood.pending
              : MarketMood.insufficient,
          total: 0,
          scope: 'A 股广度',
        );
  }

  Future<void> _refreshMarket(
    List<Map> instruments,
    Map<String, dynamic> previous,
    WorkspaceEntity? cacheRecord,
  ) async {
    if (_busy) return;
    final controller = widget.controller;
    if (!RuntimePolicy.read(controller.all).allowsPublic) {
      throw StateError('外部来源已关闭。');
    }
    setState(() => _busy = true);
    try {
      final breadthRefresh = widget.mainlandBreadth?.refresh(force: true);
      final next = await QuoteService.fetch(instruments, previous: previous);
      if (mounted) setState(() => _latest = next);
      await controller.save(
        cacheRecord ?? controller.create('workspace_settings'),
        {'key': 'market-cache', 'value': jsonEncode(next)},
      );
      await breadthRefresh;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _catalogControls({
    required List<Map> instruments,
    required int count,
    required Map<String, dynamic> data,
    required Map<MarketSession, MarketBreadth> weather,
    required VoidCallback onRefresh,
  }) {
    final markets = Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final market in [
          '全部',
          ...MarketSession.values.map((market) => market.label),
        ])
          ChoiceChip(
            label: Text(market),
            showCheckmark: false,
            selected: _market == market,
            onSelected: (_) => setState(() {
              _market = market;
              _filters = _filters.withValue(
                'market',
                market == '全部' ? '' : market,
              );
            }),
          ),
      ],
    );
    final search = TextField(
      controller: _search,
      decoration: InputDecoration(
        hintText: '搜索代码、名称、行业',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: '清空股票搜索',
                onPressed: () => setState(_search.clear),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
      ),
      onChanged: (_) => setState(() {}),
    );
    final filter = ListFilterButton(
      title: '股票',
      filters: _filters,
      prices: true,
      fields: [
        FilterField(
          'market',
          '市场',
          filterOptions(instruments.map((e) => e['market'])),
        ),
        FilterField(
          'industry',
          '行业',
          filterOptions(instruments.map((e) => e['industry'])),
        ),
        FilterField(
          'risk',
          '风险',
          filterOptions(instruments.map((e) => e['risk'])),
        ),
        const FilterField('watched', '自选状态', [
          FilterOption('yes', '已自选'),
          FilterOption('no', '未自选'),
        ]),
        const FilterField('quote', '行情状态', [
          FilterOption('available', '有行情'),
          FilterOption('missing', '暂无行情'),
        ]),
        const FilterField('direction', '涨跌', [
          FilterOption('up', '上涨'),
          FilterOption('down', '下跌'),
          FilterOption('flat', '平盘'),
        ]),
      ],
      onChanged: (value) => setState(() {
        _filters = value;
        final selected = value.value('market');
        _market = selected.isEmpty ? '全部' : selected;
      }),
    );
    final refresh = FilledButton.icon(
      onPressed: _busy ? null : onRefresh,
      icon: _busy
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.refresh_rounded, size: 18),
      label: Text(_busy ? '采集中…' : '读取公开行情'),
    );
    final style = Theme.of(context).textTheme.bodySmall;
    final collected = data['collected_at'] ?? data['fetched_at'];
    final collection = jsonObject(data['collection']);
    final total = instruments.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          LayoutBuilder(
            builder: (context, bounds) {
              final labelSize = MediaQuery.textScalerOf(context).scale(14);
              if (bounds.maxWidth >= 840 && labelSize <= 18) {
                return Row(
                  spacing: 10,
                  children: [
                    markets,
                    Expanded(child: search),
                    filter,
                    refresh,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  markets,
                  if (bounds.maxWidth >= 320 && labelSize <= 19)
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: search),
                        filter,
                      ],
                    )
                  else
                    search,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (bounds.maxWidth < 320 || labelSize > 19) filter,
                      refresh,
                    ],
                  ),
                ],
              );
            },
          ),
          MarketBarometer(markets: weather),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('显示 $count / $total 个标的', style: style),
              Text(
                collected == null
                    ? '等待采集行情'
                    : '采集 ${displayTimestamp(collected.toString())}',
                style: style,
              ),
              if (collection.isNotEmpty)
                Text(
                  '报价 ${collection['quotes'] ?? 0}/$total · 日线 ${collection['stocks'] ?? 0}/$total'
                  ' · 基准 ${collection['benchmarks'] ?? 0}/${MarketSession.values.length}',
                  style: style,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stockGrid(
    List<Map> stocks, {
    required Widget controls,
    required Widget Function(BuildContext, Map) cardFor,
  }) {
    const padding = EdgeInsets.fromLTRB(20, 0, 20, 20);
    const gap = 12.0;
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = bounds.maxWidth - padding.horizontal;
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final minCardWidth = 264.0 * textScale.clamp(1.0, double.infinity);
        final columns = ((width + gap) / (minCardWidth + gap)).floor().clamp(
          1,
          6,
        );
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: controls),
            if (stocks.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40, vertical: 20),
                  child: Text('没有匹配的股票，请调整搜索或筛选条件。'),
                ),
              )
            else
              SliverPadding(
                padding: padding,
                sliver: SliverList.separated(
                  itemCount: (stocks.length + columns - 1) ~/ columns,
                  separatorBuilder: (_, _) => const SizedBox(height: gap),
                  itemBuilder: (context, rowIndex) {
                    final start = rowIndex * columns;
                    return IntrinsicHeight(
                      child: Row(
                        spacing: gap,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (
                            var index = start;
                            index < start + columns;
                            index++
                          )
                            Expanded(
                              child: index < stocks.length
                                  ? cardFor(context, stocks[index])
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _stockCard(
    BuildContext context,
    Map stock,
    Map<String, dynamic> quote,
    List<DailyCandle> candles,
    String source,
    StockReview review,
  ) {
    final instrumentId = QuoteService.identity(stock);
    final existing = widget.controller
        .items('watchlist_items')
        .where((e) => e.text('instrument_id') == instrumentId)
        .firstOrNull;
    final theme = Theme.of(context);
    final name = stock['name'].toString();
    final currency = switch (stock['market']) {
      'A股' => 'CNY',
      '港股' => 'HKD',
      '纳斯达克' => 'USD',
      _ => '',
    };

    return Card(
      key: ValueKey('market-stock-${stock['secid']}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        name,
                        style: theme.textTheme.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${stock['code']} · ${stock['market']} · ${stock['industry']}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '${existing == null ? '加入自选' : '编辑自选'} · $name',
                  style: IconButton.styleFrom(
                    backgroundColor: existing == null
                        ? theme.colorScheme.surfaceContainerLow
                        : theme.colorScheme.primaryContainer,
                    foregroundColor: existing == null
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.primary,
                  ),
                  onPressed: () async {
                    await editEntity(
                      context,
                      widget.controller,
                      specFor('watchlist_items'),
                      entity: existing,
                      initial: existing == null
                          ? {
                              'instrument_id': instrumentId,
                              'note': '$name · ${stock['industry']}',
                            }
                          : const {},
                    );
                    if (mounted) setState(() {});
                  },
                  icon: Icon(
                    existing == null
                        ? Icons.star_border_rounded
                        : Icons.star_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: StockObservationBadge(review, name: name),
            ),
            StockQuote(quote: quote, currency: currency),
            const Spacer(),
            const SizedBox(height: 8),
            StockCandleChart(candles: candles, source: source),
          ],
        ),
      ),
    );
  }
}
