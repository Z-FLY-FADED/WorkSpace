import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/runtime_policy.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../../shared/widgets/collection_page.dart';
import '../../shared/widgets/entity_editor.dart';
import '../workspace/catalog.dart';
import '../workspace/workspace_controller.dart';
import 'engineering_digest.dart';
import 'industry_sources.dart';

class EngineeringDigestPage extends StatefulWidget {
  const EngineeringDigestPage({super.key, required this.controller});
  final WorkspaceController controller;

  @override
  State<EngineeringDigestPage> createState() => _EngineeringDigestPageState();
}

class _EngineeringDigestPageState extends State<EngineeringDigestPage>
    with WidgetsBindingObserver {
  static const _pageSize = 16;
  static const _types = {'release': '开源发布', 'engineering': '工程实践'};
  var _sources = <EngineeringRow>[];
  EngineeringDigest? _digest;
  EngineeringDigest? _bundled;
  File? _file;
  Timer? _timer;
  bool _loading = false;
  bool _refreshing = false;
  String _error = '', _topic = '', _type = '', _query = '';
  int _limit = _pageSize;

  bool get _allowsPublic =>
      RuntimePolicy.read(widget.controller.all).allowsPublic;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load({bool manual = false}) async {
    if (_loading || !mounted) return;
    _loading = true;
    try {
      if (_bundled == null) {
        final assets = await Future.wait([
          rootBundle.loadString('assets/engineering_sources.json'),
          rootBundle.loadString('assets/engineering_snapshot.json'),
        ]);
        if (!mounted) return;
        setState(() {
          _sources = engineeringRows(jsonDecode(assets[0]));
          _digest = _bundled = EngineeringDigest.parse(assets[1]);
        });
      }
      if (_file == null) {
        try {
          final support = await getApplicationSupportDirectory();
          _file = File(
            windowsEngineeringDigestPath() ??
                '${support.path}/engineering/engineering.json',
          );
        } on MissingPluginException {
          // The bundled snapshot is still available without writable storage.
        }
      }
      if (!mounted) return;
      final file = _file;
      final bundled = _bundled!;
      final previous =
          (file == null ? null : await readEngineeringDigest(file)) ?? bundled;
      if (!mounted) return;
      setState(() {
        _digest = previous;
        if (manual) _error = '';
      });
      if (!_allowsPublic ||
          file == null ||
          (!manual && !previous.due(DateTime.now()))) {
        return;
      }
      setState(() => _refreshing = true);
      final next = await refreshEngineeringDigest(
        file: file,
        sources: _sources,
        fallback: bundled,
        manual: manual,
      );
      if (mounted) {
        setState(() {
          _digest = next;
          _error = '';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '暂时无法更新工程速览，可稍后重试。');
    } finally {
      _loading = false;
      if (mounted && _refreshing) setState(() => _refreshing = false);
    }
  }

  Future<void> _open(String url) => runAction(context, () async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('原文链接不可用。');
    }
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('无法打开系统浏览器。');
    }
  });

  void _showSources() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('开源项目与工程来源'),
      content: SizedBox(
        width: 610,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final source in _sources)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${source['name']} · ${source['topic']}'),
                subtitle: Text(source['description'].toString()),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => _open(engineeringText(source, 'home')),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );

  String _stamp(DateTime? value) => value == null
      ? '暂无'
      : EngineeringDigest.beijingTime(
          value,
        ).toIso8601String().replaceFirst('T', ' ').substring(0, 16);

  void _filter(VoidCallback change) => setState(() {
    change();
    _limit = _pageSize;
  });

  @override
  Widget build(BuildContext context) {
    final digest = _digest;
    final words = _query.toLowerCase().trim().split(RegExp(r'\s+'));
    final results = (digest?.entries ?? const <EngineeringRow>[]).where((row) {
      if (_topic.isNotEmpty && row['industry'] != _topic) return false;
      if (_type.isNotEmpty && row['type'] != _type) return false;
      final input = [
        row['title'],
        row['summary'],
        row['source_name'],
        row['industry'],
      ].join(' ').toLowerCase();
      return words.every(input.contains);
    }).toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        AtlasPanel(
          title: '工程晨报',
          icon: Icons.newspaper_outlined,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '北京时间 08:00 起更新 · 最近成功 ${_stamp(digest?.updatedAt)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!_allowsPublic) const Text('公开来源已关闭，当前显示已有快照。'),
              if (_error.isNotEmpty) Text(_error),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _file == null || _refreshing || !_allowsPublic
                        ? null
                        : () => _load(manual: true),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(_refreshing ? '正在更新' : '立即更新'),
                  ),
                  TextButton.icon(
                    onPressed: _sources.isEmpty ? null : _showSources,
                    icon: const Icon(Icons.source_outlined, size: 18),
                    label: Text('查看 ${_sources.length} 个来源'),
                  ),
                ],
              ),
              if (_refreshing) const LinearProgressIndicator(minHeight: 2),
              if (digest != null && digest.errors.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('${digest.errors.length} 个来源更新失败'),
                  subtitle: Text('最近检查 ${_stamp(digest.checkedAt)}，保留已有条目'),
                  children: [
                    for (final error in digest.errors.entries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(error.key),
                        subtitle: Text(error.value),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          onChanged: (value) => _filter(() => _query = value),
          decoration: const InputDecoration(
            labelText: '搜索项目、工程内容或发布机构',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          children: [
            for (final (type, label) in [
              ('', '全部类型'),
              for (final entry in _types.entries) (entry.key, entry.value),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _type == type,
                onSelected: (_) => _filter(() => _type = type),
              ),
          ],
        ),
        Wrap(
          spacing: 7,
          children: [
            for (final topic in ['', ...industryTopics])
              ChoiceChip(
                label: Text(topic.isEmpty ? '全部方向' : topic),
                selected: _topic == topic,
                onSelected: (_) => _filter(() => _topic = topic),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Text(
            '显示 ${results.length} 条 · 按来源时间排序',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        if (results.isEmpty)
          AtlasEmptyState(
            icon: Icons.travel_explore_rounded,
            title: digest == null ? '正在读取工程速览' : '没有匹配的工程动态',
          ),
        for (final row in results.take(_limit)) _article(row),
        if (results.length > _limit)
          TextButton(
            onPressed: () => setState(() => _limit += _pageSize),
            child: const Text('显示更多动态'),
          ),
      ],
    );
  }

  Widget _article(EngineeringRow row) {
    final title = engineeringText(row, 'title');
    final summary = engineeringText(row, 'summary');
    final url = engineeringText(row, 'canonical_url');
    final uri = Uri.tryParse(url);
    final segments = uri?.pathSegments ?? const <String>[];
    final releaseTag =
        uri?.host == 'github.com' &&
            segments.length > 4 &&
            segments[2] == 'releases' &&
            segments[3] == 'tag'
        ? segments.skip(4).join('/')
        : '';
    final date = industryPublishedAt(engineeringText(row, 'published_at'));
    final type = _types[row['type']] ?? '工程动态';
    final timestamp = row['date_type'] == 'updated' ? '来源更新时间' : '发布时间';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                AtlasBadge(type),
                AtlasBadge(engineeringText(row, 'industry')),
                AtlasBadge(engineeringText(row, 'source_name')),
                if (releaseTag.isNotEmpty &&
                    !title.toLowerCase().contains(releaseTag.toLowerCase()))
                  AtlasBadge(releaseTag),
              ],
            ),
            const SizedBox(height: 8),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            Text(
              date == null ? '来源时间未知' : '$timestamp ${_stamp(date)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (summary.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(summary, maxLines: 4, overflow: TextOverflow.ellipsis),
            ],
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _open(url),
                  child: const Text('查看原文'),
                ),
                TextButton(
                  onPressed: widget.controller.saving
                      ? null
                      : () => editEntity(
                          context,
                          widget.controller,
                          specFor('knowledge'),
                          initial: {
                            'title': title,
                            'content': summary,
                            'primary_category': engineeringText(
                              row,
                              'industry',
                            ),
                            'source': url,
                            'source_type': '行业资讯',
                          },
                        ),
                  child: const Text('收录知识库'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
