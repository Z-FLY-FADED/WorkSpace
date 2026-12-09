import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/runtime_policy.dart';
import '../../core/theme/atlas_theme.dart';
import '../../shared/widgets/atlas_widgets.dart';
import '../../shared/widgets/collection_page.dart';
import '../explore/source_inbox.dart';
import '../planning/planning.dart';
import '../workspace/entity.dart';
import '../workspace/workspace_controller.dart';
import 'career_link.dart';
import 'career_snapshot_controller.dart';
import 'career_source_directory.dart';
import 'career_sources.dart';
import 'career_tracking.dart';
import 'live_jobs.dart';

class LiveJobsPage extends StatefulWidget {
  const LiveJobsPage({super.key, required this.controller, this.snapshots});
  final WorkspaceController controller;
  final CareerSnapshotController? snapshots;

  @override
  State<LiveJobsPage> createState() => _LiveJobsPageState();
}

class _LiveJobsPageState extends State<LiveJobsPage>
    with AutomaticKeepAliveClientMixin<LiveJobsPage> {
  static const _pageSize = 18;
  final _search = TextEditingController();
  String _region = '中国大陆', _direction = '', _city = '';
  CareerChannel? _channel;
  int _limit = _pageSize;
  CareerSnapshotController? _ownedSnapshots;
  CareerSnapshotController get _snapshots =>
      widget.snapshots ?? (_ownedSnapshots ??= CareerSnapshotController());

  @override
  bool get wantKeepAlive => true;

  bool get _allowsPublic =>
      RuntimePolicy.read(widget.controller.all).allowsPublic;

  @override
  void initState() {
    super.initState();
    unawaited(_snapshots.load());
  }

  @override
  void didUpdateWidget(covariant LiveJobsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshots != widget.snapshots) unawaited(_snapshots.load());
  }

  @override
  void dispose() {
    _ownedSnapshots?.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!widget.controller.loading && _allowsPublic) await _snapshots.refresh();
  }

  WorkspaceEntity? _tracked(LivePosting job, {bool includeDeleted = false}) {
    final entries = widget.controller.all.where(
      (row) =>
          row.kind == 'applications' &&
          (includeDeleted || row.deletedAt == null),
    );
    final explicit = entries.where(
      (row) =>
          row.text('posting_key') == job.key ||
          row.legacyKey == 'career-job:${job.key}',
    );
    return explicit.firstOrNull ??
        entries
            .where(
              (row) => _samePosting(applicationLink(row), careerLink(job.url)),
            )
            .firstOrNull;
  }

  bool _samePosting(Uri? first, Uri? second) {
    if (first == null || second == null || first.host != second.host) {
      return false;
    }
    if (first.host == 'jobs.smartrecruiters.com' &&
        first.pathSegments.length >= 2 &&
        second.pathSegments.length >= 2) {
      final id = RegExp(r'^\d+');
      final left = id.stringMatch(first.pathSegments[1]);
      final right = id.stringMatch(second.pathSegments[1]);
      return left != null &&
          left == right &&
          first.pathSegments.first.toLowerCase() ==
              second.pathSegments.first.toLowerCase();
    }
    return first.removeFragment() == second.removeFragment();
  }

  void _openRecord(WorkspaceEntity record) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EntityDetailPage(
          controller: widget.controller,
          entityId: record.id,
        ),
      ),
    );
  }

  Future<void> _saveJob(LivePosting job) => runAction(context, () async {
    final controller = widget.controller;
    final known = _tracked(job, includeDeleted: true);
    if (known != null) {
      if (known.deletedAt != null) await controller.restore(known);
    } else {
      final now = DateTime.now();
      final payload = {
        'company': job.company,
        'role': job.title,
        'channel': _sourceChannel(job).label,
        'status': '待投递',
        'posting_key': job.key,
        'posting_url': job.url,
        'next_action': '准备投递',
        'created_at': now.toUtc().toIso8601String(),
        'updated_at': now.toUtc().toIso8601String(),
      };
      await controller.importRows([
        {
          'kind': 'applications',
          'legacy_key': 'career-job:${job.key}',
          'payload': applicationProgress(null, payload, now),
        },
      ]);
    }
    if (!mounted) return;
    final record = _tracked(job);
    if (record == null) throw StateError('已提交保存，请刷新投递记录核对结果。');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('已收藏到投递记录'),
        action: SnackBarAction(
          label: '查看',
          onPressed: () => _openRecord(record),
        ),
      ),
    );
  });

  Future<void> _openLink(String url) => runAction(context, () async {
    final uri = careerLink(url);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw StateError('无法打开岗位原文。');
    }
  });

  CareerChannel _sourceChannel(LivePosting job) =>
      _snapshots.sources
          .where((source) => source.id == job.board)
          .firstOrNull
          ?.channel ??
      CareerChannel.employer;

  void _openSources() => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: _snapshots,
      builder: (context, _) => CareerSourceDirectory(
        schools: _snapshots.schools,
        sources: _snapshots.sources,
        snapshot: _snapshots.snapshot,
        openLink: _openLink,
      ),
    ),
  );

  void _openInbox() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ListenableBuilder(
        listenable: widget.controller,
        builder: (_, _) => Scaffold(
          appBar: AppBar(title: const Text('招聘来源与公告')),
          body: SourceInbox(controller: widget.controller, purpose: 'career'),
        ),
      ),
    ),
  );

  void _change(VoidCallback update) => setState(() {
    update();
    _limit = _pageSize;
  });

  String _checkedAt(DateTime? value) => value == null
      ? '尚未检查'
      : '最近检查 ${displayTimestamp(value.toIso8601String())}';

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, _snapshots]),
      builder: (context, _) {
        final snapshot = _snapshots.snapshot;
        final refreshing = _snapshots.refreshing;
        final postings = snapshot?.postings ?? const <LivePosting>[];
        final cities = {
          for (final posting in postings)
            if ((_region.isEmpty || posting.region == _region) &&
                posting.city.isNotEmpty)
              careerCity(posting.city, posting.region),
        }.toList()..sort();
        final chosen = cities.contains(_city) ? _city : '';
        final visible = postings
            .where(
              (job) =>
                  (_channel == null || _sourceChannel(job) == _channel) &&
                  job.matches(
                    _search.text,
                    region: _region,
                    direction: _direction,
                    city: chosen,
                  ),
            )
            .toList();
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed:
                        refreshing ||
                            widget.controller.loading ||
                            !_allowsPublic ||
                            !_snapshots.canRefresh
                        ? null
                        : _refresh,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(refreshing ? '后台采集中' : '刷新岗位'),
                  ),
                  TextButton(
                    onPressed: _openSources,
                    child: const Text('招聘来源与覆盖'),
                  ),
                  TextButton(
                    onPressed: _openInbox,
                    child: const Text('自定义来源与公告'),
                  ),
                ],
              ),
              if (refreshing) const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 6),
              Text(
                '${_checkedAt(snapshot?.checkedAt)}'
                '${(snapshot?.successfulSources.isNotEmpty ?? false) ? ' · ${snapshot!.successfulSources.length} 个来源已更新' : ''}'
                '${(snapshot?.failures.isNotEmpty ?? false) ? ' · ${snapshot!.failures.length} 个来源暂不可用' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!_allowsPublic) const Text('公开来源已关闭，当前显示已有快照。'),
              if (_snapshots.error.isNotEmpty) Text(_snapshots.error),
              const SizedBox(height: 9),
              TextField(
                key: const ValueKey('live-job-search'),
                controller: _search,
                onChanged: (_) => _change(() {}),
                decoration: InputDecoration(
                  labelText: '搜索岗位、公司或城市',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空岗位搜索',
                          onPressed: () => _change(_search.clear),
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              Wrap(
                spacing: 7,
                children: [
                  for (final region in ['中国大陆', '海外', ''])
                    ChoiceChip(
                      label: Text(region.isEmpty ? '全部地区' : region),
                      selected: _region == region,
                      onSelected: (_) => _change(() {
                        _region = region;
                        _city = '';
                      }),
                    ),
                ],
              ),
              Wrap(
                spacing: 7,
                children: [
                  for (final direction in ['', ...careerDirections.keys])
                    ChoiceChip(
                      label: Text(direction.isEmpty ? '全部方向' : direction),
                      selected: _direction == direction,
                      onSelected: (_) => _change(() => _direction = direction),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('job-city-$chosen'),
                      initialValue: chosen,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '工作城市'),
                      items: [
                        const DropdownMenuItem(value: '', child: Text('全部城市')),
                        for (final city in cities)
                          DropdownMenuItem(
                            value: city,
                            child: Text(
                              city,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => _change(() => _city = value ?? ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<CareerChannel>(
                      initialValue: _channel,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: '来源'),
                      hint: const Text('全部来源'),
                      items: [
                        const DropdownMenuItem(child: Text('全部来源')),
                        for (final channel in CareerChannel.values)
                          DropdownMenuItem(
                            value: channel,
                            child: Text(
                              channel.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (channel) => _change(() => _channel = channel),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '显示 ${visible.length} 条招聘信息 · 按来源时间排序',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              if (visible.isEmpty)
                AtlasEmptyState(
                  icon: Icons.work_outline_rounded,
                  title: snapshot == null ? '正在读取招聘信息' : '没有匹配的招聘信息',
                  description: '试试其他地区、来源、方向或关键词。',
                ),
              for (final job in visible.take(_limit))
                _postingCard(job, snapshot!.isCached(job, DateTime.now())),
              if (visible.length > _limit)
                TextButton(
                  onPressed: () => setState(() => _limit += _pageSize),
                  child: const Text('显示更多招聘信息'),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _postingCard(LivePosting job, bool cached) {
    final tracked = _tracked(job);
    final time = job.publishedAt ?? job.updatedAt;
    final dateLabel = job.publishedAt != null ? '发布' : '来源更新';
    final city = careerCity(job.city, job.region);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 7,
              runSpacing: 4,
              children: [
                AtlasBadge(job.company, color: AtlasColors.teal),
                if (city.isNotEmpty)
                  AtlasBadge(city, icon: Icons.place_outlined),
                AtlasBadge(job.kind.isEmpty ? '岗位' : job.kind),
                if (cached) const AtlasBadge('历史快照'),
              ],
            ),
            const SizedBox(height: 7),
            Text(job.title, style: Theme.of(context).textTheme.titleMedium),
            if (time != null || job.employment.isNotEmpty)
              Text(
                [
                  if (time != null) '$dateLabel ${dayKey(time.toLocal())}',
                  if (job.employment.isNotEmpty) job.employment,
                ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            Wrap(
              spacing: 6,
              children: [
                TextButton.icon(
                  onPressed: () => _openLink(job.url),
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: Text(
                    job.kind.isEmpty || job.kind == '平台岗位' ? '岗位原文' : '查看原文',
                  ),
                ),
                TextButton.icon(
                  onPressed: tracked != null
                      ? () => _openRecord(tracked)
                      : widget.controller.saving
                      ? null
                      : () => _saveJob(job),
                  icon: Icon(
                    tracked == null
                        ? Icons.bookmark_border
                        : Icons.bookmark_added_outlined,
                    size: 17,
                  ),
                  label: Text(
                    tracked != null
                        ? '查看投递记录'
                        : job.kind.isEmpty || job.kind == '平台岗位'
                        ? '收藏岗位'
                        : '收藏招聘信息',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
