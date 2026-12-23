/// Natural-language destination, confirmation, and selection parsers for
/// English and Telugu voice-first navigation.
class ParsedDestination {
  const ParsedDestination({
    required this.query,
    this.savedAlias,
    this.isNearest = false,
  });

  /// Cleaned place name to search via geocoding (or human alias label).
  final String query;

  /// Optional saved place key (`'home'` or `'college'`).
  final String? savedAlias;

  /// True when the user asked for "nearest ..." (e.g., nearest hospital).
  final bool isNearest;

  bool get isValid => query.trim().length >= 2 || savedAlias != null;
}

class DestinationParser {
  const DestinationParser._();

  static final RegExp _punctuation = RegExp(r'[.,!?;"“”]+');
  static final RegExp _apostrophes = RegExp(r'[’‘]');
  static final RegExp _spaces = RegExp(r'\s+');

  /// Extracts a destination from natural English or Telugu speech.
  ///
  /// Returns `null` when the utterance is empty, too ambiguous, or only filler
  /// words so the assistant can politely ask the user to repeat.
  static ParsedDestination? extractDestination(String rawTranscript) {
    final cleaned = _normalize(rawTranscript);
    if (cleaned.isEmpty) {
      return null;
    }

    // Ignore pure stop/cancel/confirmation words as destination names.
    if (_isNonDestinationPhrase(cleaned)) {
      return null;
    }

    // Saved-place aliases (checked before generic geocoding).
    if (_homePatterns.any((p) => p.hasMatch(cleaned))) {
      return const ParsedDestination(query: 'home', savedAlias: 'home');
    }
    if (_collegePatterns.any((p) => p.hasMatch(cleaned))) {
      return const ParsedDestination(query: 'college', savedAlias: 'college');
    }

    var candidate = cleaned;
    var isNearest = false;

    if (candidate.contains('nearest ') || candidate.contains('closest ')) {
      isNearest = true;
    }

    // Strip leading English intent prefixes.
    for (final prefix in _englishPrefixes) {
      if (candidate.startsWith(prefix)) {
        candidate = candidate.substring(prefix.length).trim();
        break;
      }
    }

    // Strip leading/trailing Telugu intent phrases.
    candidate = _stripTeluguAffixes(candidate);

    // Strip polite filler articles/words.
    candidate = candidate
        .replaceAll(RegExp(r'^(the|a|an|my|nearest|closest|to|at)\s+'), '')
        .replaceAll(RegExp(r'\s+(please|now|immediately|fast|quickly)$'), '')
        .trim();

    if (candidate.startsWith('nearest ') || candidate.startsWith('closest ')) {
      isNearest = true;
      candidate = candidate
          .replaceFirst(RegExp(r'^(nearest|closest)\s+'), '')
          .trim();
    }

    // Reject single generic filler words.
    if (candidate.length < 2 || _fillerWords.contains(candidate)) {
      return null;
    }

    return ParsedDestination(
      query: _titleCaseIfAscii(candidate),
      isNearest: isNearest,
    );
  }

  /// Parses yes/no confirmation replies in English and Telugu.
  static bool? parseConfirmation(String rawTranscript) {
    final text = _normalize(rawTranscript);
    if (text.isEmpty) {
      return null;
    }
    if (_matchesAny(text, _noWords)) {
      return false;
    }
    if (_matchesAny(text, _yesWords)) {
      return true;
    }
    return null;
  }

  /// Parses a 0-based selection index (`1..maxChoices`) for disambiguation.
  static int? parseSelectionIndex(String rawTranscript, int maxChoices) {
    final text = _normalize(rawTranscript);
    if (text.isEmpty || maxChoices <= 0) {
      return null;
    }
    for (final entry in _ordinalMap.entries) {
      final index = entry.value;
      if (index >= maxChoices) {
        continue;
      }
      if (_matchesAny(text, entry.key)) {
        return index;
      }
    }
    return null;
  }

  static String _normalize(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(_apostrophes, "'")
        .replaceAll(_punctuation, ' ')
        .replaceAll(_spaces, ' ')
        .trim();
  }

  static bool _isNonDestinationPhrase(String text) {
    return _fillerWords.contains(text) ||
        text == 'stop' ||
        text == 'cancel' ||
        text == 'exit' ||
        text == 'help' ||
        text == 'ఆపు' ||
        text == 'ఆగండి' ||
        text == 'కాదు' ||
        text == 'వద్దు' ||
        text == 'అవును';
  }

