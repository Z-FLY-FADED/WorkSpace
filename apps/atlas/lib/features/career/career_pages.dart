import 'dart:async';
import 'dart:io';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../industry/feed_service.dart';
import '../research/public_source_service.dart';
import 'career_link.dart';
import 'career_sources.dart';

typedef CareerFetch = Future<String> Function(String url);
typedef CareerPageItem = ({
  Uri url,
  String title,
  String company,
  String city,
  String kind,
  DateTime? published,
});

const _agent = 'WorkSpaceCareerCollector';

class CareerPages {
  CareerPages({CareerFetch? fetch}) : _testFetch = fetch;

  final CareerFetch? _testFetch;
  final _robots = <String, Future<String>>{};

  Future<String> read(String url) async {
    final fetch = _testFetch;

    Future<void> check(Uri uri) async {
      final robots = await _robots.putIfAbsent(uri.origin, () async {
        final url = '${uri.origin}/robots.txt';
        try {
          return await (fetch?.call(url) ??
                  PublicSourceService.fetch(url, userAgent: _agent))
              .timeout(const Duration(seconds: 10));
        } on PublicSourceHttpException catch (error) {
          if (error.status == HttpStatus.notFound ||
              error.status == HttpStatus.gone) {
            return '';
          }
          rethrow;
        }
      });
      if (!careerRobotsAllows(robots, uri)) {
        throw const FormatException('站点的 robots.txt 禁止采集此页面。');
      }
    }

    if (fetch != null) {
      await check(Uri.parse(url));
      return fetch(url);
    }
    return PublicSourceService.fetch(
      url,
      userAgent: _agent,
      beforeRequest: check,
    );
  }
}

bool careerRobotsAllows(String text, Uri url) {
  final specific = <(bool, String)>[];
  final general = <(bool, String)>[];
  final agents = <String>[];
  var seenRules = false;
  var specificGroup = false;
  for (final line in text.split('\n')) {
    final entry = line.split('#').first.trim();
    final separator = entry.indexOf(':');
    if (separator < 0) continue;
    final field = entry.substring(0, separator).trim().toLowerCase();
    final value = entry.substring(separator + 1).trim();
    if (field == 'user-agent') {
      if (seenRules) agents.clear();
      agents.add(value.toLowerCase());
      seenRules = false;
      specificGroup |= value.toLowerCase() == _agent.toLowerCase();
      continue;
    }
    if (field != 'disallow' && field != 'allow') continue;
    seenRules = true;
    if (value.isEmpty) continue;
    final rule = (field == 'allow', value);
    if (agents.contains(_agent.toLowerCase())) specific.add(rule);
    if (agents.contains('*')) general.add(rule);
  }
  final pathAndQuery =
      '${url.path.isEmpty ? '/' : url.path}'
      '${url.hasQuery ? '?${url.query}' : ''}';
  var bestLength = -1;
  var allowed = true;
  for (final (allow, rule) in specificGroup ? specific : general) {
    final end = rule.endsWith(r'$');
    final pattern = RegExp.escape(
      end ? rule.substring(0, rule.length - 1) : rule,
    ).replaceAll(r'\*', '.*');
    final length = rule.replaceAll(RegExp(r'[*$]'), '').length;
    if (RegExp('^$pattern${end ? r'$' : ''}').hasMatch(pathAndQuery) &&
        (length > bestLength || (length == bestLength && allow))) {
      allowed = allow;
      bestLength = length;
    }
  }
  return allowed;
}

final _recruitingTitle = RegExp(r'招聘|招募|引才|宣讲|校招|社招|双选|招录|选调|专场|实习招聘');
final _nonRecruitingTitle = RegExp(
  r'拟聘|拟录用|工作总结|(?:圆满|顺利|成功)(?:举办|举行)|管理办法|服务指南|考试成绩|体检结果|政策解读',
);
final _campusDetail = RegExp(r'^/(?:teachin|campus|jobfair)/view/');

