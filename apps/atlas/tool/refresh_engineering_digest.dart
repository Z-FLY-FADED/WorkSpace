import 'dart:convert';
import 'dart:io';
// The CLI uses the live workspace source with an ASCII package-cache stage.
// ignore: avoid_relative_lib_imports
import '../lib/features/industry/engineering_digest.dart';

Future<void> main(List<String> args) async {
  final manifest = File('apps/atlas/assets/engineering_sources.json');
  final bundled = File('apps/atlas/assets/engineering_snapshot.json');
  final target =
      args.where((arg) => !arg.startsWith('--')).firstOrNull ??
      windowsEngineeringDigestPath();
  if (target == null) throw StateError('请指定工程快照输出路径。');
  final sources = engineeringRows(jsonDecode(await manifest.readAsString()));
  final digest = await refreshEngineeringDigest(
    file: File(target),
    sources: sources,
    fallback: EngineeringDigest.parse(await bundled.readAsString()),
    manual: args.contains('--now'),
  );
  stdout.writeln(
    '工程速览 ${digest.entries.length} 条，'
    '本次检查 ${digest.checkedAt?.toIso8601String() ?? '暂无'}，'
    '${digest.errors.length} 个来源未更新。',
  );
  for (final error in digest.errors.entries) {
    stderr.writeln('${error.key} · ${error.value}');
  }
  if (digest.errors.length == sources.length) exitCode = 1;
}
