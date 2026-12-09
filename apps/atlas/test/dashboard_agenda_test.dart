import 'package:atlas_workspace/features/planning/planning.dart';
import 'package:atlas_workspace/features/workspace/dashboard_agenda.dart';
import 'package:atlas_workspace/features/workspace/dashboard_page.dart';
import 'package:atlas_workspace/features/workspace/entity.dart';
import 'package:atlas_workspace/features/workspace/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'controller_test.dart' show FakeRepository;

void main() {
  final today = DateTime(2026, 11, 9);
  AgendaTask task(String id, Map<String, dynamic> fields) =>
      AgendaTask(WorkspaceEntity(id: id, kind: 'tasks', payload: fields));

  test('Agenda separates due dates, execution dates and undated work', () {
    final tasks = [
      task('legacy-today', {}),
      task('weekly-no-date', {'horizon': '本周'}),
      task('late', {'date': '2026-11-08', 'priority': '一般'}),
      task('missed-execution', {'active_on': '2026-11-04'}),
      task('future-deadline', {
        'active_on': '2026-11-04',
        'date': '2026-11-12',
      }),
      task('due-today', {'date': '2026-11-09', 'priority': '优先'}),
      task('start-today', {'active_on': '2026-11-09'}),
      task('upcoming', {'active_on': '2026-11-10', 'date': '2026-11-13'}),
      task('end-of-week', {'date': '2026-11-16'}),
      task('outside-week', {'date': '2026-11-17'}),
      task('already-done', {'done': true, 'date': '2026-11-08'}),
      task('done-execution', {'done': true, 'active_on': '2026-11-04'}),
    ];
    Iterable<String> ids(AgendaScope scope) =>
        dashboardTasks(tasks, scope, today).map((item) => item.entity.id);
    expect(
      ids(AgendaScope.today),
      unorderedEquals([
        'late',
        'due-today',
        'start-today',
        'legacy-today',
        'missed-execution',
        'future-deadline',
      ]),
    );
    expect(ids(AgendaScope.today).take(2), ['late', 'due-today']);
    expect(ids(AgendaScope.overdue), ['missed-execution', 'late']);
    expect(ids(AgendaScope.upcoming), [
      'upcoming',
      'future-deadline',
      'end-of-week',
    ]);
    expect(
      ids(AgendaScope.unscheduled),
      unorderedEquals(['weekly-no-date', 'legacy-today']),
    );
  });

  test('A finished recurring occurrence remains in today history', () {
    final repeated = task('repeat', {
      'active_on': '2026-11-10',
      'date': '2026-11-08',
      'repeat_rule': 'daily',
      'completion_history': [
        {'completedOn': '2026-11-09'},
      ],
      'completed_on': '2026-11-09',
    });
    expect(repeated.inScope(AgendaScope.overdue, today), isFalse);
    expect(repeated.inScope(AgendaScope.today, today), isFalse);
    expect(repeated.inScope(AgendaScope.upcoming, today), isTrue);
    expect(repeated.inScope(AgendaScope.completed, today), isTrue);
    expect(repeated.canComplete(today), isFalse);
    expect(repeated.dateLabel(today, AgendaScope.upcoming), '11月10日执行');
    final afterNextExecution = DateTime(2026, 11, 11);
    expect(repeated.inScope(AgendaScope.overdue, afterNextExecution), isTrue);
    expect(
      repeated.dateLabel(afterNextExecution, AgendaScope.overdue),
      '逾期 · 11月10日',
    );
    expect(
      task('legacy-done', {
        'done': '1',
        'completed_at': '2026-11-09T12:30:00',
      }).inScope(AgendaScope.completed, today),
      isTrue,
    );
  });

  testWidgets('The overdue chip lists tasks past their execution date', (
    tester,
  ) async {
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final repository = FakeRepository()
      ..rows.add(
        task('missed', {
          'title': '只设置执行日期的待办',
          'active_on': dayKey(yesterday),
        }).entity,
      );
    final controller = WorkspaceController(repository);
    try {
      await controller.start();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardPage(controller: controller, onNavigate: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final overdue = find.widgetWithText(ChoiceChip, '逾期');
      await tester.ensureVisible(overdue);
      await tester.tap(overdue);
      await tester.pumpAndSettle();

      expect(find.byTooltip('逾期 · 1 项'), findsOneWidget);
      expect(find.text('只设置执行日期的待办'), findsOneWidget);
      expect(
        find.text('逾期 · ${yesterday.month}月${yesterday.day}日'),
        findsOneWidget,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
