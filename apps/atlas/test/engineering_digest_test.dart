import 'dart:io';
import 'package:atlas_workspace/features/industry/engineering_digest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Daily refresh uses the Beijing 08:00 boundary', () {
    final previous = EngineeringDigest(checkedAt: DateTime.utc(2026, 11, 9));
    expect(previous.due(DateTime.utc(2026, 11, 9, 13)), isFalse);
    expect(previous.due(DateTime.utc(2026, 11, 9, 23, 59)), isFalse);
    expect(previous.due(DateTime.utc(2026, 11, 10)), isTrue);
    expect(
      EngineeringDigest(
        checkedAt: DateTime.utc(2026, 11, 9, 23, 30),
      ).due(DateTime.utc(2026, 11, 10)),
      isTrue,
    );
  });

  test(
    'Refresh preserves failed sources and skips a second daily collection',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'atlas-engineering-',
      );
      final file = File('${folder.path}/digest.json');
      addTearDown(() async {
        for (final entry in [file, File('${file.path}.lock')]) {
          if (await entry.exists()) await entry.delete();
        }
        await folder.delete();
      });
      const previous = EngineeringDigest(
        entries: [
          {
            'source_name': 'Offline',
            'title': 'Previously collected',
            'canonical_url': 'https://example.org/old',
          },
        ],
      );
      var calls = 0;
      Future<List<EngineeringRow>> fetch(
        String url,
        String name,
        String topic,
      ) async {
        calls++;
        if (name == 'Offline') throw const FormatException('HTTP 503');
        return List.generate(
          2,
          (_) => {
            'title': 'Stable release',
            'canonical_url': 'https://example.org/current',
            'published_at': '2026-11-10T00:00:00Z',
          },
        );
      }

      Future<EngineeringDigest> refresh() => refreshEngineeringDigest(
        file: file,
        sources: const [
          {'name': 'Offline', 'topic': '机器人', 'type': 'engineering'},
          {'name': 'Healthy', 'topic': 'AI', 'type': 'release'},
        ],
        fallback: previous,
        readFeed: fetch,
        clock: () => DateTime.utc(2026, 11, 10, 1),
      );

      final fresh = await refresh();
      expect(fresh.entries.map((row) => row['title']), [
        'Stable release',
        'Previously collected',
      ]);
      expect(fresh.errors, {'Offline': 'HTTP 503'});
      expect(fresh.updatedAt, DateTime.utc(2026, 11, 10, 1));
      expect((await refresh()).entries.length, 2);
      expect(calls, 2);
    },
  );
}
