import '../core/search_text.dart';
import '../data/models.dart';

/// Ordering choices for the Movies and Series grids.
enum CatalogSort {
  newest('Newest'),
  title('A–Z'),
  rating('Top rated');

  const CatalogSort(this.label);

  final String label;
}

/// Movies with a known `added` timestamp first, newest to oldest.
List<VodStream> sortMovies(Iterable<VodStream> movies, CatalogSort sort) {
  final list = movies.toList();
  list.sort((a, b) {
    switch (sort) {
      case CatalogSort.newest:
        final byDate = _compareNewest(a.added, b.added);
        return byDate != 0 ? byDate : _compareTitle(a.name, b.name);
      case CatalogSort.title:
        return _compareTitle(a.name, b.name);
      case CatalogSort.rating:
        return _compareRating(a.rating, b.rating, a.name, b.name);
    }
  });
  return list;
}

/// Shows with a known `last_modified` timestamp first, newest to oldest.
///
/// Panels that omit `last_modified` fall back to the release date so the sort
/// stays useful.
List<SeriesItem> sortSeries(Iterable<SeriesItem> shows, CatalogSort sort) {
  final list = shows.toList();
  switch (sort) {
    case CatalogSort.newest:
      final keyed = [
        for (final show in list)
          (
            show: show,
            at: show.lastModified ?? DateTime.tryParse(show.releaseDate ?? ''),
          ),
      ];
      keyed.sort((a, b) {
        final byDate = _compareNewest(a.at, b.at);
        return byDate != 0 ? byDate : _compareTitle(a.show.name, b.show.name);
      });
      return [for (final entry in keyed) entry.show];
    case CatalogSort.title:
      list.sort((a, b) => _compareTitle(a.name, b.name));
    case CatalogSort.rating:
      list.sort((a, b) => _compareRating(a.rating, b.rating, a.name, b.name));
  }
  return list;
}

int _compareNewest(DateTime? a, DateTime? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return b.compareTo(a);
}

int _compareTitle(String a, String b) {
  final byKey = searchKey(a).compareTo(searchKey(b));
  return byKey != 0 ? byKey : a.toLowerCase().compareTo(b.toLowerCase());
}

int _compareRating(double? a, double? b, String an, String bn) {
  if (a == null && b == null) return _compareTitle(an, bn);
  if (a == null) return 1;
  if (b == null) return -1;
  final byRating = b.compareTo(a);
  return byRating != 0 ? byRating : _compareTitle(an, bn);
}
