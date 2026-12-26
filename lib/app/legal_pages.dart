/// The public pages of the site that the app opens. The site serves Turkish
/// without a language in the path and every other app language under its own
/// tag (read on 2026-12-26: all 14 answer in their own language, on all three
/// pages). [languageTag] is a `canonicalLanguageTag`.
Uri termsPageUri(String languageTag) => _publicPage(languageTag, 'terms');

Uri privacyPageUri(String languageTag) =>
    _publicPage(languageTag, 'privacy/motion');

Uri supportPageUri(String languageTag) => _publicPage(languageTag, 'support');

Uri _publicPage(String languageTag, String page) => Uri.parse(
  languageTag == 'tr'
      ? 'https://yulalab.com/$page'
      : 'https://yulalab.com/$languageTag/$page',
);
