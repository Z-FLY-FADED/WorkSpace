import 'package:flutter/material.dart';

import '../../core/asset_catalog.dart';
import '../../core/theme/atlas_theme.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../../shared/widgets/collection_page.dart';
import '../../shared/widgets/entity_editor.dart';
import '../planning/planning.dart';
import '../workspace/catalog.dart';
import '../workspace/entity.dart';
import '../workspace/workspace_controller.dart';
import 'knowledge_graph.dart';
import 'knowhow_view.dart';

String knowledgeCover(String category) => switch (category) {
  '机械' => 'knowledge-mechanical-design.webp',
  '机器人' => 'knowledge-robot-sim-to-real.webp',
  '嵌入式' => 'knowledge-embedded-interfaces.webp',
  '系统' => 'knowledge-engine-controls.webp',
  _ => 'knowledge-library-hero-v2.webp',
};

class KnowledgePage extends StatefulWidget {
  const KnowledgePage({super.key, required this.controller});
  final WorkspaceController controller;

  @override
  State<KnowledgePage> createState() => _KnowledgePageState();
}

class _KnowledgePageState extends State<KnowledgePage>
    with SingleTickerProviderStateMixin {
  late final _catalog = AssetCatalog.load();
  late final _tabs = TabController(length: 2, vsync: this);
  final _search = TextEditingController();
  String _query = '', _category = '全部';

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _read(Map<String, dynamic> item, {String? entityId}) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => KnowledgeReaderPage(
        controller: widget.controller,
        payload: item,
        entityId: entityId ?? item['_entity_id']?.toString(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final compact = bounds.maxWidth < 600;
      final inset = compact ? 20.0 : 30.0;
      final mapHeight = (bounds.maxHeight * (compact ? .47 : .64)).clamp(
        compact ? 300.0 : 380.0,
        compact ? 460.0 : 620.0,
      );
      return Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(inset, 25, inset, 16),
            child: const AtlasPageHeader(
              title: '知识库',
              subtitle: '从原理图和公式读懂机制，再按实操步骤验证。',
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: inset - 5),
            child: TabBar(
              controller: _tabs,
              tabs: const [
                Tab(text: '知识库'),
                Tab(text: '我的收藏'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _library(inset: inset, mapHeight: mapHeight),
                CollectionPage(
                  controller: widget.controller,
                  kind: 'knowledge',
                  onOpen: (item) => _read(item.payload, entityId: item.id),
                  embedded: true,
                ),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _library({
    required double inset,
    required double mapHeight,
  }) => FutureBuilder<Map<String, dynamic>>(
    future: _catalog,
    initialData: AssetCatalog.cached,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(child: Text('知识库资源读取失败，请稍后重试。'));
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final all = (snapshot.data!['knowledge'] as List)
          .cast<Map<String, dynamic>>();
      final categories = [
        '全部',
        ...{for (final item in all) item['primary_category'].toString()},
      ];
      final query = _query.trim().toLowerCase();
      final terms = query.isEmpty
          ? const <String>[]
          : query.split(RegExp(r'\s+'));
      final books = all.where((item) {
        if (_category != '全部' && item['primary_category'] != _category) {
          return false;
        }
        if (terms.isEmpty) return true;
        final searchable = [
          item['title'],
          item['summary'],
          item['primary_category'],
          item['secondary_category'],
          item['content'],
          item['knowhow'],
        ].whereType<Object>().join(' ').toLowerCase();
        return terms.every(searchable.contains);
      }).toList();
      final mapItems = [
        ...all,
        for (final item in widget.controller.items('knowledge'))
          {...item.payload, '_entity_id': item.id},
      ];

      return LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth - inset * 2;
          final columns = width >= 1060 ? 3 : (width >= 650 ? 2 : 1);
          final scale = MediaQuery.textScalerOf(
            context,
          ).scale(1).clamp(1.0, 1.6);
          return CustomScrollView(
            key: const PageStorageKey('knowledge-library'),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 18, inset, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KnowledgeGraph(
                        items: mapItems,
                        viewportHeight: mapHeight,
                        onOpen: _read,
                      ),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _search,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText: '搜索问题、操作或关键词',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空教材搜索',
                                  onPressed: () => setState(() {
                                    _query = '';
                                    _search.clear();
                                  }),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final category in categories)
                              Padding(
                                padding: const EdgeInsets.only(right: 7),
                                child: ChoiceChip(
                                  showCheckmark: false,
                                  label: Text(category),
                                  selected: _category == category,
                                  onSelected: (_) =>
                                      setState(() => _category = category),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        child: Text(
                          '${books.length} 份实操指南 · 步骤、图解与排错',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 0, inset, 25),
                sliver: books.isEmpty
                    ? const SliverToBoxAdapter(
                        child: AtlasEmptyState(
                          icon: Icons.menu_book_outlined,
                          title: '暂时没有找到相关教材',
                          description: '换一个关键词或分类试试。',
                        ),
                      )
                    : SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 17,
                          mainAxisSpacing: 18,
                          mainAxisExtent: 350.0 * scale,
                        ),
                        itemCount: books.length,
                        itemBuilder: (_, index) {
                          final item = books[index];
                          return _KnowledgeGuideCard(
                            item: item,
                            onOpen: () => _read(item),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      );
    },
  );
}

class _KnowledgeGuideCard extends StatelessWidget {
  const _KnowledgeGuideCard({required this.item, required this.onOpen});
  final Map<String, dynamic> item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final category = item['primary_category'].toString();
    final guide = jsonObject(item['knowhow']);
    final figure = knowhowFigureAsset(guide);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 118,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    figure ?? 'assets/images/${knowledgeCover(category)}',
                    fit: figure == null ? BoxFit.cover : BoxFit.contain,
                    cacheWidth: 650,
                    errorBuilder: (_, e, s) => const ColoredBox(
                      color: AtlasColors.accentSoft,
                      child: Center(
                        child: Icon(
                          Icons.auto_stories_outlined,
                          color: AtlasColors.accent,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    bottom: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AtlasColors.surface,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        category,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AtlasColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      item['title'].toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.6,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Expanded(
                      child: Text(
                        (guide['purpose'] ?? item['summary']).toString(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AtlasColors.muted,
                          height: 1.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        Expanded(
                          child: Text(
                            '打开阅读',
                            style: TextStyle(
                              fontSize: 11,
                              color: AtlasColors.accent,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: AtlasColors.accent,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _labels = <String, String>{
  'learningObjectives': '学习目标',
  'theorySections': '理论讲解',
  'equations': '关键公式',
  'derivationSteps': '推导步骤',
  'engineeringChecklist': '工程检查',
  'workedExample': '算例',
  'given': '已知条件',
  'steps': '步骤',
  'result': '结果',
  'name': '名称',
  'formula': '公式',
  'variables': '变量',
  'interpretation': '解释',
  'assumptions': '适用假设',
  'content': '内容',
  'title': '标题',
  'background': '背景',
  'keyPoints': '关键点',
  'verification': '验证方法',
  'boundaries': '适用边界',
  'application': '应用',
  'takeaway': '要点',
  'relatedTopics': '关联主题',
  'beginnerIntro': '入门导读',
  'principles': '基本原理',
  'explanation': '解释',
  'mainstreamMethods': '主流方法',
  'idea': '思路',
  'suitable': '适用场景',
  'tradeoff': '权衡',
  'applications': '工程应用',
  'frontier': '前沿方向',
  'readings': '参考阅读',
  'evidence': '证据说明',
  'sources': '来源',
  'principleVisual': '原理结构',
  'nodes': '节点',
  'edges': '连接',
  'label': '标签',
  'detail': '说明',
  'codeExample': '代码示例',
  'language': '语言',
  'code': '代码',
  'complete': '完整性',
  'url': '网址',
  'warning': '提示',
  'completeness': '完整度',
};
Widget richValue(BuildContext context, dynamic value, {int depth = 0}) {
  if (value == null) return const SizedBox.shrink();
  if (value is List) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in value)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: richValue(context, item, depth: depth + 1),
          ),
      ],
    );
  }
  if (value is Map) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in value.entries)
          if (entry.value != null && entry.value.toString().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _labels[entry.key] ?? entry.key.toString(),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: depth == 0
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                  richValue(context, entry.value, depth: depth + 1),
                ],
              ),
            ),
      ],
    );
  }
  return SelectableText(value.toString());
}

class KnowledgeReaderPage extends StatelessWidget {
  const KnowledgeReaderPage({
    super.key,
    required this.controller,
    required this.payload,
    this.entityId,
  });
  final WorkspaceController controller;
  final Map<String, dynamic> payload;
  final String? entityId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final own = entityId == null
          ? null
          : controller.all
                .where((e) => e.id == entityId && e.deletedAt == null)
                .firstOrNull;
      if (entityId != null && own == null) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(child: Text('此记录已移入回收站，或当前账号不可访问。')),
        );
      }
      final data = own?.payload ?? payload;
      return FutureBuilder<Map<String, dynamic>>(
        future: AssetCatalog.load(),
        initialData: AssetCatalog.cached,
        builder: (context, snapshot) {
          var guide = jsonObject(data['knowhow']);
          final articles = (snapshot.data?['knowledge'] as List? ?? const [])
              .whereType<Map<String, dynamic>>();
          final builtin = articles
              .where((item) => item['stable_key'] == data['stable_key'])
              .firstOrNull;
          final shippedGuide = jsonObject(builtin?['knowhow']);
          if (validKnowhowGuide(shippedGuide)) {
            guide = shippedGuide;
          }
          final relatedKeys = guide['related'];
          final related = [
            if (relatedKeys is List)
              for (final item in articles)
                if (relatedKeys.contains(item['stable_key'])) item,
          ];
          return _reader(context, data, own, guide, related);
        },
      );
    },
  );

  Widget _reader(
    BuildContext context,
    Map<String, dynamic> data,
    WorkspaceEntity? own,
    Map<String, dynamic> guide,
    List<Map<String, dynamic>> related,
  ) {
    final practical = validKnowhowGuide(guide);
    final enrichment = jsonObject(data['enrichment']);
    final category = data['primary_category']?.toString() ?? '通用';
    final title = own == null && practical
        ? guide['title'].toString()
        : data['title']?.toString() ?? '';
    final existing = controller
        .items('knowledge')
        .where(
          (e) =>
              data['stable_key'] != null &&
              e.text('stable_key') == data['stable_key'],
        )
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(practical ? '知识库' : '知识阅读'),
        actions: [
          if (own == null && existing != null)
            TextButton.icon(
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => KnowledgeReaderPage(
                    controller: controller,
                    payload: existing.payload,
                    entityId: existing.id,
                  ),
                ),
              ),
              icon: const Icon(Icons.bookmark_added_outlined, size: 18),
              label: const Text('我的收录'),
            ),
          TextButton.icon(
            key: const ValueKey('edit-knowledge'),
            onPressed: controller.saving
                ? null
                : () => editEntity(
                    context,
                    controller,
                    specFor('knowledge'),
                    entity:
                        own ??
                        existing ??
                        WorkspaceEntity(
                          id: controller.create('knowledge').id,
                          kind: 'knowledge',
                          payload: {
                            ...data,
                            'title': title,
                            if (practical) ...{
                              'knowhow': guide,
                              'summary': guide['purpose'],
                            },
                          },
                        ),
                  ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(own == null ? '编辑并收录' : '编辑'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, bounds) => ListView(
          padding: EdgeInsets.all(bounds.maxWidth < 600 ? 18 : 30),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (knowhowFigureAsset(guide) == null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.asset(
                          'assets/images/${knowledgeCover(category)}',
                          height: bounds.maxWidth < 600 ? 145 : 190,
                          fit: BoxFit.cover,
                          errorBuilder: (_, e, s) => const SizedBox.shrink(),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AtlasBadge(category, color: AtlasColors.teal),
                        if (practical)
                          const AtlasBadge(
                            '实操指南',
                            icon: Icons.handyman_outlined,
                          ),
                        if (own != null) const AtlasBadge('我的收录'),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SelectableText(
                      title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 12),
                    SelectableText(
                      practical && own == null
                          ? guide['purpose'].toString()
                          : data['summary']?.toString() ?? '',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        height: 1.8,
                        color: AtlasColors.muted,
                      ),
                    ),
                    if (own != null &&
                        data['content']?.toString().trim().isNotEmpty ==
                            true) ...[
                      const SizedBox(height: 18),
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                '我的正文',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AtlasColors.accent,
                                ),
                              ),
                              const SizedBox(height: 10),
                              SelectableText(
                                data['content'].toString(),
                                style: const TextStyle(height: 1.9),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (practical)
                      KnowhowView(key: ValueKey(guide['key']), guide: guide),
                    if (related.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text(
                        '关联指南',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      for (final item in related)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item['title'].toString()),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => KnowledgeReaderPage(
                                controller: controller,
                                payload: item,
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (!practical) ...[
                      SelectableText(
                        data['content']?.toString() ?? '',
                        style: const TextStyle(height: 1.9),
                      ),
                      const SizedBox(height: 24),
                      for (final entry in enrichment.entries)
                        if (!['autoFilled', 'completeness'].contains(entry.key))
                          _referenceCard(
                            context,
                            _labels[entry.key] ?? entry.key,
                            entry.value,
                          ),
                    ],
                    if (practical && enrichment.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Card(
                        margin: EdgeInsets.zero,
                        child: ExpansionTile(
                          title: const Text('原资料与进阶阅读'),
                          childrenPadding: const EdgeInsets.all(20),
                          children: [
                            SelectableText(
                              data['content']?.toString() ?? '',
                              style: const TextStyle(height: 1.8),
                            ),
                            const SizedBox(height: 18),
                            for (final entry in enrichment.entries)
                              if (![
                                'autoFilled',
                                'completeness',
                              ].contains(entry.key))
                                _referenceCard(
                                  context,
                                  _labels[entry.key] ?? entry.key,
                                  entry.value,
                                ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _referenceCard(BuildContext context, String title, dynamic value) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: AtlasColors.accent),
            ),
            const SizedBox(height: 12),
            richValue(context, value),
          ],
        ),
      );
}