  static String _stripTeluguAffixes(String input) {
    var result = input;
    for (final prefix in _teluguPrefixes) {
      if (result.startsWith(prefix)) {
        result = result.substring(prefix.length).trim();
      }
    }
    for (final suffix in _teluguSuffixes) {
      if (result.endsWith(suffix)) {
        result = result.substring(0, result.length - suffix.length).trim();
      }
    }
    // Strip common Telugu dative suffixes ("బస్ స్టాండ్‌కు" -> "బస్ స్టాండ్").
    result = result
        .replaceAll(RegExp(r'\u200c?(కు|కి)$'), '')
        .replaceAll(_spaces, ' ')
        .trim();
    return result;
  }

  static bool _matchesAny(String text, List<String> phrases) {
    for (final phrase in phrases) {
      if (text == phrase) {
        return true;
      }
      if (_asciiOnly.hasMatch(phrase)) {
        if (RegExp(r'\b' + RegExp.escape(phrase) + r'\b').hasMatch(text)) {
          return true;
        }
      } else if (text.contains(phrase)) {
        return true;
      }
    }
    return false;
  }

  static String _titleCaseIfAscii(String value) {
    if (!_asciiOnly.hasMatch(value)) {
      return value;
    }
    return value
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static final RegExp _asciiOnly = RegExp(r"^[a-z0-9\s'\-]+$");

  static final List<RegExp> _homePatterns = [
    RegExp(r'\b(go home|take me home|navigate home|back home|my home|home)\b'),
    RegExp(r'(ఇంటికి|నా ఇల్లు|ఇల్లు)'),
  ];

  static final List<RegExp> _collegePatterns = [
    RegExp(r'\b(my college|to college|go to college|college)\b'),
    RegExp(r'(నా కాలేజ్|కాలేజీకి|కాలేజ్)'),
  ];

  static const List<String> _englishPrefixes = [
    'i want to go to ',
    'i want to go ',
    'i would like to go to ',
    'i need to go to ',
    'take me to the ',
    'take me to ',
    'navigate me to the ',
    'navigate me to ',
    'navigate to the ',
    'navigate to ',
    'guide me to the ',
    'guide me to ',
    'directions to the ',
    'directions to ',
    'route to the ',
    'route to ',
    'go to the ',
    'go to ',
    'head to the ',
    'head to ',
    'walk to the ',
    'walk to ',
  ];

  static const List<String> _teluguPrefixes = [
    'నన్ను ',
    'నేను ',
    'దయచేసి నన్ను ',
    'దయచేసి ',
  ];

  static const List<String> _teluguSuffixes = [
    ' తీసుకెళ్ళండి',
    ' తీసుకెళ్ళు',
    ' వెళ్ళాలి',
    ' వెళ్లాలి',
    ' దారి చూపించు',
    ' దారి చూపండి',
  ];

  static const Set<String> _fillerWords = {
    'go',
    'take',
    'me',
    'to',
    'the',
    'please',
    'um',
    'uh',
    'hello',
    'hi',
    'hey',
    'here',
    'there',
    'yes',
    'no',
    'okay',
    'ok',
    'maybe',
    'nothing',
  };

  static const List<String> _yesWords = [
    'yes',
    'yeah',
    'yep',
    'correct',
    'right',
    'confirm',
    'proceed',
    'sure',
    'okay',
    'ok',
    'go ahead',
    'start',
    'అవును',
    'సరే',
    'ఖచ్చితంగా',
    'ముందుకు',
  ];

  static const List<String> _noWords = [
    'no',
    'nope',
    'wrong',
    'cancel',
    'not that',
    'change',
    'repeat',
    'stop',
    'కాదు',
    'వద్దు',
    'తప్పు',
    'రద్దు',
  ];

  static const Map<List<String>, int> _ordinalMap = {
    ['1', 'one', 'first', 'option one', 'number one', 'ఒకటి', 'మొదటి']: 0,
    ['2', 'two', 'second', 'option two', 'number two', 'రెండు', 'రెండవ']: 1,
    ['3', 'three', 'third', 'option three', 'number three', 'మూడు', 'మూడవ']: 2,
    ['4', 'four', 'fourth', 'option four', 'number four', 'నాలుగు']: 3,
    ['5', 'five', 'fifth', 'option five', 'number five', 'ఐదు']: 4,
  };
}
