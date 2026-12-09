import 'dart:io';
import 'dart:isolate';

import 'career_sources.dart';
import 'live_jobs.dart';

typedef CareerSnapshotRequest = ({
  String outputPath,
  List<CareerUniversity> schools,
  LiveJobsSnapshot fallback,
  bool forceRefresh,
});

typedef CareerSnapshotRun = ({
  LiveJobsSnapshot snapshot,
  List<CareerSource> sources,
});

Future<CareerSnapshotRun> runCareerSnapshot(
  CareerSnapshotRequest request,
) async {
  final file = File(request.outputPath);
  final feeds = await readCareerFeeds(
    File('${file.parent.path}/career-feeds.json'),
  );
  final sources = careerSources(request.schools, feeds);
  final snapshot = await refreshDailyJobs(
    file: file,
    fallback: request.fallback,
    sources: sources,
    manual: request.forceRefresh,
  );
  return (snapshot: snapshot, sources: sources);
}

Future<CareerSnapshotRun> runCareerSnapshotInBackground(
  CareerSnapshotRequest request,
) =>
    Isolate.run(() => runCareerSnapshot(request), debugName: 'career-snapshot');
