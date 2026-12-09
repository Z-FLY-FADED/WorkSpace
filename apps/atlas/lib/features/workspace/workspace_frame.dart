import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/atlas_theme.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../../shared/widgets/collection_page.dart';
import '../../shared/widgets/entity_editor.dart';
import 'catalog.dart';
import 'workspace_controller.dart';
import 'workspace_search.dart';

const workspaceNavigation = [
  ('home', '工作台', Icons.space_dashboard_outlined, '计划与记录'),
  ('tasks', '个人任务', Icons.check_circle_outline, '计划与记录'),
  ('projects', '项目', Icons.folder_outlined, '计划与记录'),
  ('quick_notes', '笔记', Icons.edit_note_outlined, '计划与记录'),
  ('reminders', '提醒', Icons.notifications_none, '计划与记录'),
  ('applications', '简历投递', Icons.work_outline, '计划与记录'),
  ('knowledge', '知识库', Icons.auto_stories_outlined, '学习与成长'),
  ('languages', '语言学习', Icons.translate_rounded, '学习与成长'),
  ('en', '英语学习', Icons.language, '语言学习'),
  ('ja', '日语学习', Icons.translate, '语言学习'),
  ('weekly_reviews', '每周总结', Icons.insights_outlined, '学习与成长'),
  ('watchlist_items', '股票', Icons.candlestick_chart_outlined, '探索与工具'),
  ('industry_articles', '行业速览', Icons.newspaper_outlined, '探索与工具'),
  ('research', '资料检索', Icons.manage_search, '探索与工具'),
  ('ai', 'AI 助手', Icons.auto_awesome_outlined, '探索与工具'),
  ('profiles', '个人设置', Icons.tune_outlined, '设置'),
  ('data', '数据与恢复', Icons.cloud_sync_outlined, '设置'),
  ('updates', '关于与更新', Icons.system_update_alt_rounded, '设置'),
];

class WorkspaceFrame extends StatelessWidget {
  const WorkspaceFrame({
    super.key,
    required this.controller,
    required this.page,
    required this.onNavigate,
    required this.onLogout,
    required this.child,
    this.userName = '我的空间',
  });
  final WorkspaceController controller;
  final String page, userName;
  final ValueChanged<String> onNavigate;
  final VoidCallback onLogout;
  final Widget child;

