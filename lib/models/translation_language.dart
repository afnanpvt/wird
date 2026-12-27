/// Which translation is shown under the Arabic.
///
/// Persisted values are the enum name - do not rename existing entries.
enum TranslationLanguage { english, urdu }

extension TranslationLanguageInfo on TranslationLanguage {
  String get displayName => switch (this) {
        TranslationLanguage.english => 'English',
        TranslationLanguage.urdu => 'Urdu',
      };

  bool get isEnglish => this == TranslationLanguage.english;
}
