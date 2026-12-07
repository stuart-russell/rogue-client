import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'account_scope.dart';

enum FavouriteType { live, vod, series }

class Favourite {
  const Favourite({
    required this.type,
    required this.id,
    required this.name,
    required this.addedAt,
    this.image,
    this.categoryId,
    this.containerExtension,
  });

  final FavouriteType type;
  final int id;
  final String name;
  final String? image;
  final int? categoryId;
  final String? containerExtension;
  final DateTime addedAt;

  String get key => '${type.name}:$id';

  Map<String, dynamic> toJson() => {
    't': type.name,
    'i': id,
    'n': name,
    if (image != null) 'm': image,
    if (categoryId != null) 'c': categoryId,
    if (containerExtension != null) 'e': containerExtension,
    'a': addedAt.millisecondsSinceEpoch,
  };

  static Favourite? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = FavouriteType.values
        .where((t) => t.name == raw['t'])
        .firstOrNull;
    if (type == null) return null;
    final id = (raw['i'] as num?)?.toInt();
    final name = raw['n']?.toString();
    if (id == null || name == null || name.isEmpty) return null;
    return Favourite(
      type: type,
      id: id,
      name: name,
      image: raw['m']?.toString(),
      categoryId: (raw['c'] as num?)?.toInt(),
      containerExtension: raw['e']?.toString(),
      addedAt: DateTime.fromMillisecondsSinceEpoch(
        (raw['a'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

/// Persisted favourites (channels, films, series), scoped to one panel account.
class FavouritesStore extends ChangeNotifier {
  FavouritesStore([this._directory]);

  final Map<String, Favourite> _items = {};
  final Directory? _directory;
  File? _file;
  String? _scope;
  bool _loaded = false;

  bool get loaded => _loaded;
  bool get isEmpty => _items.isEmpty;
  int get length => _items.length;

  /// Backwards-compatible unscoped load. Production code uses [bind].
  Future<void> load() async {
    try {
      final dir = await _directoryPath();
      _file = File('${dir.path}${Platform.pathSeparator}favourites.json');
      if (await _file!.exists()) await _read(_file!);
    } catch (_) {
      // Favourites are best-effort; never block startup.
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  /// Loads the favourites belonging to [scope]. Passing null clears the store.
  Future<void> bind(String? scope) async {
    if (_scope == scope) return;
    _scope = scope;
    _items.clear();
    _file = null;
    _loaded = false;

    if (scope == null || scope.isEmpty) {
      _loaded = true;
      notifyListeners();
      return;
    }

    try {
      final dir = await _directoryPath();
      final file = File(
        '${dir.path}${Platform.pathSeparator}favourites_${scopeHash(scope)}.json',
      );
      final legacy = File(
        '${dir.path}${Platform.pathSeparator}favourites.json',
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

  bool contains(FavouriteType type, int id) =>
      _items.containsKey('${type.name}:$id');

  List<Favourite> of(FavouriteType type) {
    final list = _items.values.where((f) => f.type == type).toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    return list;
  }

  Future<void> toggle(Favourite favourite) async {
    if (_items.remove(favourite.key) == null) {
      _items[favourite.key] = favourite;
    }
    notifyListeners();
    await _save();
  }

  Future<void> remove(String key) async {
    if (_items.remove(key) == null) return;
    notifyListeners();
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
      final favourite = Favourite.fromJson(entry.value);
      if (favourite != null) _items[favourite.key] = favourite;
    }
  }

  Future<void> _save() async {
    final file = _file;
    if (file == null) return;
    try {
      await file.writeAsString(
        jsonEncode({
          for (final entry in _items.entries) entry.key: entry.value.toJson(),
        }),
        flush: true,
      );
    } catch (_) {
      // Keep the in-memory state.
    }
  }
}
