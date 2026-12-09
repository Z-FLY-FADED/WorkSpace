import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../research/public_source_service.dart';
import 'career_link.dart';
import 'career_pages.dart';
import 'career_sources.dart';

typedef CareerBoard = ({
  String id,
  String name,
  String region,
  String provider,
  String home,
});

const careerBoards = <CareerBoard>[
  (
    id: 'BoschGroup',
    name: '博世',
    region: '中国大陆',
    provider: 'smart',
    home: 'https://careers.smartrecruiters.com/BoschGroup/china',
  ),
  (
    id: 'AUMOVIO',
    name: 'AUMOVIO',
    region: '中国大陆',
    provider: 'smart',
    home: 'https://careers.smartrecruiters.com/Aumovio',
  ),
  (
    id: 'Continental',
    name: '大陆集团',
    region: '中国大陆',
    provider: 'smart',
    home: 'https://careers.smartrecruiters.com/Continental',
  ),
  (
    id: 'figureai',
    name: 'Figure',
    region: '海外',
    provider: 'greenhouse',
    home: 'https://www.figure.ai/careers',
  ),
  (
    id: 'apptronik',
    name: 'Apptronik',
    region: '海外',
    provider: 'greenhouse',
    home: 'https://job-boards.greenhouse.io/apptronik',
  ),
  (
    id: 'agilityrobotics',
    name: 'Agility Robotics',
    region: '海外',
    provider: 'greenhouse',
    home: 'https://www.agilityrobotics.com/careers',
  ),
];

const _cityNames = {
  'shanghai': '上海',
  'shenzhen': '深圳',
  'beijing': '北京',
  'hangzhou': '杭州',
  'suzhou': '苏州',
  'wuxi': '无锡',
  'wuhu': '芜湖',
  'changsha': '长沙',
  'chongqing': '重庆',
  'chengdu': '成都',
  'nanjing': '南京',
  'tianjin': '天津',
  'changchun': '长春',
  'guangzhou': '广州',
  'ningbo': '宁波',
  'wuhan': '武汉',
  'hefei': '合肥',
  'yancheng': '盐城',
  'jinan': '济南',
};

String careerCity(String city, String region) =>
    region == '中国大陆' ? (_cityNames[city.toLowerCase().trim()] ?? city) : city;

final careerDirections = <String, RegExp>{
  '机器人与控制': RegExp(
    r'机器人|控制|运动规划|伺服|导航|感知|自动驾驶|robot|humanoid|control|autonomy|locomotion|perception|servo|motion planning|slam',
    caseSensitive: false,
  ),
  '机械与仿真': RegExp(
    r'机械|结构|仿真|有限元|热管理|热仿真|传动|力学|流体|mechanical|mechatron|simulation|thermal|structural|\bcae\b|\bfea\b|\bcfd\b|actuator|drivetrain',
    caseSensitive: false,
  ),
  '嵌入式与电气': RegExp(
    r'嵌入式|硬件|电气|电控|电驱|电子|底层软件|固件|功率|embedded|hardware|firmware|electrical|electronic|motor|powertrain|\bpcb\b|\becu\b',
    caseSensitive: false,
  ),
  '测试与制造': RegExp(
    r'测试|验证|试验|制造|工艺|设备|自动化|质量|manufactur|automation|test|validation|industrializ|process engineer|production engineer|quality engineer',
    caseSensitive: false,
  ),
};

String _value(Object? value) => value?.toString().trim() ?? '';
Map _map(Object? value) => value is Map ? value : const {};
DateTime? _stamp(Object? value) => DateTime.tryParse(_value(value));

class LivePosting {
  const LivePosting({
    required this.key,
    required this.board,
    required this.company,
    required this.title,
    required this.city,
    required this.region,
    required this.url,
    required this.fetchedAt,
    this.publishedAt,
    this.updatedAt,
    this.employment = '',
    this.kind = '',
  });

  final String key, board, company, title, city, region, url, employment, kind;
  final DateTime fetchedAt;
  final DateTime? publishedAt, updatedAt;

  Iterable<String> get directions => careerDirections.entries
      .where((entry) => entry.value.hasMatch(title))
      .map((entry) => entry.key);

  bool matches(
    String query, {
    String region = '',
    String direction = '',
    String city = '',
  }) {
    if (region.isNotEmpty && region != this.region) return false;
    if (direction.isNotEmpty && !directions.contains(direction)) return false;
    if (city.isNotEmpty && city != careerCity(this.city, this.region)) {
      return false;
    }
    final text =
        '$company $title ${this.city} ${careerCity(this.city, this.region)} $employment ${directions.join(' ')}'
            .toLowerCase();
    return query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .every(text.contains);
  }

