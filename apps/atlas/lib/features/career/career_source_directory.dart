import 'package:flutter/material.dart';

import 'career_sources.dart';
import 'live_jobs.dart';

class CareerSourceDirectory extends StatefulWidget {
  const CareerSourceDirectory({
    super.key,
    required this.schools,
    required this.sources,
    required this.snapshot,
    required this.openLink,
  });

  final List<CareerUniversity> schools;
  final List<CareerSource> sources;
  final LiveJobsSnapshot? snapshot;
  final Future<void> Function(String) openLink;

  @override
  State<CareerSourceDirectory> createState() => _CareerSourceDirectoryState();
}

class _CareerSourceDirectoryState extends State<CareerSourceDirectory> {
  String _schoolQuery = '';
  String _province = '';

  String _status(CareerSource source) {
    final snapshot = widget.snapshot;
    return snapshot?.failures[source.id] ??
        ((snapshot?.successfulSources.contains(source.id) ?? false)
            ? '本次已更新'
            : source.kind != null
            ? '等待采集'
            : source.status);
  }

  @override
  Widget build(BuildContext context) {
    final verified = widget.schools.where((school) => school.wechat.isNotEmpty);
    final configured = {
      for (final source in widget.sources)
        if (source.channel == CareerChannel.wechat) source.id: source,
    };
    final updated =
        widget.snapshot?.successfulSources
            .where(configured.containsKey)
            .length ??
        0;
    final sources = [
      for (final board in careerBoards)
        CareerSource(
          id: board.id,
          name: board.name,
          home: board.home,
          channel: CareerChannel.employer,
          status: '等待更新',
        ),
      ...widget.sources.where(
        (source) => source.channel != CareerChannel.wechat,
      ),
    ];
    final query = _schoolQuery.trim().toLowerCase();
    final schools = widget.schools
        .where(
          (school) =>
              (_province.isEmpty || school.province == _province) &&
              '${school.name} ${school.wechat} ${school.id}'
                  .toLowerCase()
                  .contains(query),
        )
        .toList();
    return DefaultTabController(
      length: 2,
      child: AlertDialog(
        title: const Text('招聘来源与覆盖'),
        content: SizedBox(
          width: 600,
          height: (MediaQuery.sizeOf(context).height * .62)
              .clamp(220, 500)
              .toDouble(),
          child: Column(
            children: [
              const TabBar(
                tabs: [
                  Tab(text: '采集渠道'),
                  Tab(text: '高校公众号'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    ListView.builder(
                      itemCount: sources.length,
                      itemBuilder: (_, index) {
                        final source = sources[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(source.name),
                          subtitle: Text(
                            '${source.channel.label} · ${_status(source)}',
                          ),
                          trailing: const Icon(Icons.open_in_new, size: 18),
                          onTap: () => widget.openLink(source.home),
                        );
                      },
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            '${widget.schools.length} 所学校 · ${verified.length} 个账号已核验'
                            ' · ${configured.length} 个已接入 · $updated 个本次更新',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        TextField(
                          decoration: const InputDecoration(
                            labelText: '学校名称、公众号或学校代码',
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (value) =>
                              setState(() => _schoolQuery = value),
                        ),
                        DropdownButton<String>(
                          value: _province,
                          items: [
                            for (final region in ['', '江苏省', '浙江省', '上海市'])
                              DropdownMenuItem(
                                value: region,
                                child: Text(
                                  region.isEmpty ? '江浙沪全部高校' : region,
                                ),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _province = value ?? ''),
                        ),
                        Expanded(
                          child: ListView.builder(
                            itemCount: schools.length,
                            itemBuilder: (_, index) {
                              final school = schools[index];
                              final source = configured[school.wechatId];
                              final status = source != null
                                  ? _status(source)
                                  : school.wechat.isEmpty
                                  ? '公众号名称待核验'
                                  : '等待授权订阅';
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(school.name),
                                subtitle: Text(
                                  [
                                    '${school.province} · ${school.level}',
                                    if (school.wechat.isNotEmpty) school.wechat,
                                    status,
                                  ].join(' · '),
                                ),
                                trailing: school.evidence.isEmpty
                                    ? null
                                    : const Icon(Icons.open_in_new, size: 18),
                                onTap: school.evidence.isEmpty
                                    ? null
                                    : () => widget.openLink(school.evidence),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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
  }
}