String _clean(String? value) =>
    (value ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

String _text(Element? node, String selector) =>
    _clean(node?.querySelector(selector)?.text);

DateTime? _chinaDate(String input) {
  final match = RegExp(
    r'(\d{4})[-/年](\d{1,2})[-/月](\d{1,2})',
  ).firstMatch(input);
  if (match == null) return null;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  final date = DateTime.utc(year, month, day);
  return date.year == year && date.month == month && date.day == day
      ? date.subtract(const Duration(hours: 8))
      : null;
}

DateTime? _feedDate(String input) {
  final timestamp = DateTime.tryParse(input);
  if (timestamp != null) return timestamp.toUtc();
  try {
    return HttpDate.parse(input);
  } on FormatException {
    return _chinaDate(input);
  }
}

const careerNoticeRetention = Duration(days: 120);

List<CareerPageItem> parseCareerPage(CareerSource source, String body) {
  final kind = source.kind;
  if (kind == CareerPageKind.wechatFeed ||
      kind == CareerPageKind.platformFeed) {
    final wechat = kind == CareerPageKind.wechatFeed;
    final feed = FeedService.parse(body, source.address, source.name, '');
    return [
      for (final entry in feed)
        if (careerLink(entry['canonical_url'] as String) case final Uri url)
          if (_fromPublisher(url, source))
            if ((!wechat ||
                    _recruitingTitle.hasMatch(entry['title'] as String)) &&
                !_nonRecruitingTitle.hasMatch(entry['title'] as String))
              (
                url: url,
                title: _clean(entry['title'] as String),
                company: source.name,
                city: '',
                kind: wechat ? '公众号推文' : '平台岗位',
                published: _feedDate(entry['published_at'] as String),
              ),
    ];
  }
  if (kind == null) return [];
  final document = html.parse(body);
  final records = RegExp(
    r'<record>\s*<!\[CDATA\[([\s\S]*?)\]\]>\s*</record>',
  ).allMatches(body).map((match) => match[1]!).join();
  final links = [
    ...document.querySelectorAll(source.linkSelector),
    ...html.parseFragment(records).querySelectorAll('a[href]'),
  ];
  final base = Uri.parse(source.address);
  final path = RegExp(source.pathPattern);
  final items = <Uri, CareerPageItem>{};
  for (final node in links) {
    final href =
        node.attributes['href'] ??
        RegExp(
          r'''^windowOpen\(["']([^"']+)["']\)''',
        ).firstMatch(node.attributes['onclick'] ?? '')?[1];
    final relative = Uri.tryParse((href ?? '').replaceAll(r'\/', '/'));
    if (relative == null) continue;
    final url = base.resolveUri(relative).removeFragment();
    if (url.host != base.host || !path.hasMatch(url.path)) continue;
    if (careerLink(url.toString()) == null) continue;
    final row = _parseRow(source, node, url);
    if (row == null) continue;
    items.putIfAbsent(url, () => row);
  }
  return items.values.toList();
}

bool _fromPublisher(Uri url, CareerSource source) {
  if (source.channel == CareerChannel.wechat) {
    return url.host == 'mp.weixin.qq.com' &&
        (url.path.startsWith('/s/') ||
            (url.path == '/s' && url.queryParameters.containsKey('mid')));
  }
  if (source.id == 'zhaopin') {
    return url.host == 'jobs.zhaopin.com' &&
        RegExp(r'^/[A-Z]{2}\d+J\d+\.html?$').hasMatch(url.path);
  }
  final host = Uri.parse(source.home).host;
  return url.host == host &&
      (url.path.startsWith('/job_detail/') || url.path.startsWith('/job/'));
}

CareerPageItem? _parseRow(CareerSource source, Element node, Uri url) {
  final titleNode = node.querySelector(
    '.zpgg, .noticeConListText, .title, .name',
  );
  final label = _clean(node.attributes['title']);
  final title = _clean(label.isEmpty ? titleNode?.text ?? node.text : label)
      .replaceFirst(RegExp(r'^[•·]\s*'), '')
      .replaceFirst(
        RegExp(r'^\[?\d{2,4}[-/.]\d{1,2}(?:[-/.]\d{1,2})?\]?\s*'),
        '',
      );
  if (source.kind == CareerPageKind.jobList) {
    if (title.length < 2 || title.length > 220) return null;
    return (
      url: url,
      title: title,
      company: source.name,
      city: source.locationSelector.isEmpty
          ? ''
          : _text(node.parent?.parent, source.locationSelector),
      kind: '',
      published: null,
    );
  }
  final event = _campusDetail.hasMatch(url.path);
  if (title.length < 5 ||
      title.length > 220 ||
      (!event && !_recruitingTitle.hasMatch(title)) ||
      _nonRecruitingTitle.hasMatch(title)) {
    return null;
  }
  final datePath = url.path.replaceFirstMapped(
    RegExp(r'/t?(\d{4})(\d{2})(\d{2})(?=[_/])'),
    (match) => '/${match[1]}-${match[2]}-${match[3]}',
  );
  final date = event
      ? null
      : _chinaDate(datePath) ??
            _chinaDate(_text(node, 'time, .zpggtime, .noticeConListTime')) ??
            _publishedInList(node);
  return (
    url: url,
    title: title,
    company: source.name,
    city: '',
    kind: url.path.startsWith('/teachin/') ? '宣讲会' : '招聘公告',
    published: date,
  );
}

DateTime? _publishedInList(Element node) {
  const selector = 'time, .time, .date';
  final nearby = _chinaDate(_text(node.parent, selector));
  if (nearby != null) return nearby;
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    if (parent.localName == 'dl') {
      final year = _text(parent, 'dt i');
      final monthDay = _text(parent, 'dt span');
      final date = _chinaDate('$year-$monthDay');
      if (date != null) return date;
    }
    if (parent.localName == 'li' || parent.classes.contains('views-row')) {
      return _chinaDate(_text(parent, selector));
    }
  }
  return null;
}
