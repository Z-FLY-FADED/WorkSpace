import '../planning/planning.dart';
import 'entity.dart';

enum AgendaScope {
  today('今日', '今天没有待推进任务'),
  overdue('逾期', '没有逾期任务'),
  upcoming('未来 7 天', '未来 7 天没有已排期任务'),
  unscheduled('待排期', '所有待办都有执行日期或截止日期'),
  completed('今日已完成', '今天还没有完成记录');

  const AgendaScope(this.label, this.emptyLabel);
  final String label, emptyLabel;
}

class AgendaTask {
  AgendaTask(this.entity)
    : activeOn = _localDay(entity.text('active_on')),
      dueOn = _localDay(entity.text('date')),
      completedOn =
          _localDay(entity.text('completed_on')) ??
          _localDay(entity.text('completed_at'));

  final WorkspaceEntity entity;
  final DateTime? activeOn, dueOn, completedOn;
  bool get done => entity.flag('done');
  bool get repeats =>
      entity.text('repeat_rule', 'none') != 'none' &&
      entity.text('repeat_rule', 'none').isNotEmpty;

  // A completed repeat advances its execution date but keeps the original
  // deadline in the saved task. Use that deadline only for its own occurrence.
  DateTime? get deadline =>
      repeats &&
          dueOn != null &&
          completedOn != null &&
          activeOn != null &&
          activeOn!.isAfter(completedOn!) &&
          dueOn!.isBefore(activeOn!)
      ? null
      : dueOn;

  DateTime? get _effectiveDueOn => deadline ?? activeOn;

  bool canComplete(DateTime today) =>
      !repeats || !(activeOn?.isAfter(today) ?? false);
  bool isOverdue(DateTime today) =>
      !done && (_effectiveDueOn?.isBefore(today) ?? false);
  bool get isUnscheduled => _effectiveDueOn == null;

  bool inScope(AgendaScope scope, DateTime today) {
    if (scope == AgendaScope.completed) {
      return completedOn == today ||
          entity
              .list('completion_history')
              .whereType<Map>()
              .any(
                (entry) =>
                    _localDay(
                      (entry['completedOn'] ??
                                  entry['completed_on'] ??
                                  entry['completedAt'] ??
                                  entry['completed_at'])
                              ?.toString() ??
                          '',
                    ) ==
                    today,
              );
    }
    if (done) return false;
    return switch (scope) {
      AgendaScope.overdue => isOverdue(today),
      AgendaScope.today =>
        isOverdue(today) ||
            deadline == today ||
            (activeOn != null && !activeOn!.isAfter(today)) ||
            (isUnscheduled && entity.text('horizon', '今日') == '今日'),
      AgendaScope.upcoming => nextDate(today) != null,
      AgendaScope.unscheduled => isUnscheduled,
      AgendaScope.completed => false,
    };
  }

  DateTime? nextDate(DateTime today) {
    final end = DateTime(today.year, today.month, today.day + 7);
    final dates =
        [activeOn, deadline]
            .whereType<DateTime>()
            .where((date) => date.isAfter(today) && !date.isAfter(end))
            .toList()
          ..sort();
    return dates.firstOrNull;
  }

  String dateLabel(DateTime today, AgendaScope scope) {
    if (scope == AgendaScope.completed) return '今天完成';
    if (scope == AgendaScope.upcoming) {
      final next = nextDate(today)!;
      return '${next.month}月${next.day}日${next == deadline ? '截止' : '执行'}';
    }
    final date = _effectiveDueOn;
    if (date == null) return '未设置日期';
    final prefix = isOverdue(today)
        ? '逾期'
        : deadline != null
        ? '截止'
        : '执行';
    return '$prefix · ${date.month}月${date.day}日';
  }

  DateTime? _sortDate(AgendaScope scope, DateTime today) => switch (scope) {
    AgendaScope.upcoming => nextDate(today),
    AgendaScope.overdue => _effectiveDueOn,
    _ => deadline,
  };
}

List<AgendaTask> dashboardTasks(
  Iterable<AgendaTask> tasks,
  AgendaScope scope,
  DateTime today,
) => tasks.where((task) => task.inScope(scope, today)).toList()
  ..sort((a, b) {
    const priorities = {'优先': 0, '一般': 1, '不重要': 2};
    final dateOrder = switch ((
      a._sortDate(scope, today),
      b._sortDate(scope, today),
    )) {
      (final DateTime first, final DateTime second) => first.compareTo(second),
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
    };
    if (dateOrder != 0) return dateOrder;
    final priorityOrder = (priorities[a.entity.text('priority')] ?? 1)
        .compareTo(priorities[b.entity.text('priority')] ?? 1);
    if (priorityOrder != 0) return priorityOrder;
    return (b.entity.updatedAt ?? DateTime(1970)).compareTo(
      a.entity.updatedAt ?? DateTime(1970),
    );
  });

DateTime? _localDay(String value) {
  final date = parseDay(value) ?? parseTimestamp(value)?.toLocal();
  return date == null ? null : dateOnly(date);
}
