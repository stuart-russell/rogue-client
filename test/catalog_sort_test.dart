import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rogue/data/models.dart';
import 'package:rogue/theme.dart';
import 'package:rogue/ui/catalog_sort.dart';
import 'package:rogue/ui/catalog_widgets.dart';

VodStream _movie(int id, String name, {DateTime? added, double? rating}) =>
    VodStream(streamId: id, name: name, added: added, rating: rating);

SeriesItem _show(
  int id,
  String name, {
  DateTime? modified,
  String? released,
  double? rating,
}) => SeriesItem(
  seriesId: id,
  name: name,
  lastModified: modified,
  releaseDate: released,
  rating: rating,
);

List<String> _movieNames(List<VodStream> movies) => [
  for (final movie in movies) movie.name,
];

List<String> _showNames(List<SeriesItem> shows) => [
  for (final show in shows) show.name,
];

void main() {
  group('sortMovies', () {
    test('newest puts the latest added date first and undated last', () {
      final movies = [
        _movie(1, 'Old', added: DateTime(2020)),
        _movie(2, 'No date'),
        _movie(3, 'Newest', added: DateTime(2026)),
        _movie(4, 'Middle', added: DateTime(2023)),
      ];

      expect(_movieNames(sortMovies(movies, CatalogSort.newest)), [
        'Newest',
        'Middle',
        'Old',
        'No date',
      ]);
    });

    test('newest breaks date ties alphabetically', () {
      final added = DateTime(2026);
      final movies = [
        _movie(1, 'Zulu', added: added),
        _movie(2, 'Alpha', added: added),
      ];

      expect(_movieNames(sortMovies(movies, CatalogSort.newest)), [
        'Alpha',
        'Zulu',
      ]);
    });

    test('A-Z ignores case and punctuation', () {
      final movies = [
        _movie(1, 'The Matrix'),
        _movie(2, 'alien'),
        _movie(3, 'S.W.A.T.'),
      ];

      expect(_movieNames(sortMovies(movies, CatalogSort.title)), [
        'alien',
        'S.W.A.T.',
        'The Matrix',
      ]);
    });

    test('rating sorts high to low and puts unrated last', () {
      final movies = [
        _movie(1, 'Unrated'),
        _movie(2, 'Good', rating: 3.2),
        _movie(3, 'Great', rating: 4.8),
        _movie(4, 'Also good', rating: 3.2),
      ];

      expect(_movieNames(sortMovies(movies, CatalogSort.rating)), [
        'Great',
        'Also good',
        'Good',
        'Unrated',
      ]);
    });
  });

  group('sortSeries', () {
    test('newest uses last-modified and falls back to release date', () {
      final shows = [
        _show(1, 'No dates'),
        _show(2, 'Older release', released: '2018-01-01'),
        _show(3, 'Recently modified', modified: DateTime(2026)),
        _show(4, 'Newer release', released: '2024-06-01'),
      ];

      expect(_showNames(sortSeries(shows, CatalogSort.newest)), [
        'Recently modified',
        'Newer release',
        'Older release',
        'No dates',
      ]);
    });

    test('A-Z and rating work for series', () {
      final shows = [
        _show(1, 'Zulu', rating: 2),
        _show(2, 'Alpha', rating: 4),
        _show(3, 'Mike', rating: 3),
      ];

      expect(_showNames(sortSeries(shows, CatalogSort.title)), [
        'Alpha',
        'Mike',
        'Zulu',
      ]);
      expect(_showNames(sortSeries(shows, CatalogSort.rating)), [
        'Alpha',
        'Mike',
        'Zulu',
      ]);
    });
  });

  testWidgets('sort button opens its menu and reports the choice', (
    tester,
  ) async {
    CatalogSort? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: SortMenuButton(
              value: CatalogSort.newest,
              onChanged: (value) => picked = value,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Newest'), findsOneWidget);
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();

    expect(find.text('A–Z'), findsOneWidget);
    expect(find.text('Top rated'), findsOneWidget);

    await tester.tap(find.text('A–Z'));
    await tester.pumpAndSettle();
    expect(picked, CatalogSort.title);
  });
}
