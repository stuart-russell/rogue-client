import 'package:flutter_test/flutter_test.dart';
import 'package:rogue/core/subtitle_labels.dart';

void main() {
  group('subtitleTrackLabel', () {
    test('uses a language name from an ISO code', () {
      expect(
        subtitleTrackLabel(title: null, language: 'eng', index: 0),
        'English',
      );
    });

    test('handles language tags', () {
      expect(
        subtitleTrackLabel(title: null, language: 'en-GB', index: 0),
        'English',
      );
    });

    test('prefers a descriptive track title', () {
      expect(
        subtitleTrackLabel(title: 'English SDH', language: 'eng', index: 0),
        'English SDH',
      );
    });

    test('combines a non-language title with the language', () {
      expect(
        subtitleTrackLabel(title: 'CC1', language: 'eng', index: 0),
        'CC1 · English',
      );
    });

    test('treats a code in the title as the language', () {
      expect(
        subtitleTrackLabel(title: 'eng', language: 'eng', index: 0),
        'English',
      );
    });

    test('falls back to the raw code when unknown', () {
      expect(subtitleTrackLabel(title: null, language: 'xyz', index: 0), 'xyz');
    });

    test('numbers tracks that have no metadata', () {
      expect(
        subtitleTrackLabel(title: null, language: null, index: 1),
        'Track 2',
      );
    });
  });
}
