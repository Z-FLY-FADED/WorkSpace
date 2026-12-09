import 'package:flutter/material.dart';
import '../../core/theme/atlas_theme.dart';
import '../../shared/widgets/atlas_widgets.dart';
import 'catalog.dart';
import 'entity.dart';
import 'workspace_controller.dart';

enum _SearchScope {
  all('全部'),
  modules('功能'),
  planning('任务与项目', ['tasks', 'projects', 'reminders', 'task_subtasks']),
  knowledge('笔记与知识', ['quick_notes', 'knowledge', 'weekly_reviews']),
  other('其他记录', ['applications', 'learning_cards', 'watchlist_items']);

  const _SearchScope(this.label, [this.kinds = const []]);
  final String label;
  final List<String> kinds;
}

class WorkspaceSearch extends StatefulWidget {
  const WorkspaceSearch({
    super.key,
    required this.controller,
    required this.navigation,
    required this.onNavigate,
    required this.onOpenEntity,
  });
  final WorkspaceController controller;
  final List<(String, String, IconData, String)> navigation;
  final ValueChanged<String> onNavigate, onOpenEntity;
  @override
  State<WorkspaceSearch> createState() => _WorkspaceSearchState();
}

class _WorkspaceSearchState extends State<WorkspaceSearch> {
  final _input = TextEditingController();
  final _field = FocusNode();
  var _query = '';
  var _scope = _SearchScope.all;
  var _limit = 20;

  @override
  void dispose() {
    _input.dispose();
    _field.dispose();
    super.dispose();
  }

  void _updateQuery(String query) => setState(() {
    _query = query;
    _limit = 20;
  });

  void _open(String key, {bool module = false}) {
    Navigator.pop(context);
    if (module) {
      widget.onNavigate(key);
    } else {
      widget.onOpenEntity(key);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final query = _query.trim().toLowerCase();
      final words = query.split(RegExp(r'\s+'));
      bool matches(String input) => words.every(input.toLowerCase().contains);
      final showModules =
          _scope == _SearchScope.all || _scope == _SearchScope.modules;
      final modules = showModules
          ? widget.navigation.where((module) {
              if (query.isNotEmpty) return matches('${module.$2} ${module.$4}');
              return _scope == _SearchScope.modules ||
                  const [
                    'tasks',
                    'projects',
                    'quick_notes',
                    'knowledge',
                    'languages',
                    'ai',
                  ].contains(module.$1);
            }).toList()
          : <(String, String, IconData, String)>[];
      final kinds = _scope == _SearchScope.all
          ? _SearchScope.values.expand((scope) => scope.kinds).toSet()
          : _scope.kinds.toSet();
      final records = <(WorkspaceEntity, CollectionSpec, int)>[];
      if (query.isNotEmpty && kinds.isNotEmpty) {
        for (final entry in widget.controller.all) {
          if (entry.deletedAt != null || !kinds.contains(entry.kind)) continue;
          final spec = specFor(entry.kind);
          final title = entry.text(spec.titleKey).toLowerCase();
          final fields = spec.fields
              .where((field) => field.type != FieldType.relation)
              .map((field) => entry.text(field.key))
              .join(' ');
          if (!matches('${spec.label} $fields')) continue;
          final rank = title == query
              ? 0
              : matches(title)
              ? 1
              : 2;
          records.add((entry, spec, rank));
        }
        records.sort((a, b) {
          final rank = a.$3.compareTo(b.$3);
          if (rank != 0) return rank;
          return (b.$1.updatedAt ?? DateTime(1970)).compareTo(
            a.$1.updatedAt ?? DateTime(1970),
          );
        });
      }
      void submit(String _) {
        if (query.isEmpty) return;
        if (records.isNotEmpty) {
          _open(records.first.$1.id);
        } else if (modules.isNotEmpty) {
          _open(modules.first.$1, module: true);
        }
      }

      return Dialog(
        insetPadding: const EdgeInsets.all(12),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 660,
          height: 590,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        focusNode: _field,
                        autofocus: true,
                        onChanged: _updateQuery,
                        onSubmitted: submit,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: '搜索标题、正文或功能',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空关键词',
                                  onPressed: () {
                                    _input.clear();
                                    _updateQuery('');
                                    _field.requestFocus();
                                  },
                                  icon: const Icon(
                                    Icons.backspace_outlined,
                                    size: 17,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭搜索',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final scope in _SearchScope.values)
                          ChoiceChip(
                            label: Text(scope.label),
                            showCheckmark: false,
                            selected: _scope == scope,
                            onSelected: (_) => setState(() {
                              _scope = scope;
                              _limit = 20;
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    const Divider(),
                    if (records.isNotEmpty) ...[
                      _group('${records.length} 条匹配记录'),
                      for (final (entry, spec, _) in records.take(_limit))
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          leading: AtlasIconTile(
                            spec.icon,
                            color: AtlasColors.teal,
                          ),
                          title: Text(
                            entry.text(spec.titleKey).trim().split('\n').first,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(spec.label),
                          onTap: () => _open(entry.id),
                        ),
                      if (_limit < records.length)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => setState(() => _limit += 20),
                            child: const Text('加载更多匹配记录'),
                          ),
                        ),
                    ],
                    if (modules.isNotEmpty) ...[
                      _group(query.isEmpty ? '功能入口' : '匹配的功能'),
                      for (final module in modules)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          leading: AtlasIconTile(module.$3),
                          title: Text(module.$2),
                          subtitle: Text(module.$4),
                          trailing: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                          ),
                          onTap: () => _open(module.$1, module: true),
                        ),
                    ],
                    if (modules.isEmpty && records.isEmpty)
                      AtlasEmptyState(
                        icon: query.isEmpty
                            ? Icons.search_rounded
                            : Icons.search_off_rounded,
                        title: query.isEmpty ? '输入关键词搜索记录' : '没有匹配结果',
                        description: query.isEmpty
                            ? '可以用空格分隔多个关键词。'
                            : '换一个关键词或切换搜索范围。',
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _group(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 14, 8, 5),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(color: AtlasColors.muted),
      ),
    ),
  );
}