  void _search(BuildContext context) => showDialog<void>(
    context: context,
    useRootNavigator: false,
    builder: (_) => WorkspaceSearch(
      controller: controller,
      navigation: workspaceNavigation,
      onNavigate: onNavigate,
      onOpenEntity: (id) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              EntityDetailPage(controller: controller, entityId: id),
        ),
      ),
    ),
  );

  bool get _canCreate => !controller.saving && !controller.loading;

  Future<void> _quickCreate(BuildContext context) async {
    if (!_canCreate) return;
    final kind = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (context) => SimpleDialog(
        title: const Text('快速新建'),
        children: [
          for (final (kind, label) in [
            ('tasks', '任务'),
            ('quick_notes', '笔记'),
            ('reminders', '提醒'),
            ('projects', '项目'),
            ('knowledge', '知识资料'),
            ('applications', '投递记录'),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: TextButton(
                onPressed: () => Navigator.pop(context, kind),
                style: TextButton.styleFrom(
                  foregroundColor: AtlasColors.text,
                  alignment: AlignmentDirectional.centerStart,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                ),
                child: Row(
                  children: [
                    AtlasIconTile(specFor(kind).icon, size: 30),
                    const SizedBox(width: 12),
                    Expanded(child: Text(label)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (context.mounted && kind != null && _canCreate) {
      await editEntity(context, controller, specFor(kind));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1080;
    final item = workspaceNavigation.firstWhere((e) => e.$1 == page);
    final content = Column(
      children: [
        if (controller.error != null)
          MaterialBanner(
            backgroundColor: AtlasColors.roseSoft,
            content: Text(
              controller.error!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            leading: const Icon(
              Icons.cloud_off_outlined,
              size: 20,
              color: AtlasColors.rose,
            ),
            actions: [
              TextButton(
                onPressed: controller.refresh,
                child: const Text('重试'),
              ),
            ],
          ),
        if (controller.saving ||
            (controller.loading && controller.all.isNotEmpty))
          const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: controller.loading && controller.all.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : child,
        ),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _search(context),
        const SingleActivator(
          LogicalKeyboardKey.keyN,
          control: true,
          shift: true,
        ): () =>
            _quickCreate(context),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: wide ? null : _mobileToolbar(context, item.$2),
          drawer: wide
              ? null
              : Drawer(
                  width: 280,
                  child: SafeArea(child: _navigation(context, drawer: true)),
                ),
          body: SafeArea(
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 214,
                        margin: const EdgeInsets.fromLTRB(10, 12, 4, 12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [AtlasColors.surface, AtlasColors.sidebar],
                          ),
                          border: Border.all(color: AtlasColors.border),
                          borderRadius: BorderRadius.circular(
                            AtlasStyle.panelRadius,
                          ),
                          boxShadow: AtlasStyle.chromeShadow,
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: _navigation(context),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            _desktopToolbar(context, item),
                            Expanded(child: content),
                          ],
                        ),
                      ),
                    ],
                  )
                : content,
          ),
          bottomNavigationBar: wide ? null : _mobileNavigation(),
        ),
      ),
    );
  }

  PreferredSizeWidget _mobileToolbar(BuildContext context, String title) =>
      AppBar(
        toolbarHeight: 60,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '搜索工作台',
            onPressed: () => _search(context),
            icon: const Icon(Icons.search_rounded, size: 21),
          ),
          IconButton.filledTonal(
            tooltip: '快速新建',
            onPressed: _canCreate ? () => _quickCreate(context) : null,
            icon: const Icon(Icons.add_rounded, size: 22),
          ),
          IconButton(
            tooltip: controller.connected ? '已同步，点击刷新' : '未连接，点击重试',
            onPressed: controller.loading ? null : controller.refresh,
            icon: Icon(
              controller.connected
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              size: 19,
            ),
          ),
          const SizedBox(width: 6),
        ],
      );

  Widget _desktopToolbar(
    BuildContext context,
    (String, String, IconData, String) item,
  ) => Container(
    margin: const EdgeInsets.fromLTRB(28, 12, 28, 0),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    decoration: _toolbarDecoration(context),
    child: LayoutBuilder(
      builder: (context, bounds) {
        final compact =
            bounds.maxWidth < 680 ||
            MediaQuery.textScalerOf(context).scale(14) > 18;
        final inLanguage = item.$4 == '语言学习';
        return Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  if (!compact) ...[
                    Text(
                      inLanguage ? '学习与成长' : item.$4,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 15,
                        color: AtlasColors.muted,
                      ),
                    ),
                  ],
                  if (inLanguage && !compact)
                    TextButton(
                      onPressed: () => onNavigate('languages'),
                      child: const Text('语言学习'),
                    ),
                  Flexible(
                    child: Text(
                      item.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            if (compact)
              IconButton(
                tooltip: '搜索工作台  Ctrl+K',
                onPressed: () => _search(context),
                icon: const Icon(Icons.search_rounded, size: 20),
              )
            else
              Tooltip(
                message: '搜索工作台',
                child: OutlinedButton(
                  onPressed: () => _search(context),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AtlasColors.sidebar,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: AtlasColors.muted,
                      ),
                      const SizedBox(width: 8),
                      const Text('搜索'),
                      const SizedBox(width: 18),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: AtlasColors.surface,
                          border: Border.all(color: AtlasColors.border),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          child: Text(
                            'Ctrl+K',
                            style: TextStyle(
                              fontSize: 10,
                              color: AtlasColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(width: 8),
            if (compact)
              IconButton.filledTonal(
                tooltip: '快速新建  Ctrl+Shift+N',
                onPressed: _canCreate ? () => _quickCreate(context) : null,
                icon: const Icon(Icons.add_rounded),
              )
            else
              Tooltip(
                message: '快速新建  Ctrl+Shift+N',
                child: FilledButton.tonalIcon(
                  onPressed: _canCreate ? () => _quickCreate(context) : null,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('快速新建'),
                ),
              ),
            const SizedBox(width: 12),
            _syncStatus(),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '重新加载云端数据',
              onPressed: controller.loading ? null : controller.refresh,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        );
      },
    ),
  );

  BoxDecoration _toolbarDecoration(BuildContext context) => BoxDecoration(
    color: AtlasColors.surface.withValues(
      alpha: MediaQuery.highContrastOf(context) ? 1 : .94,
    ),
    border: Border.all(color: AtlasColors.border),
    borderRadius: BorderRadius.circular(AtlasStyle.panelRadius),
    boxShadow: AtlasStyle.chromeShadow,
  );

  Widget _mobileNavigation() => Builder(
    builder: (context) => SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Container(
        decoration: _toolbarDecoration(context),
        clipBehavior: Clip.antiAlias,
        child: NavigationBar(
          backgroundColor: Colors.transparent,
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 185),
          selectedIndex: switch (page) {
            'home' => 0,
            'tasks' => 1,
            'knowledge' => 2,
            _ => 3,
          },
          onDestinationSelected: (index) {
            if (index == 3) {
              Scaffold.of(context).openDrawer();
            } else {
              onNavigate(['home', 'tasks', 'knowledge'][index]);
            }
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.space_dashboard_outlined),
              selectedIcon: Icon(Icons.space_dashboard_rounded),
              label: '工作台',
            ),
            NavigationDestination(
              icon: Icon(Icons.check_circle_outline),
              selectedIcon: Icon(Icons.check_circle),
              label: '任务',
            ),
            NavigationDestination(
              icon: Icon(Icons.auto_stories_outlined),
              selectedIcon: Icon(Icons.auto_stories),
              label: '知识库',
            ),
            NavigationDestination(
              icon: Icon(Icons.grid_view_rounded),
              label: '更多',
            ),
          ],
        ),
      ),
    ),
  );

  Widget _syncStatus() => Tooltip(
    message: controller.lastSynced == null
        ? '尚未同步'
        : '最近同步 ${controller.lastSynced!.toLocal().toString().split('.').first}',
    child: AtlasBadge(
      controller.loading
          ? '同步中'
          : controller.connected
          ? '已同步'
          : '未连接',
      color: controller.loading
          ? AtlasColors.accent
          : controller.connected
          ? AtlasColors.teal
          : AtlasColors.amber,
      icon: controller.connected
          ? Icons.cloud_done_outlined
          : Icons.cloud_off_outlined,
    ),
  );

  Widget _navigation(BuildContext context, {bool drawer = false}) {
    void navigate(String value) {
      if (drawer) Navigator.pop(context);
      onNavigate(value);
    }

    final pendingTasks = controller
        .items('tasks')
        .where((e) => !e.flag('done'))
        .length;
    final reduced = MediaQuery.disableAnimationsOf(context);

    Widget tile((String, String, IconData, String) item) {
      final selected =
          page == item.$1 ||
          (item.$1 == 'languages' && const ['en', 'ja'].contains(page));
      return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Semantics(
          selected: selected,
          child: AnimatedContainer(
            duration: reduced ? Duration.zero : AtlasStyle.fast,
            curve: AtlasStyle.easeOut,
            decoration: BoxDecoration(
              color: selected ? AtlasColors.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(AtlasStyle.controlRadius),
            ),
            child: TextButton(
              onPressed: () => navigate(item.$1),
              style: TextButton.styleFrom(
                foregroundColor: selected
                    ? AtlasColors.accent
                    : AtlasColors.text,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                alignment: AlignmentDirectional.centerStart,
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    item.$3,
                    size: 18,
                    color: selected ? AtlasColors.accent : AtlasColors.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(item.$2)),
                  if (item.$1 == 'tasks' && pendingTasks > 0)
                    AtlasBadge(
                      pendingTasks.toString(),
                      color: AtlasColors.accent,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final rawGroup = workspaceNavigation.firstWhere((e) => e.$1 == page).$4;
    final activeGroup = rawGroup == '语言学习' ? '学习与成长' : rawGroup;
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 14, 14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AtlasBrand(compact: true),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 8, 0, 7),
                child: Text(
                  '计划与记录',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AtlasColors.muted,
                  ),
                ),
              ),
              for (final item in workspaceNavigation.where(
                (e) => e.$4 == '计划与记录',
              ))
                tile(item),
              const SizedBox(height: 15),
              for (final group in ['学习与成长', '探索与工具'])
                Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    key: ValueKey('$group-${activeGroup == group}'),
                    initiallyExpanded:
                        activeGroup == group ||
                        (group == '学习与成长' && activeGroup == '计划与记录'),
                    tilePadding: const EdgeInsets.fromLTRB(13, 0, 10, 0),
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    title: Text(
                      group,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AtlasColors.muted,
                      ),
                    ),
                    iconColor: AtlasColors.muted,
                    collapsedIconColor: AtlasColors.muted,
                    children: [
                      for (final item in workspaceNavigation.where(
                        (e) => e.$4 == group,
                      ))
                        tile(item),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 14),
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: AtlasColors.border, width: .8),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  for (final item in workspaceNavigation.where(
                    (e) => e.$4 == '设置' && e.$1 != 'updates',
                  ))
                    Expanded(
                      child: TextButton.icon(
                        onPressed: () => navigate(item.$1),
                        icon: Icon(item.$3, size: 15),
                        label: Text(
                          item.$2,
                          style: const TextStyle(fontSize: 10),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: page == item.$1
                              ? AtlasColors.accent
                              : AtlasColors.muted,
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () => navigate('updates'),
                  icon: const Icon(Icons.system_update_alt_rounded, size: 15),
                  label: const Text('关于与更新', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(
                    foregroundColor: page == 'updates'
                        ? AtlasColors.accent
                        : AtlasColors.muted,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: AtlasColors.accentSoft,
                    child: Text(
                      userName.isEmpty ? 'A' : userName.characters.first,
                      style: const TextStyle(
                        color: AtlasColors.accent,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Text(
                          '当前账号',
                          style: TextStyle(
                            fontSize: 9,
                            color: AtlasColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '退出登录',
                    onPressed: onLogout,
                    icon: const Icon(Icons.logout_rounded, size: 16),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