  static LivePosting? fromProvider(
    CareerBoard board,
    Map row,
    DateTime fetchedAt,
  ) {
    final smart = board.provider == 'smart';
    if (smart && row['visibility'] != null && row['visibility'] != 'PUBLIC') {
      return null;
    }
    final location = _map(row['location']);
    if (smart && _value(location['country']).toLowerCase() != 'cn') return null;
    final id = _value(row['id']);
    final title = _value(row[smart ? 'name' : 'title']);
    final deadline = _stamp(row['application_deadline']);
    if (id.isEmpty ||
        title.isEmpty ||
        (deadline?.isBefore(fetchedAt) ?? false)) {
      return null;
    }
    final url = smart
        ? Uri.https('jobs.smartrecruiters.com', '/${board.id}/$id').toString()
        : _value(row['absolute_url']);
    if (careerLink(url) == null) return null;
    final posting = LivePosting(
      key: '${board.id}:$id',
      board: board.id,
      company: board.name,
      title: title,
      city: _value(location[smart ? 'city' : 'name']),
      region: board.region,
      url: url,
      publishedAt: _stamp(row[smart ? 'releasedDate' : 'first_published']),
      updatedAt: _stamp(row['updated_at']),
      fetchedAt: fetchedAt,
      employment: _value(_map(row['typeOfEmployment'])['label']),
    );
    return posting.directions.isEmpty ? null : posting;
  }

  factory LivePosting.fromJson(Map row) => LivePosting(
    key: _value(row['key']),
    board: _value(row['board']),
    company: _value(row['company']),
    title: _value(row['title']),
    city: _value(row['city']),
    region: _value(row['region']),
    url: _value(row['url']),
    employment: _value(row['employment']),
    kind: _value(row['kind']),
    publishedAt: _stamp(row['published_at']),
    updatedAt: _stamp(row['updated_at']),
    fetchedAt: DateTime.parse(_value(row['fetched_at'])),
  );

  Map<String, dynamic> toJson() => {
    'key': key,
    'board': board,
    'company': company,
    'title': title,
    'city': city,
    'region': region,
    'url': url,
    'employment': employment,
    if (kind.isNotEmpty) 'kind': kind,
    'published_at': publishedAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'fetched_at': fetchedAt.toUtc().toIso8601String(),
  };
}

class LiveJobsSnapshot {
  const LiveJobsSnapshot({
    this.postings = const [],
    this.failures = const {},
    this.successfulSources = const {},
    this.checkedAt,
  });

  final List<LivePosting> postings;
  final Map<String, String> failures;
  final Set<String> successfulSources;
  final DateTime? checkedAt;

  // UTC midnight is 08:00 in Beijing all year.
  static DateTime dailySlot(DateTime now) {
    final utc = now.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }

  bool needsRefresh(DateTime now) =>
      checkedAt == null || checkedAt!.isBefore(dailySlot(now));

  bool isCached(LivePosting posting, DateTime now) =>
      failures.containsKey(posting.board) ||
      posting.fetchedAt.isBefore(dailySlot(now));

  factory LiveJobsSnapshot.parse(String json) {
    final data = jsonDecode(json) as Map;
    return LiveJobsSnapshot(
      postings: (data['postings'] as List)
          .whereType<Map>()
          .map(LivePosting.fromJson)
          .where((item) => item.key.isNotEmpty && careerLink(item.url) != null)
          .toList(),
      failures: Map<String, String>.from(_map(data['failures'])),
      successfulSources: (data['successful_sources'] as List? ?? const [])
          .whereType<String>()
          .toSet(),
      checkedAt: _stamp(data['checked_at']),
    );
  }

  Map<String, dynamic> toJson() => {
    'checked_at': checkedAt?.toUtc().toIso8601String(),
    'failures': failures,
    'successful_sources': successfulSources.toList()..sort(),
    'postings': postings.map((posting) => posting.toJson()).toList(),
  };
}

int _latest(LivePosting left, LivePosting right) =>
    (right.publishedAt ?? right.updatedAt ?? DateTime.utc(1900)).compareTo(
      left.publishedAt ?? left.updatedAt ?? DateTime.utc(1900),
    );

