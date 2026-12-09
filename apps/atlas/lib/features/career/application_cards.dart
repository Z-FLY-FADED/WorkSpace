import 'package:flutter/material.dart';

import '../../core/theme/atlas_theme.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../planning/planning.dart';
import '../workspace/entity.dart';
import 'career_tracking.dart';

class ApplicationScopeCards extends StatelessWidget {
  const ApplicationScopeCards({
    super.key,
    required this.records,
    required this.now,
    required this.status,
    required this.followUpsOnly,
    required this.onSelect,
  });

  final List<WorkspaceEntity> records;
  final DateTime now;
  final String status;
  final bool followUpsOnly;
  final void Function(String status, bool followUpsOnly) onSelect;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    var followUps = 0;
    for (final record in records) {
      counts.update(
        applicationStatus(record),
        (value) => value + 1,
        ifAbsent: () => 1,
      );
      if (applicationNeedsFollowUp(record, now)) followUps++;
    }
    final scopes = [
      (
        '全部记录',
        records.length,
        '',
        false,
        Icons.list_alt_rounded,
        AtlasColors.accent,
      ),
      ('需跟进', followUps, '', true, Icons.event_busy_outlined, AtlasColors.rose),
      (
        '待投递',
        counts['待投递'] ?? 0,
        '待投递',
        false,
        Icons.outbox_outlined,
        AtlasColors.amber,
      ),
      (
        '面试',
        counts['面试'] ?? 0,
        '面试',
        false,
        Icons.groups_outlined,
        AtlasColors.teal,
      ),
    ];
    const gap = 8.0;
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, bounds) {
        final labelSize = MediaQuery.textScalerOf(context).scale(14);
        final columns = bounds.maxWidth >= 580 && labelSize <= 21 ? 4 : 2;
        final width = (bounds.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: scopes.map((scope) {
            final (label, count, filter, dueOnly, icon, tone) = scope;
            final selected = dueOnly
                ? followUpsOnly
                : !followUpsOnly && filter == status;
            return SizedBox(
              width: width,
              child: Semantics(
                selected: selected,
                child: Material(
                  color: selected
                      ? Color.alphaBlend(
                          tone.withValues(alpha: .08),
                          AtlasColors.surface,
                        )
                      : AtlasColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      AtlasStyle.controlRadius,
                    ),
                    side: BorderSide(
                      color: selected
                          ? tone.withValues(alpha: .55)
                          : AtlasColors.border,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onSelect(filter, dueOnly),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(icon, color: tone, size: 17),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  label,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '$count',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: tone,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class ApplicationRecordCard extends StatelessWidget {
  const ApplicationRecordCard({
    super.key,
    required this.record,
    required this.now,
    required this.onOpen,
    required this.onEdit,
  });

  final WorkspaceEntity record;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = applicationStatus(record);
    final statusColor = switch (status) {
      '待投递' => AtlasColors.amber,
      '已投递' => AtlasColors.blue,
      '笔试' || '面试' => AtlasColors.accent,
      'Offer' => AtlasColors.teal,
      '未通过' => AtlasColors.rose,
      _ => AtlasColors.muted,
    };
    final due = applicationFollowUpDay(record);
    final today = dateOnly(now);
    final dueNow = due != null && !due.isAfter(today);
    final followUp = due == null
        ? ''
        : due.isBefore(today)
        ? '跟进逾期 · ${dayKey(due)}'
        : dueNow
        ? '今日跟进'
        : '跟进 · ${dayKey(due)}';
    final submitted = record.text('applied_at').trim();
    final submittedDay = applicationDay(submitted);
    final next = record.text('next_action').trim();

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      record.text('company', '未填写公司'),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.topRight,
                      child: AtlasBadge(status, color: statusColor),
                    ),
                  ),
                ],
              ),
              Text(
                record.text('role', '未填写岗位'),
                style: theme.textTheme.bodyMedium,
              ),
              if (followUp.isNotEmpty || submitted.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (followUp.isNotEmpty)
                      AtlasBadge(
                        followUp,
                        icon: Icons.event_outlined,
                        color: dueNow ? AtlasColors.rose : AtlasColors.blue,
                      ),
                    if (submitted.isNotEmpty)
                      AtlasBadge(
                        '投递 · ${submittedDay == null ? submitted : dayKey(submittedDay)}',
                      ),
                  ],
                ),
              ],
              if (next.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '下一步 · $next',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const Spacer(),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_calendar_outlined, size: 17),
                  label: const Text('更新进展'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
