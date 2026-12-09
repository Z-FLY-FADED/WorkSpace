import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';

import '../../core/theme/atlas_theme.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../planning/planning.dart' show displayTimestamp;
import 'market_analysis.dart';
import 'market_sessions.dart';

const _upColor = Color(0xFFAC4538);
const _downColor = Color(0xFF397153);

void _showExplanation(BuildContext context, String title, String details) {
  showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: SizedBox(width: 420, child: SelectableText(details)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}

class MarketBarometer extends StatelessWidget {
  const MarketBarometer({super.key, required this.markets});

  final Map<MarketSession, MarketBreadth> markets;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('市场晴雨表', style: textTheme.titleMedium),
                      Text('收盘统计', style: textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '晴雨表计算口径',
                  icon: const Icon(Icons.info_outline, size: 18),
                  onPressed: () => _showExplanation(
                    context,
                    '晴雨表计算口径',
                    'A 股优先采集 DateData 的沪深京收盘统计。涨跌覆盖以网站的市场总家数为分母，站上 MA20 的占比采用同一分母。备用 API 提供带交易日期的涨跌家数。\n\n'
                        '港股和纳斯达克按目录样本计算。各市场都使用同一交易日的广度、MA20 和基准。净广度为上涨与下跌家数之差除以可比家数，有效覆盖需达到样本的一半且至少三只。\n\n'
                        '偏强需要净广度达到 20%、站上 MA20 的占比达到 60%，且基准高于 MA20。偏弱使用 −20% 和 40% 的上限，且基准处于 MA20 或以下。其余有足够数据的情形显示「分化」。',
                  ),
                ),
              ],
            ),
            LayoutBuilder(
              builder: (context, bounds) {
                if (markets.length == 1) {
                  final entry = markets.entries.single;
                  return _marketDetails(
                    context,
                    entry.key,
                    entry.value,
                    inline:
                        bounds.maxWidth >= 620 &&
                        MediaQuery.textScalerOf(context).scale(14) <= 19,
                  );
                }
                final tiles = [
                  for (final entry in markets.entries)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AtlasColors.background,
                        borderRadius: BorderRadius.circular(
                          AtlasStyle.controlRadius,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: _marketDetails(context, entry.key, entry.value),
                      ),
                    ),
                ];
                if (bounds.maxWidth >= 744 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 19) {
                  return IntrinsicHeight(
                    child: Row(
                      spacing: 10,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final tile in tiles) Expanded(child: tile),
                      ],
                    ),
                  );
                }
                final behavior = ScrollConfiguration.of(context);
                return ScrollConfiguration(
                  behavior: behavior.copyWith(
                    dragDevices: {
                      ...behavior.dragDevices,
                      PointerDeviceKind.mouse,
                    },
                  ),
                  child: SingleChildScrollView(
                    key: const ValueKey('market-breadth-scroll'),
                    scrollDirection: Axis.horizontal,
                    child: IntrinsicHeight(
                      child: Row(
                        spacing: 8,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final tile in tiles)
                            SizedBox(
                              width: math.min(252.0, bounds.maxWidth),
                              child: tile,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _marketDetails(
    BuildContext context,
    MarketSession market,
    MarketBreadth breadth, {
    bool inline = false,
  }) {
    final text = Theme.of(context).textTheme;
    final (label, icon, color) = switch (breadth.mood) {
      MarketMood.strong => ('偏强', Icons.wb_sunny_outlined, _upColor),
      MarketMood.weak => ('偏弱', Icons.water_drop_outlined, _downColor),
      MarketMood.mixed => ('分化', Icons.cloud_outlined, AtlasColors.blue),
      MarketMood.pending => ('待核验', Icons.schedule_outlined, AtlasColors.amber),
      MarketMood.insufficient => (
        '数据不足',
        Icons.info_outline,
        AtlasColors.muted,
      ),
    };
    final segments = [
      ('上涨', breadth.up, _upColor),
      ('平盘', breadth.flat, AtlasColors.muted),
      ('下跌', breadth.down, _downColor),
    ];
    final breadthLine = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 5,
      children: [
        if (breadth.coverage > 0)
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (_, count, tone) in segments)
                    if (count > 0)
                      Expanded(
                        flex: count,
                        child: ColoredBox(color: tone),
                      ),
                ],
              ),
            ),
          ),
        Wrap(
          spacing: 10,
          children: [
            if (breadth.coverage > 0)
              for (final (name, count, tone) in segments)
                Text(
                  '$name $count',
                  style: text.bodySmall?.copyWith(color: tone),
                ),
            if (breadth.total > 0)
              Text(
                '覆盖 ${breadth.coverage}/${breadth.total}',
                style: text.bodySmall,
              ),
          ],
        ),
      ],
    );
    final trend = Wrap(
      spacing: 12,
      children: [
        if (breadth.trendCoverage > 0)
          Text(
            '${breadth.aboveAverage}/${breadth.trendCoverage} 家高于 MA20',
            style: text.bodySmall,
          ),
        if (market == MarketSession.mainland &&
            breadth.total > 0 &&
            breadth.trendCoverage == 0)
          Text('个股 MA20 待补齐', style: text.bodySmall),
        if (breadth.benchmarkAboveAverage case final above?)
          Text(
            '${market.benchmark} ${above ? '高于' : '不高于'} MA20',
            style: text.bodySmall,
          )
        else
          Text('${market.benchmark}收盘数据待补齐', style: text.bodySmall),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 5,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              market == MarketSession.mainland ? breadth.scope : market.label,
              style: text.titleSmall,
            ),
            AtlasBadge(label, icon: icon, color: color),
            if (breadth.date != null)
              Text('${breadth.date} 收盘', style: text.bodySmall),
            if (breadth.source case final source?)
              Text(source, style: text.bodySmall)
            else if (market != MarketSession.mainland)
              Text(breadth.scope, style: text.bodySmall),
          ],
        ),
        if (market == MarketSession.mainland && breadth.total == 0)
          Text(
            breadth.mood == MarketMood.pending ? '正在读取收盘数据…' : '暂无可用的市场收盘数据',
            style: text.bodySmall,
          )
        else if (inline)
          Row(
            spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: breadthLine),
              Expanded(child: trend),
            ],
          )
        else ...[
          breadthLine,
          trend,
        ],
      ],
    );
  }
}

