import 'dart:convert';
import 'dart:io';
import 'feed_service.dart';
import 'industry_sources.dart';

typedef EngineeringRow = Map<String, dynamic>;

List<EngineeringRow> engineeringRows(Object? data) => data is List
    ? data
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList()
    : [];

String engineeringText(EngineeringRow row, String key) =>
    row[key]?.toString() ?? '';

class EngineeringDigest {
  const EngineeringDigest({
    this.entries = const [],
    this.errors = const {},
    this.checkedAt,
    this.updatedAt,
  });

  final List<EngineeringRow> entries;
  final Map<String, String> errors;
  final DateTime? checkedAt, updatedAt;

  factory EngineeringDigest.parse(String text) {
    final data = jsonDecode(text) as Map<String, dynamic>;
    return EngineeringDigest(
      entries: engineeringRows(data['entries']),
      errors: Map<String, String>.from(data['errors'] as Map? ?? const {}),
      checkedAt: DateTime.tryParse('${data['checked_at']}'),
      updatedAt: DateTime.tryParse('${data['updated_at']}'),
    );
  }

  Map<String, dynamic> toJson() => {
    'checked_at': checkedAt?.toUtc().toIso8601String(),
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'entries': entries,
    'errors': errors,
  };

  static DateTime beijingTime(DateTime value) =>
      value.toUtc().add(const Duration(hours: 8));

  bool due(DateTime now) {
    final beijing = beijingTime(now);
    if (beijing.hour < 8) return false;
    final slot = DateTime.utc(beijing.year, beijing.month, beijing.day);
    return checkedAt == null || checkedAt!.isBefore(slot);
  }
}

Future<EngineeringDigest?> readEngineeringDigest(File file) async {
  try {
    if (!await file.exists()) return null;
    return EngineeringDigest.parse(await file.readAsString());
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  } on FileSystemException {
    return null;
  }
}

String? windowsEngineeringDigestPath() {
  final root = Platform.isWindows ? Platform.environment['LOCALAPPDATA'] : null;
  return root == null ? null : '$root/WorkSpace/industry/engineering.json';
}

typedef ReadEngineeringFeed =
    Future<List<EngineeringRow>> Function(
      String url,
      String source,
      String topic,
    );

Future<EngineeringDigest> refreshEngineeringDigest({
  required File file,
  required List<EngineeringRow> sources,
  required EngineeringDigest fallback,
  bool manual = false,
  ReadEngineeringFeed readFeed = FeedService.read,
  DateTime Function() clock = DateTime.now,
}) async {
  await file.parent.create(recursive: true);
  final lock = await File('${file.path}.lock').open(mode: FileMode.append);
  try {
    try {
      await lock.lock();
    } on FileSystemException {
      return await readEngineeringDigest(file) ?? fallback;
    }
    final previous = await readEngineeringDigest(file) ?? fallback;
    final start = clock().toUtc();
    if (!manual && !previous.due(start)) return previous;

    final entries = <EngineeringRow>[];
    final errors = <String, String>{};
    for (var offset = 0; offset < sources.length; offset += 4) {
      final results = await Future.wait(
        sources.skip(offset).take(4).map((source) async {
          final name = engineeringText(source, 'name');
          try {
            final raw = await readFeed(
              engineeringText(source, 'feed'),
              name,
              engineeringText(source, 'topic'),
            ).timeout(const Duration(seconds: 28));
            if (raw.isEmpty) throw const FormatException('订阅源没有可解析条目');
            final terms = (source['keywords'] as List? ?? const [])
                .whereType<String>();
            final rows = raw.where((row) {
              if (terms.isEmpty) return true;
              final words = '${row['title']} ${row['summary']}';
              return terms.any(
                (term) => RegExp(
                  '\\b${RegExp.escape(term)}\\b',
                  caseSensitive: false,
                ).hasMatch(words),
              );
            }).toList()..sort(compareEngineeringDates);
            return rows.take(6).map((row) {
              final summary = engineeringText(row, 'summary')
                  .replaceAll(RegExp(r'https?://\S+|\S+\.(?:mp4|webm)\b'), ' ')
                  .replaceAll(
                    RegExp(r'[\u{1F300}-\u{1FAFF}\uFE0F]', unicode: true),
                    ' ',
                  )
                  .replaceAll(RegExp(r'\s+'), ' ')
                  .trim();
              final firstWords = summary.split(' ').take(18).join(' ');
              final excerpt = String.fromCharCodes(firstWords.runes.take(150));
              return <String, dynamic>{
                'title': engineeringText(row, 'title'),
                'source_name': name,
                'industry': engineeringText(source, 'topic'),
                'type': engineeringText(source, 'type'),
                'canonical_url': engineeringText(row, 'canonical_url'),
                'published_at': industryPublishedAt(
                  engineeringText(row, 'published_at'),
                )?.toUtc().toIso8601String(),
                'date_type': row['date_type'],
                'summary': excerpt == summary ? summary : '$excerpt…',
              };
            }).toList();
          } catch (e) {
            errors[name] = e is FormatException ? e.message : '订阅请求未完成';
            return previous.entries
                .where((row) => engineeringText(row, 'source_name') == name)
                .toList();
          }
        }),
      );
      entries.addAll(results.expand((rows) => rows));
    }
    final unique = <String, EngineeringRow>{};
    for (final entry in entries) {
      final link = engineeringText(entry, 'canonical_url');
      if (link.isNotEmpty) unique.putIfAbsent(link, () => entry);
    }
    final current = EngineeringDigest(
      entries: unique.values.toList()..sort(compareEngineeringDates),
      errors: errors,
      checkedAt: start,
      updatedAt: errors.length == sources.length ? previous.updatedAt : start,
    );
    final staging = await file.parent.createTemp('engineering-write-');
    try {
      final next = File('${staging.path}/digest.json');
      await next.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(current.toJson())}\n',
        flush: true,
      );
      await next.rename(file.path);
    } finally {
      if (await File('${staging.path}/digest.json').exists()) {
        await File('${staging.path}/digest.json').delete();
      }
      await staging.delete();
    }
    return current;
  } finally {
    await lock.close();
  }
}

int compareEngineeringDates(EngineeringRow a, EngineeringRow b) {
  final left = industryPublishedAt(engineeringText(a, 'published_at'));
  final right = industryPublishedAt(engineeringText(b, 'published_at'));
  if (left == null) return right == null ? 0 : 1;
  return right == null ? -1 : right.compareTo(left);
}