Future<LiveJobsSnapshot> collectLiveJobs({
  required LiveJobsSnapshot previous,
  Future<String> Function(String) fetch = PublicSourceService.fetch,
  DateTime Function() clock = DateTime.now,
  List<CareerBoard> boards = careerBoards,
  List<CareerSource> sources = const [],
  CareerFetch? webFetch,
}) async {
  final now = clock().toUtc();
  final failures = <String, String>{};
  final successful = <String>{};
  final postings = await Future.wait(
    boards.map((board) async {
      try {
        Future<Map> get(Uri url) async =>
            jsonDecode(
                  await fetch(
                    url.toString(),
                  ).timeout(const Duration(seconds: 20)),
                )
                as Map;
        final List raw;
        if (board.provider == 'smart') {
          Uri address({String keyword = '', int offset = 0}) => Uri.https(
            'api.smartrecruiters.com',
            '/v1/companies/${board.id}/postings',
            {
              'country': 'cn',
              'limit': '100',
              'offset': '$offset',
              if (keyword.isNotEmpty) 'q': keyword,
            },
          );
          if (board.id == 'BoschGroup') {
            final batches = await Future.wait([
              for (final keyword in [
                '',
                'robot',
                '机械',
                '控制',
                'embedded',
                '自动化',
              ])
                get(address(keyword: keyword)),
            ]);
            raw = [for (final batch in batches) ...(batch['content'] as List)];
          } else {
            final first = await get(address());
            final total = first['totalFound'];
            raw = [
              ...(first['content'] as List),
              if (total is num && total > 100)
                ...((await get(address(offset: 100)))['content'] as List),
            ];
          }
        } else {
          final response = await get(
            Uri.https(
              'boards-api.greenhouse.io',
              '/v1/boards/${board.id}/jobs',
            ),
          );
          raw = response['jobs'] as List;
        }
        final found = <String, LivePosting>{};
        for (final row in raw.whereType<Map>()) {
          final posting = LivePosting.fromProvider(board, row, now);
          if (posting != null) found[posting.key] = posting;
        }
        successful.add(board.id);
        return found.values.toList()..sort(_latest);
      } catch (_) {
        failures[board.id] = '来源暂时不可用，保留上次快照';
        return previous.postings
            .where((posting) => posting.board == board.id)
            .toList();
      }
    }),
  );
  final all = postings.expand((items) => items).toList();
  final active = sources.where((source) => source.kind != null).toList();
  final pages = CareerPages(fetch: webFetch);
  for (var offset = 0; offset < active.length; offset += 4) {
    final updates = await Future.wait(
      active.skip(offset).take(4).map((source) async {
        final history = previous.postings.where(
          (row) =>
              row.board == source.id &&
              !now.isAfter(
                (row.publishedAt ?? row.fetchedAt).add(careerNoticeRetention),
              ),
        );
        try {
          final body = await pages
              .read(source.address)
              .timeout(const Duration(seconds: 25));
          final rows = parseCareerPage(source, body);
          if (rows.isEmpty) throw const FormatException('公开页面暂无可采集的招聘条目。');
          final byKey = <String, LivePosting>{
            if (source.kind == CareerPageKind.notice ||
                source.kind == CareerPageKind.wechatFeed)
              for (final row in history) row.key: row,
          };
          for (final row in rows) {
            final url = row.url.toString();
            final key = '${source.id}:${sha256.convert(utf8.encode(url))}';
            if (row.published?.add(careerNoticeRetention).isBefore(now) ??
                false) {
              byKey.remove(key);
              continue;
            }
            byKey[key] = LivePosting(
              key: key,
              board: source.id,
              company: row.company.isEmpty ? source.name : row.company,
              title: row.title,
              city: row.city,
              region: '中国大陆',
              url: url,
              kind: row.kind,
              publishedAt: row.published,
              fetchedAt: now,
            );
          }
          successful.add(source.id);
          return byKey.values.toList();
        } catch (error) {
          failures[source.id] = error is PublicSourceHttpException
              ? error.message
              : error is FormatException && error.source == null
              ? error.message
              : '来源暂时不可用。';
          return history.toList();
        }
      }),
    );
    all.addAll(updates.expand((rows) => rows));
  }
  final uniqueUrls = <String, LivePosting>{};
  for (final row in all) {
    uniqueUrls.putIfAbsent(row.url, () => row);
  }
  return LiveJobsSnapshot(
    postings: uniqueUrls.values.toList()..sort(_latest),
    checkedAt: now,
    failures: failures,
    successfulSources: successful,
  );
}

String? windowsLiveJobsPath() {
  final local = Platform.isWindows
      ? Platform.environment['LOCALAPPDATA']
      : null;
  return local == null ? null : '$local/WorkSpace/career/live-postings.json';
}

LiveJobsSnapshot newestJobsSnapshot(
  LiveJobsSnapshot current,
  LiveJobsSnapshot? candidate,
) =>
    candidate != null &&
        !(current.checkedAt?.isAfter(
              candidate.checkedAt ?? DateTime.utc(1900),
            ) ??
            false)
    ? candidate
    : current;

Future<LiveJobsSnapshot> refreshDailyJobs({
  required File file,
  required LiveJobsSnapshot fallback,
  required List<CareerSource> sources,
  bool manual = false,
  DateTime Function() clock = DateTime.now,
}) async {
  await file.parent.create(recursive: true);
  final lock = await File('${file.path}.lock').open(mode: FileMode.append);
  try {
    try {
      await lock.lock(FileLock.exclusive);
    } on FileSystemException {
      return newestJobsSnapshot(fallback, await readJobsCache(file));
    }
    final previous = newestJobsSnapshot(fallback, await readJobsCache(file));
    if (!manual && !previous.needsRefresh(clock())) return previous;
    final snapshot = await collectLiveJobs(
      previous: previous,
      sources: sources,
      clock: clock,
    );
    await writeJobsCache(file, snapshot);
    return snapshot;
  } finally {
    await lock.close();
  }
}

Future<LiveJobsSnapshot?> readJobsCache(File file) async {
  try {
    return LiveJobsSnapshot.parse(await file.readAsString());
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

Future<void> writeJobsCache(File file, LiveJobsSnapshot snapshot) async {
  await file.parent.create(recursive: true);
  final staged = File(
    '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
  );
  try {
    await staged.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
    await staged.rename(file.path);
  } finally {
    if (await staged.exists()) await staged.delete();
  }
}
