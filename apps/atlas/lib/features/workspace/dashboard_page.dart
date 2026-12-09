import 'package:flutter/material.dart';
import '../../core/theme/atlas_theme.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../../shared/widgets/collection_page.dart';
import '../../shared/widgets/entity_editor.dart';
import '../planning/planning.dart';
import 'catalog.dart';
import 'dashboard_agenda.dart';
import 'entity.dart';
import 'workspace_controller.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.controller,
    required this.onNavigate,
    this.userName = '',
  });
  final WorkspaceController controller;
  final ValueChanged<String> onNavigate;
  final String userName;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  static const _pageSize = 5;
  var _scope = AgendaScope.today;
  var _limit = _pageSize;
  final _agendaKey = GlobalKey();
  WorkspaceController get controller => widget.controller;

  void _selectScope(AgendaScope scope, {bool reveal = false}) {
    setState(() {
      _scope = scope;
      _limit = _pageSize;
    });
    final agenda = _agendaKey.currentContext;
    if (reveal && agenda != null) {
      Scrollable.ensureVisible(
        agenda,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
      );
    }
  }

  void _open(WorkspaceEntity entity) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          EntityDetailPage(controller: controller, entityId: entity.id),
    ),
  );

  void _create(String kind) => editEntity(context, controller, specFor(kind));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final now = DateTime.now();
      final today = dateOnly(now);
      final tasks = controller.items('tasks');
      final agendaTasks = tasks.map(AgendaTask.new).toList();
      final agenda = {
        for (final scope in AgendaScope.values)
          scope: dashboardTasks(agendaTasks, scope, today),
      };
      return LayoutBuilder(
        builder: (context, bounds) {
          final wide = bounds.maxWidth >= 900;
          final agendaPanel = KeyedSubtree(
            key: _agendaKey,
            child: _agenda(agenda, today),
          );
          final projects = _projects(tasks);
          final focus = _focus(today);
          final reminders = _reminders(now);
          final recent = _recent();
          return RefreshIndicator(
            onRefresh: controller.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.all(bounds.maxWidth < 600 ? 16 : 28),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1320),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AtlasEntrance(child: _header(now, agenda)),
                        const SizedBox(height: 18),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 7,
                                child: Column(
                                  children: [
                                    agendaPanel,
                                    const SizedBox(height: 18),
                                    projects,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 18),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  children: [
                                    focus,
                                    const SizedBox(height: 18),
                                    reminders,
                                    const SizedBox(height: 18),
                                    recent,
                                  ],
                                ),
                              ),
                            ],
                          )
                        else ...[
                          agendaPanel,
                          const SizedBox(height: 16),
                          reminders,
                          const SizedBox(height: 16),
                          focus,
                          const SizedBox(height: 16),
                          projects,
                          const SizedBox(height: 16),
                          recent,
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  Widget _header(DateTime now, Map<AgendaScope, List<AgendaTask>> agenda) {
    final theme = Theme.of(context).textTheme;
    final weekday = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    final motto = controller
        .items('profiles')
        .firstOrNull
        ?.text('motto')
        .trim();
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${now.month}月${now.day}日 · ${weekday[now.weekday - 1]}',
          style: theme.labelLarge?.copyWith(color: AtlasColors.accent),
        ),
        const SizedBox(height: 7),
        Semantics(
          header: true,
          child: Text('今日工作台', style: theme.headlineLarge),
        ),
        if (widget.userName.isNotEmpty && widget.userName != '我的空间')
          Text(
            widget.userName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.bodyMedium?.copyWith(color: AtlasColors.muted),
          ),
        if (motto != null && motto.isNotEmpty)
          Text(
            motto,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.bodySmall,
          ),
        const SizedBox(height: 17),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: controller.saving ? null : () => _create('tasks'),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('添加任务'),
            ),
            OutlinedButton.icon(
              onPressed: controller.saving
                  ? null
                  : () => _create('quick_notes'),
              icon: const Icon(Icons.edit_note_outlined, size: 19),
              label: const Text('新建笔记'),
            ),
          ],
        ),
      ],
    );
    const stats = [
      (AgendaScope.today, '待推进任务', Icons.checklist_rounded, AtlasColors.accent),
      (
        AgendaScope.overdue,
        '逾期任务',
        Icons.event_busy_outlined,
        AtlasColors.rose,
      ),
      (AgendaScope.completed, '今日完成', Icons.task_alt_rounded, AtlasColors.teal),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [AtlasColors.surface, Color(0xFFE3EDFE)],
        ),
        borderRadius: BorderRadius.circular(AtlasStyle.panelRadius + 4),
        border: Border.all(color: AtlasColors.border),
        boxShadow: AtlasStyle.chromeShadow,
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          final split = bounds.maxWidth >= 720;
          final inset = bounds.maxWidth < 520 ? 15.0 : 24.0;
          final metrics = IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, (scope, label, icon, color))
                    in stats.indexed) ...[
                  if (index > 0) const SizedBox(width: 7),
                  Expanded(
                    child: Semantics(
                      selected: _scope == scope,
                      child: OutlinedButton(
                        onPressed: () => _selectScope(scope, reveal: true),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: _scope == scope
                              ? AtlasColors.accentSoft
                              : AtlasColors.surface.withValues(alpha: .79),
                          side: BorderSide(
                            color: _scope == scope
                                ? AtlasColors.accent.withValues(alpha: .30)
                                : AtlasColors.border,
                          ),
                          alignment: AlignmentDirectional.topStart,
                          padding: EdgeInsets.symmetric(
                            horizontal: bounds.maxWidth < 440 ? 9 : 14,
                            vertical: 12,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon, size: 18, color: color),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${agenda[scope]!.length}',
                                style: theme.headlineMedium?.copyWith(
                                  color: color,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
          return Padding(
            padding: EdgeInsets.all(inset),
            child: split
                ? Row(
                    children: [
                      Expanded(flex: 5, child: heading),
                      const SizedBox(width: 24),
                      Expanded(flex: 6, child: metrics),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [heading, const SizedBox(height: 18), metrics],
                  ),
          );
        },
      ),
    );
  }

  Widget _agenda(Map<AgendaScope, List<AgendaTask>> agenda, DateTime today) {
    final visible = agenda[_scope]!;
    return AtlasPanel(
      title: '任务日程',
      icon: Icons.calendar_today_outlined,
      padding: const EdgeInsets.all(16),
      action: TextButton(
        onPressed: () => widget.onNavigate('tasks'),
        child: const Text('全部任务'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 7,
            runSpacing: 5,
            children: [
              for (final scope in AgendaScope.values)
                ChoiceChip(
                  label: Text(scope.label),
                  tooltip: '${scope.label} · ${agenda[scope]!.length} 项',
                  showCheckmark: false,
                  selected: scope == _scope,
                  onSelected: (_) => _selectScope(scope),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          if (visible.isEmpty)
            _empty(_scope.emptyLabel)
          else ...[
            for (final task in visible.take(_limit)) ...[
              _taskRow(task, today),
              const Divider(),
            ],
            if (_limit < visible.length)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _limit += _pageSize),
                  child: Text('查看更多（还有 ${visible.length - _limit} 项）'),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _taskRow(AgendaTask task, DateTime today) {
    final entity = task.entity;
    final completed = _scope == AgendaScope.completed;
    final detail = [
      task.dateLabel(today, _scope),
      if (!completed && entity.text('priority') == '优先') '优先',
    ].join('  /  ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: completed
          ? const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Icon(Icons.check_circle_outline, color: AtlasColors.teal),
            )
          : Semantics(
              label: '完成 ${entity.text('title')}',
              child: Checkbox(
                value: false,
                onChanged: controller.saving || !task.canComplete(today)
                    ? null
                    : (_) => runAction(
                        context,
                        () => controller.save(
                          entity,
                          toggleTask(entity, DateTime.now()),
                        ),
                      ),
              ),
            ),
      title: Text(
        entity.text('title'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        detail,
        style: TextStyle(
          color: task.isOverdue(today) && !completed
              ? Theme.of(context).colorScheme.error
              : AtlasColors.muted,
        ),
      ),
      trailing: completed
          ? const Icon(Icons.chevron_right_rounded, size: 18)
          : IconButton(
              tooltip: controller.isFocusing ? '已有专注计时' : '专注此任务',
              onPressed: controller.isFocusing || !task.canComplete(today)
                  ? null
                  : () {
                      controller.startFocus(task: entity);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已开始计时，可在专注面板结束并保存。')),
                      );
                    },
              icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
            ),
      onTap: () => _open(entity),
    );
  }

  Widget _focus(DateTime today) {
    final sessions = controller.items('focus_sessions').where((session) {
      final time = parseTimestamp(session.text('completed_at'))?.toLocal();
      return time != null && dateOnly(time) == today;
    }).toList();
    final seconds = sessions.fold<int>(
      0,
      (sum, e) => sum + e.number('seconds'),
    );
    final latest = sessions.firstOrNull;
    final text = Theme.of(context).textTheme;
    return AtlasPanel(
      title: '专注计时',
      icon: Icons.timer_outlined,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<int>(
            valueListenable: controller.focusElapsed,
            builder: (context, elapsed, _) {
              final mins = (elapsed ~/ 60).toString().padLeft(2, '0');
              final secs = (elapsed % 60).toString().padLeft(2, '0');
              return Row(
                children: [
                  Expanded(
                    child: Text(
                      '$mins:$secs',
                      style: text.headlineLarge?.copyWith(
                        color: AtlasColors.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (controller.isFocusing)
                    const AtlasBadge('进行中', color: AtlasColors.teal),
                ],
              );
            },
          ),
          if (controller.focusTaskTitle case final String title)
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(
            '今日已记录 ${sessions.length} 次 · ${seconds < 60 && seconds > 0 ? '$seconds 秒' : '${seconds ~/ 60} 分钟'}',
            style: text.bodySmall,
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: controller.saving
                ? null
                : () => runAction(context, () async {
                    if (controller.isFocusing) {
                      await controller.finishFocus();
                    } else {
                      controller.startFocus();
                    }
                  }),
            icon: Icon(
              controller.isFocusing
                  ? Icons.stop_rounded
                  : Icons.play_arrow_rounded,
            ),
            label: Text(controller.isFocusing ? '结束并保存' : '开始专注'),
          ),
          if (latest != null && !controller.isFocusing) ...[
            const SizedBox(height: 10),
            Text(
              '最近一次 · ${latest.text('task_title', '专注时刻')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  Widget _reminders(DateTime now) {
    final reminders =
        [
          for (final reminder in controller.items('reminders'))
            if (!reminder.flag('done'))
              (reminder, parseTimestamp(reminder.text('remind_at'))?.toLocal()),
        ]..sort(
          (a, b) => (a.$2 ?? DateTime(9999)).compareTo(b.$2 ?? DateTime(9999)),
        );
    final due = reminders.where(
      (row) => row.$2 != null && !row.$2!.isAfter(now),
    );
    return AtlasPanel(
      title: '提醒',
      icon: Icons.notifications_none_rounded,
      subtitle: due.isEmpty ? null : '${due.length} 条已到提醒时间',
      padding: const EdgeInsets.all(16),
      action: TextButton(
        onPressed: () => widget.onNavigate('reminders'),
        child: const Text('全部提醒'),
      ),
      child: reminders.isEmpty
          ? _empty('没有未完成提醒')
          : Column(
              children: [
                for (final (item, time) in reminders.take(3))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      item.text('title'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      time == null
                          ? '未设置有效时间'
                          : displayTimestamp(item.text('remind_at')),
                      style: TextStyle(
                        color: time != null && !time.isAfter(now)
                            ? Theme.of(context).colorScheme.error
                            : AtlasColors.muted,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: '完成提醒',
                      icon: const Icon(Icons.done_rounded, size: 19),
                      onPressed: controller.saving
                          ? null
                          : () => runAction(
                              context,
                              () => controller.save(item, {
                                ...item.payload,
                                'done': true,
                              }),
                            ),
                    ),
                    onTap: () => _open(item),
                  ),
              ],
            ),
    );
  }

  Widget _projects(List<WorkspaceEntity> tasks) {
    final projects = controller
        .items('projects')
        .where((project) => !['已完成', '已暂停'].contains(project.text('status')));
    return AtlasPanel(
      title: '进行中项目',
      icon: Icons.folder_open_outlined,
      padding: const EdgeInsets.all(16),
      action: TextButton(
        onPressed: () => widget.onNavigate('projects'),
        child: const Text('全部项目'),
      ),
      child: projects.isEmpty
          ? _empty('没有进行中的项目')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final project in projects.take(3))
                  InkWell(
                    onTap: () => _open(project),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(project.text('title'))),
                              const SizedBox(width: 12),
                              Text(
                                '${(projectProgress(project, tasks) * 100).round()}%',
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          LinearProgressIndicator(
                            value: projectProgress(project, tasks),
                            minHeight: 5,
                            color: AtlasColors.teal,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          if (project.text('next_milestone').isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              '下一步 · ${project.text('next_milestone')}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _recent() {
    final notes = controller.items('quick_notes');
    return AtlasPanel(
      title: '学习与记录',
      icon: Icons.auto_stories_outlined,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (page, label, icon) in [
            ('knowledge', '知识库', Icons.auto_stories_outlined),
            ('quick_notes', '笔记', Icons.edit_note_outlined),
            ('weekly_reviews', '每周总结', Icons.insights_outlined),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, size: 19),
              title: Text(label),
              trailing: const Icon(Icons.chevron_right_rounded, size: 18),
              onTap: () => widget.onNavigate(page),
            ),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.translate_rounded, size: 19),
            title: const Text('语言学习'),
            trailing: const Icon(Icons.chevron_right_rounded, size: 18),
            onTap: () => widget.onNavigate('languages'),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final (language, label) in [('en', '英语学习'), ('ja', '日语学习')])
                TextButton(
                  onPressed: () => widget.onNavigate(language),
                  child: Text(label),
                ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('最近编辑的笔记'),
              subtitle: Text(
                notes.first.text('content'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => _open(notes.first),
            ),
          ],
        ],
      ),
    );
  }

  Widget _empty(String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Text(label, style: Theme.of(context).textTheme.bodySmall),
  );
}
