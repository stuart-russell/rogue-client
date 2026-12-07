import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rogue/state/favourites.dart';
import 'package:rogue/state/recents.dart';
import 'package:rogue/state/watch_progress.dart';

Favourite _favourite(int id, String name) => Favourite(
  type: FavouriteType.vod,
  id: id,
  name: name,
  addedAt: DateTime.fromMillisecondsSinceEpoch(1000),
);

RecentItem _recent(int id) => RecentItem(
  type: RecentType.vod,
  id: id,
  name: 'Film $id',
  openedAt: DateTime.fromMillisecondsSinceEpoch(1000),
);

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rogue_scope_');
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test('favourites are separate per panel account', () async {
    final store = FavouritesStore(dir);
    await store.bind('https://panel|alice');
    await store.toggle(_favourite(1, 'Alice film'));
    expect(store.contains(FavouriteType.vod, 1), isTrue);

    await store.bind('https://panel|bob');
    expect(store.isEmpty, isTrue);
    await store.toggle(_favourite(2, 'Bob film'));

    await store.bind('https://panel|alice');
    expect(store.of(FavouriteType.vod).single.name, 'Alice film');

    await store.bind('https://panel|bob');
    expect(store.of(FavouriteType.vod).single.name, 'Bob film');
  });

  test(
    'legacy favourites file is migrated to the first bound account',
    () async {
      final legacy = File(
        '${dir.path}${Platform.pathSeparator}favourites.json',
      );
      await legacy.writeAsString(
        jsonEncode({'vod:9': _favourite(9, 'Legacy film').toJson()}),
      );

      final store = FavouritesStore(dir);
      await store.bind('https://panel|alice');

      expect(store.contains(FavouriteType.vod, 9), isTrue);
      expect(await legacy.exists(), isFalse);
    },
  );

  test('watch progress is separate per account', () async {
    final store = WatchProgress(dir);
    await store.bind('https://panel|alice');
    store.record('vod:1', const Duration(minutes: 5), const Duration(hours: 1));
    await store.flush();
    await store.clear('vod:1');

    await store.bind('https://panel|bob');
    expect(store.entryFor('vod:1'), isNull);
    store.record('vod:2', const Duration(minutes: 3), const Duration(hours: 1));
    await store.flush();

    await store.bind('https://panel|alice');
    expect(store.entryFor('vod:1'), isNull);

    await store.bind('https://panel|bob');
    expect(store.entryFor('vod:2'), isNotNull);
  });

  test('recents are separate per account', () async {
    final store = RecentsStore(dir);
    await store.bind('https://panel|alice');
    await store.add(_recent(1));
    await store.clear();

    expect(store.of(RecentType.vod), isEmpty);

    await store.bind('https://panel|bob');
    await store.add(_recent(2));
    expect(store.of(RecentType.vod).single.id, 2);

    await store.bind('https://panel|alice');
    expect(store.of(RecentType.vod), isEmpty);
  });
}
