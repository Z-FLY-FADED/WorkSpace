import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atlas_workspace/features/career/career_pages.dart';
import 'package:atlas_workspace/features/career/career_snapshot_controller.dart';
import 'package:atlas_workspace/features/career/career_snapshot_worker.dart';
import 'package:atlas_workspace/features/career/career_source_directory.dart';
import 'package:atlas_workspace/features/career/career_sources.dart';
import 'package:atlas_workspace/features/career/live_jobs.dart';
import 'package:atlas_workspace/features/workspace/entity.dart';
import 'package:atlas_workspace/features/workspace/workspace_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'controller_test.dart' show FakeRepository;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'workspace startup starts one background refresh without a jobs page',
    () async {
      final folder = await Directory.systemTemp.createTemp('career-startup-');
      final file = File('${folder.path}/live-postings.json');
      await writeJobsCache(
        file,
        LiveJobsSnapshot(checkedAt: DateTime.now().toUtc()),
      );
      addTearDown(() async {
        await file.delete();
        await folder.delete();
      });
      final ready = Completer<List<WorkspaceEntity>>();
      final workspace = WorkspaceController(FakeRepository()..pending = ready);
      addTearDown(workspace.dispose);
      final began = Completer<CareerSnapshotRequest>();
      final finished = Completer<CareerSnapshotRun>();
      var calls = 0;
      final careers = CareerSnapshotController(
        workspace: workspace,
        cacheFile: file,
        run: (request) {
          calls++;
          began.complete(request);
          return finished.future;
        },
      );
      addTearDown(careers.dispose);

      final opening = workspace.start();
      expect(careers.refreshing, isFalse);
      ready.complete(const []);
      await opening;
      final request = await began.future.timeout(const Duration(seconds: 5));
      expect(request.forceRefresh, isTrue);
      expect(request.outputPath, file.path);
      expect(request.schools.length, 355);
      expect(careers.refreshing, isTrue);
      final sharedRefresh = careers.refresh();
      final updated = LiveJobsSnapshot(
        checkedAt: DateTime.now().toUtc(),
        successfulSources: const {'siemens-cn'},
      );
      finished.complete((snapshot: updated, sources: const <CareerSource>[]));
      await sharedRefresh;
      expect(careers.snapshot, same(updated));
      expect(careers.refreshing, isFalse);

      await workspace.refresh();
      expect(calls, 1);
    },
  );

  test('startup respects the workspace offline setting', () async {
    final folder = await Directory.systemTemp.createTemp('career-offline-');
    addTearDown(folder.delete);
    final repository = FakeRepository()
      ..rows.add(
        WorkspaceEntity(
          id: 'offline',
          kind: 'workspace_settings',
          payload: const {
            'key': 'runtime-policy',
            'value': {'mode': 'offline'},
          },
        ),
      );
    final workspace = WorkspaceController(repository);
    addTearDown(workspace.dispose);
    var calls = 0;
    final careers = CareerSnapshotController(
      workspace: workspace,
      cacheFile: File('${folder.path}/live-postings.json'),
      run: (request) async {
        calls++;
        return (snapshot: request.fallback, sources: const <CareerSource>[]);
      },
    );
    addTearDown(careers.dispose);
    await workspace.start();
    await careers.load();
    await careers.refresh();
    expect(careers.snapshot, isNotNull);
    expect(calls, 0);
  });

  test('earlier recruiting channels join the daily source directory once', () {
    final sources = careerSources(const [], const {});
    final byId = {for (final source in sources) source.id: source};
    expect(byId.length, sources.length);
    expect(
      byId.keys,
      containsAll([
        'huawei',
        'siemens-cn',
        'catl',
        'byd',
        'dji',
        'geely',
        'xpeng',
        'wuling',
        'capg',
        'gac',
        'iguopin',
        'guopin',
        'dongfang',
        'faw',
        'dfmc',
        'crrc',
        'cnis',
        'nim',
        'scs',
        'mohrss-jobs',
        'zhaopin',
        'boss',
      ]),
    );
    expect(byId['zhaopin']?.kind, isNull);
    expect(byId['scs']?.channel, CareerChannel.civilService);
    expect(byId['cnis']?.channel, CareerChannel.publicInstitution);
  });

  test(
    'official job lists read individual titles and their displayed city',
    () {
      final source = careerSources(
        const [],
        const {},
      ).firstWhere((source) => source.id == 'siemens-cn');
      final rows = parseCareerPage(source, '''
<div class="article__header__text">
  <h3 class="article__header__text__title">
    <a href="/en_US/externaljobs/JobDetail/12345">高级硬件工程师</a>
  </h3>
  <span class="list-item-jobCity">Shanghai</span>
</div>
<a href="/en_US/externaljobs/JobDetail/12345">Learn more</a>
''');
      expect(rows.single.title, '高级硬件工程师');
      expect(rows.single.city, 'Shanghai');
      expect(rows.single.kind, isEmpty);
      expect(rows.single.url.host, 'jobs.siemens.com');
    },
  );

  testWidgets(
    'a phone can look up a school and verify its WeChat source status',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final schools = parseCareerUniversities(
        File('assets/career_universities.json').readAsStringSync(),
      );
      String? openedUrl;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => CareerSourceDirectory(
                    schools: schools,
                    sources: careerSources(schools, const {}),
                    snapshot: const LiveJobsSnapshot(),
                    openLink: (url) async {
                      openedUrl = url;
                    },
                  ),
                ),
                child: const Text('打开目录'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('打开目录'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('高校公众号'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '上海交通大学');
      await tester.pumpAndSettle();
      expect(find.textContaining('交大就业 · 等待授权订阅'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, '上海交通大学'));
      expect(openedUrl, contains('.sjtu.edu.cn/'));
      expect(tester.takeException(), isNull);
    },
  );

  test('daily slot starts at 08:00 Beijing time', () {
    final snapshot = LiveJobsSnapshot(
      checkedAt: DateTime.parse('2026-11-29T09:05:00+08:00'),
    );
    expect(
      snapshot.needsRefresh(DateTime.parse('2026-11-30T07:59:59+08:00')),
      isFalse,
    );
    expect(
      snapshot.needsRefresh(DateTime.parse('2026-11-30T08:00:00+08:00')),
      isTrue,
    );
  });

  test(
    'older cached notices are removed when the source provides their dates',
    () async {
      final source = careerSources(
        const [],
        const {},
      ).firstWhere((source) => source.id == 'dongfang-motor');
      final now = DateTime.utc(2026, 11, 30);
      Future<LiveJobsSnapshot> collect(LiveJobsSnapshot prior, String page) =>
          collectLiveJobs(
            previous: prior,
            boards: const [],
            sources: [source],
            clock: () => now,
            webFetch: (url) async => url.endsWith('/robots.txt') ? '' : page,
          );
      final cached = await collect(
        const LiveJobsSnapshot(),
        '<a href="/info/1420/1.htm">校园招聘公告（旧）</a>',
      );
      expect(cached.postings, hasLength(1));
      final fresh = await collect(cached, '''
<dl><dt><span>09-16</span><i>2025</i></dt>
<dd><a href="/info/1420/1.htm">校园招聘公告（旧）</a></dd></dl>
<dl><dt><span>11-17</span><i>2026</i></dt>
<dd><a href="/info/1420/2.htm">校园招聘公告（新）</a></dd></dl>
''');
      expect(fresh.postings.single.url, endsWith('/2.htm'));
      expect(fresh.postings.single.publishedAt, DateTime.utc(2026, 11, 16, 16));
    },
  );

  test(
    'school roster separates account verification and feed availability',
    () {
      final schools = parseCareerUniversities(
        File('assets/career_universities.json').readAsStringSync(),
      );
      final totals = <String, int>{};
      for (final school in schools) {
        totals.update(school.province, (count) => count + 1, ifAbsent: () => 1);
        if (school.wechat.isNotEmpty) {
          expect(school.evidence, startsWith('https://'));
        }
      }
      expect(totals, {'上海市': 69, '江苏省': 175, '浙江省': 111});
      expect(schools.map((school) => school.id).toSet().length, 355);
      final school = schools.firstWhere((school) => school.name == '浙江大学');
      expect(school.wechat, '浙大就业');
      expect(school.wechatSource(const {}), isNull);
      final source = school.wechatSource({
        school.wechatId: 'https://feeds.example/zju',
      });
      expect(source?.kind, CareerPageKind.wechatFeed);
      expect(source?.home, school.evidence);
      expect(
        careerSources(
          schools,
          const {},
        ).firstWhere((source) => source.id == 'boss').kind,
        isNull,
      );
    },
  );

  test('source failures keep prior results and robots block access', () async {
    const allowed = CareerSource(
      id: 'allowed',
      name: '江苏大学就业网',
      home: 'https://career.example/recruit',
      channel: CareerChannel.university,
      kind: CareerPageKind.notice,
      pathPattern: r'^/job/\d+$',
    );
    const blocked = CareerSource(
      id: 'blocked',
      name: '受限招聘源',
      home: 'https://career.example/blocked',
      channel: CareerChannel.stateOwned,
      kind: CareerPageKind.notice,
      pathPattern: r'^/job/\d+$',
    );
    final storedTime = DateTime.utc(2026, 11, 29);
    final old = LivePosting(
      key: 'blocked:one',
      board: blocked.id,
      company: blocked.name,
      title: '机械工程校招',
      city: '',
      region: '中国大陆',
      url: 'https://career.example/job/1',
      fetchedAt: storedTime,
    );
    final visited = <String>[];
    final now = DateTime.utc(2026, 11, 30);
    final result = await collectLiveJobs(
      previous: LiveJobsSnapshot(postings: [old], checkedAt: storedTime),
      boards: const [],
      sources: const [allowed, blocked],
      clock: () => now,
      webFetch: (url) async {
        visited.add(url);
        if (url.endsWith('/robots.txt')) {
          return 'User-agent: *\nDisallow: /blocked\nAllow: /blocked/help\$';
        }
        expect(url, allowed.home);
        return '''
<ul><li><a href="/job/2" title="2027 校园招聘公告">标题</a>
<time>2026-11-30</time></li></ul>
<a href="https://unverified.example/job/3">2027 社会招聘</a>
<a href="/job/2">重复招聘条目</a>
<a href="/job/4">2027 拟录用名单</a>
''';
      },
    );
    expect(visited, ['https://career.example/robots.txt', allowed.home]);
    expect(result.successfulSources, {allowed.id});
    expect(result.failures[blocked.id], contains('robots.txt'));
    expect(result.postings.length, 2);
    expect(result.postings.first.title, '2027 校园招聘公告');
    expect(result.postings.first.publishedAt, DateTime.utc(2026, 11, 29, 16));
    expect(result.isCached(old, now), isTrue);
    expect(
      LiveJobsSnapshot.parse(jsonEncode(result.toJson())).failures,
      result.failures,
    );
  });

  test(
    'an authorized campus feed only yields public WeChat recruiting links',
    () {
      const source = CareerSource(
        id: 'wechat:example',
        name: '示例大学就业',
        home: 'https://example.edu/',
        channel: CareerChannel.wechat,
        kind: CareerPageKind.wechatFeed,
        endpoint: 'https://feeds.example/school',
      );
      final items = parseCareerPage(source, '''
<rss version="2.0"><channel><title>示例大学就业</title>
<item><title>2027届校园招聘</title><link>https://mp.weixin.qq.com/s/abc</link>
<pubDate>Mon, 30 Nov 2026 02:00:00 GMT</pubDate></item>
<item><title>招聘通知</title><link>https://unverified.example/s/abc</link></item>
<item><title>招生活动</title><link>https://mp.weixin.qq.com/s/other</link></item>
</channel></rss>
''');
      expect(items.single.kind, '公众号推文');
      expect(items.single.company, source.name);
      expect(items.single.published, DateTime.utc(2026, 11, 30, 2));
    },
  );
}
