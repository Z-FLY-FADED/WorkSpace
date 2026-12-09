import 'package:flutter/material.dart';
import '../../core/theme/atlas_theme.dart';

class AtlasBrand extends StatelessWidget {
  const AtlasBrand({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox.square(
        dimension: compact ? 34 : 46,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(compact ? 10 : 14),
          child: Image.asset(
            'assets/branding/workspace-logo.png',
            excludeFromSemantics: true,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            cacheWidth: compact ? 128 : 192,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'WorkSpace',
            style: TextStyle(
              fontSize: compact ? 19 : 26,
              fontWeight: FontWeight.w700,
              letterSpacing: -.6,
              height: 1.2,
              color: AtlasColors.text,
            ),
          ),
        ),
      ),
    ],
  );
}

class AtlasBadge extends StatelessWidget {
  const AtlasBadge(
    this.label, {
    super.key,
    this.color = AtlasColors.muted,
    this.icon,
  });
  final String label;
  final Color color;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .085),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

class AtlasIconTile extends StatelessWidget {
  const AtlasIconTile(
    this.icon, {
    super.key,
    this.color = AtlasColors.accent,
    this.size = 34,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(size * .32),
      ),
      child: Icon(icon, size: size * .52, color: color),
    ),
  );
}

class AtlasPanel extends StatelessWidget {
  const AtlasPanel({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.action,
    this.icon,
    this.padding = const EdgeInsets.all(22),
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? action;
  final IconData? icon;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                AtlasIconTile(icon!),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              ?action,
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 5),
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}

class AtlasPageHeader extends StatelessWidget {
  const AtlasPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.eyebrow,
    this.trailing,
  });
  final String title, subtitle;
  final String? eyebrow;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final heading = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) ...[
            Text(
              eyebrow!,
              style: const TextStyle(
                color: AtlasColors.accent,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 7),
          ],
          Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            subtitle,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AtlasColors.muted),
          ),
        ],
      );
      return constraints.maxWidth < 560
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                if (trailing != null) ...[
                  const SizedBox(height: 16),
                  trailing!,
                ],
              ],
            )
          : Row(
              children: [
                Expanded(child: heading),
                if (trailing != null) ...[const SizedBox(width: 24), trailing!],
              ],
            );
    },
  );
}

class AtlasEmptyState extends StatelessWidget {
  const AtlasEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AtlasIconTile(icon, size: 50),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (description != null) ...[
          const SizedBox(height: 6),
          Text(
            description!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}

class AtlasEntrance extends StatelessWidget {
  const AtlasEntrance({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 230),
      curve: AtlasStyle.easeOut,
      child: child,
      builder: (_, value, content) => Transform.translate(
        offset: Offset(0, reduced ? 0 : 6 * (1 - value)),
        transformHitTests: false,
        child: Opacity(
          opacity: reduced ? 1 : .82 + .18 * value,
          child: content,
        ),
      ),
    );
  }
}
