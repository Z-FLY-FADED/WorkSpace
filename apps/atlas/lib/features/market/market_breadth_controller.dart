import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/runtime_policy.dart';
import '../workspace/workspace_controller.dart';
import 'market_breadth_service.dart';

class MarketBreadthController extends ChangeNotifier {
  MarketBreadthController({
    required WorkspaceController workspace,
    Future<MainlandBreadthSnapshot?> Function(DateTime) fetch =
        MarketBreadthService.fetch,
    Future<File> Function() cacheFile = _marketCacheFile,
    DateTime Function() clock = DateTime.now,
  }) : _workspace = workspace,
       _fetch = fetch,
       _resolveCacheFile = cacheFile,
       _clock = clock {
    _loaded = _load();
    _workspace.addListener(_checkForNewClose);
    _checkForNewClose();
  }

  final WorkspaceController _workspace;
  final Future<MainlandBreadthSnapshot?> Function(DateTime) _fetch;
  final Future<File> Function() _resolveCacheFile;
  final DateTime Function() _clock;
  late final Future<void> _loaded;
  File? _cacheFile;
  Future<void>? _pending;
  MainlandBreadthSnapshot? _snapshot;
  DateTime? _lastAttempt;
  bool _disposed = false;

  MainlandBreadthSnapshot? get snapshot => _snapshot;
  bool get refreshing => _pending != null;

  void _checkForNewClose() {
    if (_workspace.lastSynced != null) unawaited(refresh());
  }

  Future<void> refresh({bool force = false}) async {
    await _loaded;
    if (_disposed || !RuntimePolicy.read(_workspace.all).allowsPublic) return;
    final current = _pending;
    if (current != null) return current;

    final now = _clock().toUtc();
    final previous = _snapshot;
    final target = lastPossibleMainlandClose(now);
    final lastAttempt = _lastAttempt;
    if (!force &&
        ((previous != null &&
                previous.complete &&
                !previous.day.isBefore(target)) ||
            (lastAttempt != null &&
                lastPossibleMainlandClose(lastAttempt) == target &&
                now.difference(lastAttempt).abs() <
                    const Duration(minutes: 30)))) {
      return;
    }

    _lastAttempt = now;
    final pending = _pending = _collect(now);
    _notify();
    try {
      await pending;
    } on Exception {
      // The next workspace refresh can retry with the previous snapshot intact.
    } finally {
      _pending = null;
      _notify();
    }
  }

  Future<void> _load() async {
    try {
      final cache = _cacheFile = await _resolveCacheFile();
      _snapshot = await _read(cache);
    } on Exception {
      // Network results are still usable when device storage is unavailable.
    }
    _notify();
  }

  Future<void> _collect(DateTime at) async {
    final fetched = await _fetch(at);
    if (_disposed || fetched == null) return;
    final next = fetched.preferTo(_snapshot);
    if (identical(next, _snapshot)) return;
    _snapshot = next;

    final file = _cacheFile;
    if (file == null) return;
    try {
      final saved = await _write(file, next);
      if (!_disposed) _snapshot = saved;
    } on FileSystemException {
      // Keep the validated snapshot in memory if the cache cannot be written.
    }
  }

  Future<MainlandBreadthSnapshot?> _read(File file) async {
    try {
      return MainlandBreadthSnapshot.fromJson(
        jsonDecode(await file.readAsString()),
        _clock(),
      );
    } on Exception {
      return null;
    }
  }

  Future<MainlandBreadthSnapshot> _write(
    File file,
    MainlandBreadthSnapshot next,
  ) async {
    await file.parent.create(recursive: true);
    final lock = await File('${file.path}.lock').open(mode: FileMode.append);
    final staged = File('${file.path}.$pid.tmp');
    try {
      await lock.lock(FileLock.blockingExclusive);
      final saved = await _read(file);
      final preferred = next.preferTo(saved);
      if (identical(preferred, saved)) return preferred;
      try {
        await staged.writeAsString(jsonEncode(preferred.toJson()), flush: true);
        await staged.rename(file.path);
      } finally {
        if (await staged.exists()) await staged.delete();
      }
      return preferred;
    } finally {
      await lock.close();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _workspace.removeListener(_checkForNewClose);
    super.dispose();
  }
}

Future<File> _marketCacheFile() async {
  final directory = await getApplicationSupportDirectory();
  return File('${directory.path}/market/mainland-breadth.json');
}
