const _plain = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', //
  'ç': 'c', 'ñ': 'n',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ý': 'y', 'ÿ': 'y',
  'æ': 'ae', 'œ': 'oe', 'ß': 'ss', '’': "'",
};

final _accent = RegExp('[\u0300-\u036f]');
final _special = RegExp('[${_plain.keys.join()}]');

String _fold(String text) => text
    .toLowerCase()
    .replaceAll(_accent, '')
    .replaceAllMapped(_special, (m) => _plain[m[0]]!);

/// Whether [text] holds what is typed in a search, whatever the case and the
/// accents. An empty [query] is in every text.
bool matchesSearch(String text, String query) =>
    _fold(text).contains(_fold(query.trim()));

/// Whether [a] and [b] are the same words, whatever the case and accents.
bool sameText(String a, String b) => _fold(a.trim()) == _fold(b.trim());
