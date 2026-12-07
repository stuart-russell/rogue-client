import 'language_names.dart';

/// Human-readable label for a subtitle track.
///
/// Preference order: a meaningful track title, the language display name, the
/// raw language code, then a numbered fallback.
String subtitleTrackLabel({
  required String? title,
  required String? language,
  required int index,
}) {
  final cleanTitle = title?.trim() ?? '';
  final code = language?.trim() ?? '';
  final languageName = languageDisplayName(code);

  if (cleanTitle.isNotEmpty) {
    final titleLower = cleanTitle.toLowerCase();
    final titleLanguage = languageDisplayName(cleanTitle);
    final titleIsCode =
        titleLanguage != null &&
        (titleLower == code.toLowerCase() || titleLower.length <= 3);

    if (titleIsCode) {
      return languageName ?? titleLanguage;
    }
    if (languageName != null &&
        titleLower != code.toLowerCase() &&
        !titleLower.contains(languageName.toLowerCase())) {
      return '$cleanTitle · $languageName';
    }
    return cleanTitle;
  }

  if (languageName != null) return languageName;
  if (code.isNotEmpty) return code;
  return 'Track ${index + 1}';
}
