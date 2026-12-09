import '../planning/planning.dart';
import '../workspace/entity.dart';
import 'career_link.dart';

Uri? applicationLink(WorkspaceEntity record) =>
    careerLink(record.text('posting_url')) ??
    careerLink(record.text('channel'));

DateTime? applicationDay(String value) =>
    parseDay(value.trim()) ?? parseTimestamp(value.trim())?.toLocal();

String applicationStatus(WorkspaceEntity record) {
  final status = record.text('status').trim();
  return status.isEmpty ? '待投递' : status;
}

DateTime? applicationFollowUpDay(WorkspaceEntity record) {
  if (['结束', '未通过', '已撤回'].contains(applicationStatus(record))) return null;
  final day = applicationDay(record.text('follow_up_on'));
  return day == null ? null : dateOnly(day);
}

bool applicationNeedsFollowUp(WorkspaceEntity record, DateTime now) {
  final due = applicationFollowUpDay(record);
  return due != null && !due.isAfter(dateOnly(now));
}

int compareApplicationFollowUps(WorkspaceEntity first, WorkspaceEntity second) {
  final firstDay = applicationFollowUpDay(first);
  final secondDay = applicationFollowUpDay(second);
  if (firstDay != null && secondDay == null) return -1;
  if (firstDay == null && secondDay != null) return 1;
  if (firstDay != null && secondDay != null) {
    final byDay = firstDay.compareTo(secondDay);
    if (byDay != 0) return byDay;
  }
  return (second.updatedAt?.millisecondsSinceEpoch ?? 0).compareTo(
    first.updatedAt?.millisecondsSinceEpoch ?? 0,
  );
}

Map<String, dynamic> applicationProgress(
  WorkspaceEntity? record,
  Map<String, dynamic> next,
  DateTime now,
) {
  final previous = record?.text('status').trim() ?? '';
  final existing = (record?.version ?? 0) > 0;
  final status = next['status']?.toString().trim() ?? '';
  if (status.isEmpty || (existing && status == previous)) return next;
  return {
    ...next,
    'progress_history': [
      ...?record?.list('progress_history'),
      {
        if (existing && previous.isNotEmpty) 'from': previous,
        'status': status,
        'at': now.toUtc().toIso8601String(),
      },
    ],
  };
}

Map<String, dynamic> markApplicationSubmitted(
  WorkspaceEntity record,
  DateTime now,
) => applicationProgress(record, {
  ...record.payload,
  'status': '已投递',
  if (record.text('applied_at').trim().isEmpty) 'applied_at': dayKey(now),
  if (['', '准备投递'].contains(record.text('next_action'))) 'next_action': '等待反馈',
  'updated_at': now.toUtc().toIso8601String(),
}, now);
