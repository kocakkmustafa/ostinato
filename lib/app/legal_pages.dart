/// The public legal pages. The site serves Turkish without a language in the
/// path and every other app language under its own tag (read on 2026-12-24:
/// all 14 answer in their own language). [languageTag] is a
/// `canonicalLanguageTag`.
Uri termsPageUri(String languageTag) => _legalPage(languageTag, 'terms');

Uri privacyPageUri(String languageTag) =>
    _legalPage(languageTag, 'privacy/motion');

Uri _legalPage(String languageTag, String page) => Uri.parse(
  languageTag == 'tr'
      ? 'https://yulalab.com/$page'
      : 'https://yulalab.com/$languageTag/$page',
);
