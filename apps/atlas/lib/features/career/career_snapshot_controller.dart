import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/runtime_policy.dart';
import '../workspace/workspace_controller.dart';
import 'career_snapshot_worker.dart';
import 'career_sources.dart';
import 'live_jobs.dart';

class CareerSnapshotController extends ChangeNotifier {
  CareerSnapshotController({
    WorkspaceController? workspace,
    File? cacheFile,
    Future<CareerSnapshotRun> Function(CareerSnapshotRequest) run =
        runCareerSnapshotInBackground,
  }) : _workspace = workspace,
       _cacheFile = cacheFile,
       _run = run {
    workspace?.addListener(_collectAtStartup);
    _collectAtStartup();
  }

  final WorkspaceController? _workspace;
  final Future<CareerSnapshotRun> Function(CareerSnapshotRequest) _run;
  File? _cacheFile;
  Future<void>? _loadingCache, _pendingRefresh;
  bool _disposed = false;
  LiveJobsSnapshot? _snapshot;
  List<CareerUniversity> _schools = const [];
  List<CareerSource> _sources = const [];
  String _error = '';

  LiveJobsSnapshot? get snapshot => _snapshot;
  List<CareerUniversity> get schools => _schools;
  List<CareerSource> get sources => _sources;
  String get error => _error;
  bool get canRefresh => _cacheFile != null && _snapshot != null;
  bool get refreshing => _pendingRefresh != null;
  bool get _allowsPublic {
    final workspace = _workspace;
    return workspace == null || RuntimePolicy.read(workspace.all).allowsPublic;
  }

  void _collectAtStartup() {
    final workspace = _workspace;
    if (workspace == null || !workspace.connected) return;
    workspace.removeListener(_collectAtStartup);
    if (_allowsPublic) unawaited(refresh());
  }

  Future<void> load() => _loadingCache ??= _readCache();

  Future<void> _readCache() async {
    try {
      _snapshot = LiveJobsSnapshot.parse(
        await rootBundle.loadString('assets/career_live_snapshot.json'),
      );
      _notify();
      _schools = parseCareerUniversities(
        await rootBundle.loadString('assets/career_universities.json'),
      );
      _sources = careerSources(_schools, const {});
      if (_cacheFile == null) {
        final dir = await getApplicationSupportDirectory();
        final legacy = File('${dir.path}/career/live-postings.json');
        final shared = windowsLiveJobsPath();
        _cacheFile = shared == null ? legacy : File(shared);
        if (shared != null) {
          _snapshot = newestJobsSnapshot(
            _snapshot!,
            await readJobsCache(legacy),
          );
        }
      }
      final cache = _cacheFile!;
      _snapshot = newestJobsSnapshot(_snapshot!, await readJobsCache(cache));
      _sources = careerSources(
        _schools,
        await readCareerFeeds(File('${cache.parent.path}/career-feeds.json')),
      );
    } on MissingPluginException {
      // The bundled snapshot can still be read where local storage is unavailable.
    } catch (_) {
      _error = '暂时无法读取招聘快照。';
    } finally {
      _notify();
    }
  }

  Future<void> refresh() {
    if (_disposed) return Future.value();
    final current = _pendingRefresh;
    if (current != null) return current;
    final refresh = _pendingRefresh = _collect();
    _notify();
    return refresh;
  }

  Future<void> _collect() async {
    try {
      await load();
      if (_disposed || !canRefresh || !_allowsPublic) return;
      _error = '';
      final result = await _run((
        outputPath: _cacheFile!.path,
        schools: _schools,
        fallback: _snapshot!,
        forceRefresh: true,
      ));
      if (_disposed) return;
      _snapshot = result.snapshot;
      _sources = result.sources;
    } catch (_) {
      _error = '暂时无法更新岗位，保留上次可用快照。';
    } finally {
      _pendingRefresh = null;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _workspace?.removeListener(_collectAtStartup);
    super.dispose();
  }
}
