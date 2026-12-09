import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsProperties;

class KnowledgeGraph extends StatefulWidget {
  const KnowledgeGraph({
    super.key,
    required this.items,
    required this.viewportHeight,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> items;
  final double viewportHeight;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  State<KnowledgeGraph> createState() => _KnowledgeGraphState();
}

class _KnowledgeGraphState extends State<KnowledgeGraph> {
  static const _maxScale = 4.0;
  static const _initialRotation = .3;
  static const _initialTilt = .2;
  final _transform = TransformationController();
  double _rotation = _initialRotation;
  double _tilt = _initialTilt;
  bool _panEnabled = false;

  EdgeInsets _panMargin(Size viewport) => EdgeInsets.symmetric(
    horizontal: viewport.width * .25,
    vertical: viewport.height * .25,
  );

  void _zoom(Size viewport, double factor) {
    final center = viewport.center(Offset.zero);
    final scenePoint = _transform.toScene(center);
    final scale = (_transform.value.getMaxScaleOnAxis() * factor).clamp(
      1.0,
      _maxScale,
    );
    final margin = _panMargin(viewport);
    final translation = center - scenePoint * scale;
    _transform.value = Matrix4.diagonal3Values(scale, scale, scale)
      ..setTranslationRaw(
        translation.dx.clamp(
          viewport.width - (viewport.width + margin.right) * scale,
          margin.left * scale,
        ),
        translation.dy.clamp(
          viewport.height - (viewport.height + margin.bottom) * scale,
          margin.top * scale,
        ),
        0,
      );
  }

  void _rotate(ScaleUpdateDetails details) {
    final delta = details.focalPointDelta;
    if (_panEnabled || details.pointerCount != 1 || delta == Offset.zero) {
      return;
    }
    setState(() {
      _rotation = (_rotation + delta.dx * .01) % (2 * math.pi);
      _tilt = (_tilt + delta.dy * .01) % (2 * math.pi);
    });
  }

  void _resetView() {
    _transform.value = Matrix4.identity();
    setState(() {
      _rotation = _initialRotation;
      _tilt = _initialTilt;
    });
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = widget.items.map(_categoryOf).toSet().toList();
    final painter = _GraphPainter(
      items: widget.items,
      categories: categories,
      colorScheme: theme.colorScheme,
      labelStyle: theme.textTheme.labelSmall!.copyWith(
        color: theme.colorScheme.onSurface,
      ),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      transform: _transform,
      rotation: _rotation,
      tilt: _tilt,
      onOpen: widget.onOpen,
    );
    final touch = switch (theme.platform) {
      TargetPlatform.iOS || TargetPlatform.android => true,
      _ => false,
    };
    final dragAction = _panEnabled ? '平移' : '旋转';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final viewport = Size(bounds.maxWidth, widget.viewportHeight);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text('知识地图', style: theme.textTheme.titleMedium),
                      ),
                    ),
                    ValueListenableBuilder<Matrix4>(
                      valueListenable: _transform,
                      builder: (context, matrix, _) {
                        final scale = matrix.getMaxScaleOnAxis();
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: _panEnabled ? '切换为拖动旋转' : '切换为拖动平移',
                              isSelected: _panEnabled,
                              onPressed: () =>
                                  setState(() => _panEnabled = !_panEnabled),
                              icon: const Icon(Icons.pan_tool_outlined),
                              selectedIcon: const Icon(Icons.pan_tool_rounded),
                            ),
                            IconButton(
                              tooltip: '缩小知识地图',
                              onPressed: scale > 1.001
                                  ? () => _zoom(viewport, 1 / 1.35)
                                  : null,
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            IconButton(
                              tooltip: '放大知识地图',
                              onPressed: scale < _maxScale - .001
                                  ? () => _zoom(viewport, 1.35)
                                  : null,
                              icon: const Icon(Icons.add_rounded),
                            ),
                            IconButton(
                              tooltip: '重置知识地图',
                              onPressed: _resetView,
                              icon: const Icon(
                                Icons.center_focus_strong_rounded,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              _canvas(context, viewport, painter),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      touch
                          ? '单指$dragAction · 双指缩放 · 点按节点阅读'
                          : '拖拽$dragAction · 滚轮缩放 · 点击节点阅读',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (categories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final (index, category) in categories.indexed)
                              Padding(
                                padding: const EdgeInsets.only(right: 14),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      size: 8,
                                      color: _GraphPainter.categoryColor(index),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      category,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _canvas(BuildContext context, Size viewport, _GraphPainter painter) {
    final media = MediaQuery.of(context);
    final touchSlop = media.gestureSettings.touchSlop ?? kTouchSlop;
    return SizedBox.fromSize(
      size: viewport,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: MediaQuery(
          // Let a drag that starts on the map win over the page and tab swipes.
          data: media.copyWith(
            gestureSettings: DeviceGestureSettings(touchSlop: touchSlop / 3),
          ),
          child: Listener(
            onPointerSignal: (event) {
              // InteractiveViewer handles the wheel directly. Claim its event
              // so the enclosing scroll view does not move at the same time.
              if (event is PointerScrollEvent) {
                GestureBinding.instance.pointerSignalResolver.register(
                  event,
                  (_) {},
                );
              }
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: InteractiveViewer(
                transformationController: _transform,
                boundaryMargin: _panMargin(viewport),
                panEnabled: _panEnabled,
                maxScale: _maxScale,
                minScale: 1,
                onInteractionUpdate: _rotate,
                child: GestureDetector(
                  excludeFromSemantics: true,
                  onTapUp: (event) {
                    final item = painter.itemAt(
                      event.localPosition,
                      viewport,
                      _transform.value.getMaxScaleOnAxis(),
                    );
                    if (item != null) widget.onOpen(item);
                  },
                  child: CustomPaint(size: viewport, painter: painter),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _categoryOf(Map<String, dynamic> item) =>
    item['primary_category']?.toString() ?? '通用';

typedef _ProjectedPoint = ({Offset position, double depth, double scale});

class _SphereProjection {
  _SphereProjection(Size size, double rotation, double tilt)
    : _center = size.center(Offset.zero),
      _radius = math.min(size.width, size.height) * .43,
      _cosRotation = math.cos(rotation),
      _sinRotation = math.sin(rotation),
      _cosTilt = math.cos(tilt),
      _sinTilt = math.sin(tilt);

  static const _cameraDistance = 3.6;
  static const horizon = 1 / _cameraDistance;
  static final _radiusScale = math.sqrt(1 - horizon * horizon);

  final Offset _center;
  final double _radius;
  final double _cosRotation, _sinRotation, _cosTilt, _sinTilt;

  _ProjectedPoint project(double x, double y, double z) {
    final horizontal = x * _cosRotation + z * _sinRotation;
    final rotatedZ = -x * _sinRotation + z * _cosRotation;
    final vertical = y * _cosTilt - rotatedZ * _sinTilt;
    final depth = y * _sinTilt + rotatedZ * _cosTilt;
    final scale = _cameraDistance / (_cameraDistance - depth);
    // Normalize the projected sphere to the radius set by the viewport.
    final position =
        _center +
        Offset(horizontal, vertical) * (_radius * _radiusScale * scale);
    return (position: position, depth: depth, scale: scale);
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.items,
    required this.categories,
    required this.colorScheme,
    required this.labelStyle,
    required this.textScaler,
    required this.textDirection,
    required this.transform,
    required this.rotation,
    required this.tilt,
    required this.onOpen,
  }) : super(repaint: transform);

  final List<Map<String, dynamic>> items;
  final List<String> categories;
  final ColorScheme colorScheme;
  final TextStyle labelStyle;
  final TextScaler textScaler;
  final TextDirection textDirection;
  final TransformationController transform;
  final double rotation;
  final double tilt;
  final ValueChanged<Map<String, dynamic>> onOpen;

  static const _colors = [
    Color(0xFFA65F43),
    Color(0xFF73845E),
    Color(0xFF9D7946),
    Color(0xFFB17A70),
    Color(0xFF93915C),
    Color(0xFF948074),
    Color(0xFF6F8A7D),
    Color(0xFF426CA7),
    Color(0xFF825D9C),
  ];

  static Color categoryColor(int index) => _colors[index % _colors.length];

  List<_ProjectedPoint> _positions(_SphereProjection sphere) {
    final goldenAngle = math.pi * (3 - math.sqrt(5));
    return List.generate(items.length, (i) {
      final theta = i * goldenAngle;
      final y = 1 - (i + .5) / items.length * 2;
      final radial = math.sqrt(1 - y * y);
      return sphere.project(
        math.cos(theta) * radial,
        y,
        math.sin(theta) * radial,
      );
    });
  }

  double _nodeRadius(_ProjectedPoint point) => 7 * point.scale;

  Map<String, dynamic>? itemAt(Offset position, Size size, double scale) {
    final points = _positions(_SphereProjection(size, rotation, tilt));
    int? nearest, foreground;
    var nearestDistance = math.max(11.0, 24 / scale);
    var foregroundDepth = -double.infinity;
    for (final (index, point) in points.indexed) {
      final distance = (point.position - position).distance;
      if (distance <= _nodeRadius(point) && point.depth > foregroundDepth) {
        foreground = index;
        foregroundDepth = point.depth;
      }
      if (distance < nearestDistance) {
        nearest = index;
        nearestDistance = distance;
      }
    }
    final index = foreground ?? nearest;
    return index == null ? null : items[index];
  }

  String _title(int index) => items[index]['title']?.toString() ?? '知识条目';

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final points = _positions(_SphereProjection(size, rotation, tilt));
    final groups = items.map(_categoryOf).toList();
    final colors = groups
        .map((category) => categoryColor(categories.indexOf(category)))
        .toList();
    final edge = Paint()..strokeWidth = 1;
    for (var i = 0; i < points.length; i++) {
      for (var j = i + 1; j < points.length; j++) {
        if (groups[i] == groups[j]) {
          final depth = (points[i].depth + points[j].depth) / 2;
          canvas.drawLine(
            points[i].position,
            points[j].position,
            edge..color = colors[i].withValues(alpha: .20 + .12 * depth),
          );
        }
      }
    }
    final depthOrder = points.indexed.toList()
      ..sort((a, b) => a.$2.depth.compareTo(b.$2.depth));
    final fill = Paint();
    for (final (index, point) in depthOrder) {
      final opacity = .72 + .28 * point.depth;
      final radius = _nodeRadius(point);
      canvas.drawCircle(
        point.position,
        radius + .9,
        fill..color = colorScheme.surface.withValues(alpha: opacity),
      );
      canvas.drawCircle(
        point.position,
        radius,
        fill..color = colors[index].withValues(alpha: opacity),
      );
    }
    _paintLabels(canvas, size, depthOrder.reversed);
  }

  void _paintLabels(
    Canvas canvas,
    Size size,
    Iterable<(int, _ProjectedPoint)> points,
  ) {
    final labelScale = math.sqrt(transform.value.getMaxScaleOnAxis());
    final style = labelStyle.copyWith(
      fontSize: (labelStyle.fontSize ?? 11) / labelScale,
    );
    final rearStyle = style.copyWith(
      color: colorScheme.onSurface.withValues(alpha: .76),
    );
    final occupied = [
      for (final (_, point) in points)
        Rect.fromCircle(center: point.position, radius: _nodeRadius(point) + 2),
    ];
    final bounds = (Offset.zero & size).deflate(3);
    for (final (index, point) in points) {
      final label = TextPainter(
        text: TextSpan(
          text: _title(index),
          style: point.depth >= _SphereProjection.horizon ? style : rearStyle,
        ),
        textDirection: textDirection,
        textScaler: textScaler,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: math.min(174, size.width * .36) / labelScale);
      final gap = _nodeRadius(point) + 6;
      final center = point.position;
      final origins = [
        center + Offset(-label.width / 2, gap),
        center - Offset(label.width / 2, gap + label.height),
        center + Offset(gap, -label.height / 2),
        center - Offset(gap + label.width, label.height / 2),
      ];
      for (final origin in origins) {
        final labelBounds = (origin & label.size).inflate(2 / labelScale);
        if (!bounds.contains(labelBounds.topLeft) ||
            !bounds.contains(labelBounds.bottomRight) ||
            occupied.any(labelBounds.overlaps)) {
          continue;
        }
        label.paint(canvas, origin);
        occupied.add(labelBounds);
        break;
      }
      label.dispose();
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final (index, point) in _positions(
          _SphereProjection(size, rotation, tilt),
        ).indexed)
          CustomPainterSemantics(
            rect: Rect.fromCircle(center: point.position, radius: 14),
            properties: SemanticsProperties(
              label: _title(index),
              textDirection: textDirection,
              button: true,
              onTap: () => onOpen(items[index]),
            ),
          ),
      ];

  @override
  bool shouldRepaint(covariant _GraphPainter old) =>
      old.items != items ||
      old.colorScheme != colorScheme ||
      old.rotation != rotation ||
      old.tilt != tilt ||
      old.labelStyle != labelStyle ||
      old.textScaler != textScaler ||
      old.textDirection != textDirection;

  @override
  bool shouldRebuildSemantics(covariant _GraphPainter old) =>
      old.items != items ||
      old.rotation != rotation ||
      old.tilt != tilt ||
      old.textDirection != textDirection ||
      old.onOpen != onOpen;
}
