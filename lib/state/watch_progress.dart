import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'account_scope.dart';

/// How far through one movie or episode the user got.
class WatchEntry {
  const WatchEntry({
    required this.position,
    required this.duration,
    required this.updatedAt,
    required this.completed,
  });

  final Duration position;
  final Duration duration;
  final DateTime updatedAt;
  final bool completed;

  double get fraction {
    if (duration.inMilliseconds <= 0) return 0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  Duration get remaining {
    final left = duration - position;
    return left.isNegative ? Duration.zero : left;
  }

  Map<String, dynamic> toJson() => {
    'p': position.inSeconds,
    'd': duration.inSeconds,
    'u': updatedAt.millisecondsSinceEpoch,
    'c': completed,
  };

  factory WatchEntry.fromJson(Map<String, dynamic> json) => WatchEntry(
    position: Duration(seconds: (json['p'] as num?)?.toInt() ?? 0),
    duration: Duration(seconds: (json['d'] as num?)?.toInt() ?? 0),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(
      (json['u'] as num?)?.toInt() ?? 0,
    ),
    completed: json['c'] == true,
  );
}

/// Persisted watch positions, keyed by `vod:<id>` / `ep:<id>` and scoped to a
/// panel account.
class WatchProgress extends ChangeNotifier {
  WatchProgress([this._directory]);

  final Map<String, WatchEntry> _entries = {};
  final Directory? _directory;
  File? _file;
  String? _scope;
  Timer? _saveTimer;
  bool _dirty = false;
  bool _loaded = false;

  bool get loaded => _loaded;

  /// Backwards-compatible unscoped load. Production code uses [bind].
  Future<void> load() async {
    try {
      final dir = await _directoryPath();
      _file = File('${dir.path}${Platform.pathSeparator}watch_progress.json');
      if (await _file!.exists()) await _read(_file!);
    } catch (_) {
      // Progress is best-effort; never block startup on it.
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  /// Loads progress for [scope]. Passing null flushes and clears the store.
  Future<void> bind(String? scope) async {
    if (_scope == scope) return;
    await flush();
    _scope = scope;
    _entries.clear();
    _file = null;
    _dirty = false;
    _loaded = false;

    if (scope == null || scope.isEmpty) {
      _loaded = true;
      notifyListeners();
      return;
    }

    try {
      final dir = await _directoryPath();
      final file = File(
        '${dir.path}${Platform.pathSeparator}watch_progress_${scopeHash(scope)}.json',
      );
      final legacy = File(
        '${dir.path}${Platform.pathSeparator}watch_progress.json',
      );
      if (!await file.exists() && await legacy.exists()) {
        await legacy.rename(file.path);
      }
      _file = file;
      if (await file.exists()) await _read(file);
    } catch (_) {
      // Keep the empty state; the next mutation recreates the file.
    }
    _loaded = true;
    notifyListeners();
  }

  Future<Directory> _directoryPath() async {
    if (_directory != null) return _directory;
    return getApplicationSupportDirectory();
  }

  WatchEntry? entryFor(String? id) => id == null ? null : _entries[id];

  /// How many of [ids] are finished — used for season progress badges.
  int completedCount(Iterable<String> ids) =>
      ids.where((id) => _entries[id]?.completed ?? false).length;

  void record(
    String id,
    Duration position,
    Duration duration, {
    Duration completionSlack = const Duration(seconds: 20),
  }) {
    if (duration.inSeconds <= 0) return;
    final clamped = position > duration ? duration : position;
    // Never let the slack swallow a short item (e.g. a 40 s clip with 30 s slack).
    final slack = completionSlack > duration ~/ 2
        ? duration ~/ 2
        : completionSlack;
    final completed = clamped >= duration - slack;
    _entries[id] = WatchEntry(
      position: completed ? duration : clamped,
      duration: duration,
      updatedAt: DateTime.now(),
      completed: completed,
    );
    _dirty = true;
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _save);
  }

  Future<void> clear(String id) async {
    if (_entries.remove(id) == null) return;
    _dirty = true;
    notifyListeners();
    await _save();
  }

  /// Flags an item as finished without playing it. Used by the "Mark as
  /// watched" context-menu action; [duration] is reused when known so the
  /// remaining-time UI stays sensible.
  void markWatched(String id, {Duration? duration}) {
    final total = duration ?? _entries[id]?.duration ?? Duration.zero;
    _entries[id] = WatchEntry(
      position: total,
      duration: total,
      updatedAt: DateTime.now(),
      completed: true,
    );
    _dirty = true;
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _save);
  }

  /// Flags a whole season (or any batch) watched in one notification.
  void markWatchedAll(Iterable<String> ids) {
    var changed = false;
    for (final id in ids) {
      final total = _entries[id]?.duration ?? Duration.zero;
      _entries[id] = WatchEntry(
        position: total,
        duration: total,
        updatedAt: DateTime.now(),
        completed: true,
      );
      changed = true;
    }
    if (!changed) return;
    _dirty = true;
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _save);
  }

  /// Removes a batch of entries (e.g. "mark season as unwatched").
  Future<void> clearAll(Iterable<String> ids) async {
    var changed = false;
    for (final id in ids) {
      if (_entries.remove(id) != null) changed = true;
    }
    if (!changed) return;
    _dirty = true;
    notifyListeners();
    await _save();
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    await _save();
  }

  Future<void> _read(File file) async {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) return;
    // A previous build wrapped the map in
    // {v: 2, items: ...}. Read that shape too, but ignore its tombstones.
    final items = decoded['v'] is num ? decoded['items'] : decoded;
    if (items is! Map) return;
    for (final entry in items.entries) {
      final value = entry.value;
      if (value is Map) {
        _entries[entry.key.toString()] = WatchEntry.fromJson(
          value.cast<String, dynamic>(),
        );
      }
    }
  }

  Future<void> _save() async {
    final file = _file;
    if (!_dirty || file == null) return;
    try {
      await file.writeAsString(
        jsonEncode({
          for (final entry in _entries.entries) entry.key: entry.value.toJson(),
        }),
        flush: true,
      );
      _dirty = false;
    } catch (_) {
      // Keep the in-memory state; retry on the next record.
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    super.dispose();
  }
}
