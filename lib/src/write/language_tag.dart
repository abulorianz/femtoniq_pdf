/// The OpenType tag of a language code such as `tr` or `ar-IQ`, or `null` for
/// one that fonts are not known to have rules of their own for.
String? languageTagOf(String? language) =>
    switch (language?.toLowerCase().split(RegExp('[-_]')).first) {
      'ar' => 'ARA ',
      'az' => 'AZE ',
      'ckb' || 'kmr' || 'ku' => 'KUR ',
      'de' => 'DEU ',
      'en' => 'ENG ',
      'fa' => 'FAR ',
      'fr' => 'FRA ',
      'ro' => 'ROM ',
      'tr' => 'TRK ',
      'ur' => 'URD ',
      _ => null,
    };