class StockObservationBadge extends StatelessWidget {
  const StockObservationBadge(this.review, {super.key, required this.name});

  final StockReview review;
  final String name;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (review.observation) {
      StockObservation.preferred => (
        '推荐关注',
        Icons.check_circle_outline,
        AtlasColors.teal,
      ),
      StockObservation.cautious => (
        '暂不推荐',
        Icons.remove_circle_outline,
        AtlasColors.amber,
      ),
      StockObservation.pending => (
        '待核验',
        Icons.schedule_outlined,
        AtlasColors.muted,
      ),
      StockObservation.insufficient => (
        '数据不足',
        Icons.info_outline,
        AtlasColors.muted,
      ),
    };
    return Tooltip(
      message: '查看判断依据 · $name',
      child: ActionChip(
        backgroundColor: color.withValues(alpha: .09),
        side: BorderSide(color: color.withValues(alpha: .16)),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        visualDensity: VisualDensity.compact,
        avatar: Icon(icon, size: 16, color: color),
        label: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        onPressed: () =>
            _showExplanation(context, '判断依据 · $name', review.evidence),
      ),
    );
  }
}

class StockQuote extends StatelessWidget {
  const StockQuote({super.key, required this.quote, required this.currency});

  final Map<String, dynamic> quote;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (marketPrice(quote['price']) == null) {
      return Text('行情暂不可用', style: text.titleMedium);
    }
    final price = quote['price'].toString();
    final change = marketNumber(quote['change']);
    final time = quote['provider_time'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(price, style: text.headlineSmall),
            if (currency.isNotEmpty) Text(currency, style: text.bodySmall),
            if (change != null)
              AtlasBadge(
                '${change > 0 ? '+' : ''}${change.toStringAsFixed(2)}%',
                color: change > 0
                    ? _upColor
                    : change < 0
                    ? _downColor
                    : AtlasColors.muted,
              ),
          ],
        ),
        Text(
          '东方财富 · ${time == null ? '来源时间未提供' : displayTimestamp(time.toString())}',
          style: text.bodySmall,
        ),
      ],
    );
  }
}

class StockCandleChart extends StatelessWidget {
  const StockCandleChart({
    super.key,
    required this.candles,
    required this.source,
  });

  final List<DailyCandle> candles;
  final String source;

  @override
  Widget build(BuildContext context) {
    final recent = candles.reversed.take(5).toList().reversed.toList();
    final labelStyle = Theme.of(context).textTheme.bodySmall;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AtlasColors.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: recent.length < 3
            ? ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 78),
                child: Center(child: Text('暂无近期日 K 线', style: labelStyle)),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text('近 ${recent.length} 日 K 线', style: labelStyle),
                      Text(source, style: labelStyle),
                    ],
                  ),
                  Semantics(
                    label:
                        '${recent.first.date} 至 ${recent.last.date}的日 K 线，最新收盘 ${recent.last.close}',
                    child: SizedBox(
                      height: 48,
                      child: CustomPaint(painter: _CandlePainter(recent)),
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Text(recent.first.date.substring(5), style: labelStyle),
                      Text(recent.last.date.substring(5), style: labelStyle),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _CandlePainter extends CustomPainter {
  const _CandlePainter(this.candles);

  final List<DailyCandle> candles;

  @override
  void paint(Canvas canvas, Size size) {
    final high = candles.map((candle) => candle.high).reduce(math.max);
    final low = candles.map((candle) => candle.low).reduce(math.min);
    final range = high - low;
    double y(double price) => range == 0
        ? size.height / 2
        : 4 + (high - price) / range * (size.height - 8);

    final grid = Paint()..color = AtlasColors.border;
    for (final fraction in [.25, .5, .75]) {
      final line = size.height * fraction;
      canvas.drawLine(Offset(0, line), Offset(size.width, line), grid);
    }
    final paint = Paint()..strokeWidth = 1.2;
    final step = size.width / candles.length;
    final halfWidth = math.min(step * .25, 10.0);
    for (var index = 0; index < candles.length; index++) {
      final candle = candles[index];
      final x = step * (index + .5);
      paint.color = switch (candle.close.compareTo(candle.open)) {
        1 => _upColor,
        -1 => _downColor,
        _ => AtlasColors.muted,
      };
      canvas.drawLine(
        Offset(x, y(candle.high)),
        Offset(x, y(candle.low)),
        paint,
      );
      final top = y(math.max(candle.open, candle.close));
      final bottom = y(math.min(candle.open, candle.close));
      canvas.drawRect(
        Rect.fromLTRB(
          x - halfWidth,
          top,
          x + halfWidth,
          math.max(bottom, top + 1.5),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CandlePainter oldDelegate) =>
      oldDelegate.candles != candles;
}
