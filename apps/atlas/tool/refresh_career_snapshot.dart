import 'dart:convert';
import 'dart:io';
// The updater runs from the live source tree with an ASCII dependency stage.
// ignore: avoid_relative_lib_imports
import '../lib/features/career/career_sources.dart';
// ignore: avoid_relative_lib_imports
import '../lib/features/career/career_snapshot_worker.dart';
// ignore: avoid_relative_lib_imports
import '../lib/features/career/live_jobs.dart';

Future<void> main(List<String> args) async {
  final target =
      args.where((arg) => !arg.startsWith('--')).firstOrNull ??
      windowsLiveJobsPath();
  if (target == null) throw ArgumentError('请指定招聘快照输出路径。');
  final output = File(target);
  final schools = parseCareerUniversities(
    await File('apps/atlas/assets/career_universities.json').readAsString(),
  );
  final fallback = await readJobsCache(
    File('apps/atlas/assets/career_live_snapshot.json'),
  );
  final (snapshot: snapshot, sources: sources) = await runCareerSnapshot((
    outputPath: output.path,
    schools: schools,
    fallback: fallback ?? const LiveJobsSnapshot(),
    forceRefresh: args.contains('--now'),
  ));
  final counts = <String, int>{};
  for (final job in snapshot.postings) {
    counts.update(job.board, (count) => count + 1, ifAbsent: () => 1);
  }
  stdout.writeln(
    jsonEncode({
      'checked_at': snapshot.checkedAt?.toIso8601String(),
      'total_records': snapshot.postings.length,
      'successful_sources': snapshot.successfulSources.toList()..sort(),
      'counts': counts,
      'failures': snapshot.failures,
      'universities': schools.length,
      'wechat_verified': schools
          .where((school) => school.wechat.isNotEmpty)
          .length,
      'wechat_configured': sources
          .where((source) => source.channel == CareerChannel.wechat)
          .length,
      'wechat_updated': snapshot.successfulSources
          .where((id) => id.startsWith('wechat:'))
          .length,
    }),
  );
  if (snapshot.successfulSources.isEmpty) exitCode = 1;
}
