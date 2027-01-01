import 'package:betto_lang_detector/betto_lang_detector.dart';

/// Conservative offline checks around rewrites from small local models.
///
/// Language detection on a short draft is uncertain. This class only blocks
/// clear language/script drift; an undetermined draft is left to the model.
class LanguageFidelity {
  LanguageFidelity._();

  static final LanguageDetector _detector = LanguageDetector.pureDart();

  /// Detects the languages in [source] and the prompt cues that protect them.
  ///
  /// [instructions] are the tone and custom instructions the user chose. When
  /// they ask for a translation, a change of language is the correct result.
  static LanguageProfile inspect(
    String source, {
    List<String> instructions = const [],
  }) {
    final translationRequested = instructions.any(_asksForTranslation);
    final whole = _languageOf(source);
    final parts = _parts(source);
    final languages = <String>{};
    if (whole != null) languages.add(whole);
    for (final part in parts) {
      final code = _languageOf(part);
      if (code != null) languages.add(code);
    }

    final cues = <String>[];
    if (languages.length == 1) {
      final code = languages.single;
      cues.add(_wholeTextCue(code));
    } else if (languages.length > 1) {
      cues.add(
        'Keep the language switches and passage order. Edit only passages '
        'that need correction; copy already-correct passages unchanged. '
        'Never translate a passage to match its neighbours. Keep time '
        'expressions exactly as written.',
      );
      for (final code in languages) {
        cues.add(_passageCue(code));
      }
    }

    return LanguageProfile(
      source,
      languages,
      translationRequested ? const [] : cues,
      translationRequested: translationRequested,
    );
  }

  static final RegExp _translate = RegExp(
    r'übersetz|\b(?:translat|uebersetz|tradu[iczs])',
    caseSensitive: false,
  );
  static final RegExp _doNotTranslate = RegExp(
    r"\b(?:not|never|without|no|don['’]t)\s+(?:\w+\s+)?translat",
    caseSensitive: false,
  );

  static bool _asksForTranslation(String instruction) =>
      _translate.hasMatch(instruction) &&
      !_doNotTranslate.hasMatch(instruction);

  /// Whether [output] may have changed a number, or dropped that the writer
  /// will miss a meeting.
  ///
  /// This only decides whether to show a warning. Correct rewrites reformat
  /// times, spell out digits and rephrase, so a text comparison is never sure
  /// enough to throw a rewrite away.
  static bool detailsMayHaveChanged(String source, String output) {
    final before = _numbersIn(source);
    final after = _numbersIn(output);
    if (!before.digits.every(after.all.contains) ||
        !after.digits.every(before.all.contains)) {
      return true;
    }
    return _missedMeeting.hasMatch(_plainApostrophes(source)) &&
        RegExp(r'\bmeeting\b', caseSensitive: false).hasMatch(output) &&
        !_absence.hasMatch(_plainApostrophes(output));
  }

  static ({Set<String> digits, Set<String> all}) _numbersIn(String text) {
    final normalized = text
        // List markers a rewrite may add: "1. Send the report".
        .replaceAll(RegExp(r'^\s*\d{1,2}[.)]\s+', multiLine: true), '')
        // 10,000 and 10.000 are 10000.
        .replaceAll(RegExp(r'(?<=\d)[.,](?=\d{3}(?!\d))'), '')
        // 3:00 PM is 3 PM.
        .replaceAll(RegExp(r'(?<=\d):00\b'), '');
    final digits = RegExp(r'\d+')
        .allMatches(normalized)
        .map((m) => m.group(0)!.replaceFirst(RegExp(r'^0+(?=\d)'), ''))
        .toSet();
    final words = RegExp(r'[a-z]+')
        .allMatches(normalized.toLowerCase())
        .map((m) => _numberWords.indexOf(m.group(0)!))
        .where((value) => value >= 0)
        .map((value) => '$value');
    return (digits: digits, all: {...digits, ...words});
  }

  static const _numberWords = [
    'zero', 'one', 'two', 'three', 'four', 'five', 'six', //
    'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve',
  ];

  static String _plainApostrophes(String text) => text.replaceAll('’', "'");

  static final RegExp _missedMeeting = RegExp(
    r"\b(?:(?:can't|cannot|won't|will not|unable to|not able to)\b.{0,35}\b(?:attend|make|join|come to|be at)\b.{0,20}\bmeeting\b|(?:miss|missing)\b.{0,20}\bmeeting\b)",
    caseSensitive: false,
  );

  static final RegExp _absence = RegExp(
    r"n't\b|\b(?:not|cannot|unable|unavailable|miss|missing|absent|conflict|skip)\b",
    caseSensitive: false,
  );

  static String? _languageOf(String text) {
    final script = _detector.dominantScript(text);
    final minimum = script == 'Latn' ? 24 : 8;
    if (text.runes.length < minimum) return null;
    if (script == 'Latn' && _readsAsEnglish(text)) return 'en';
    return switch (_detector.detect(text)) {
      Detected(best: final guess) => guess.code,
      Undetermined() => null,
    };
  }

  /// The n-gram detector often takes short, casual English for Dutch or
  /// Afrikaans. When most words are common English ones, trust those instead.
  ///
  /// At least two must be words the related languages don't share, so that a
  /// Dutch "we ... in ... is" isn't enough by itself.
  static bool _readsAsEnglish(String text) {
    final words = RegExp(r"[^\W\d_]+(?:'[^\W\d_]+)?", unicode: true)
        .allMatches(_plainApostrophes(text.toLowerCase()))
        .map((m) => m.group(0)!)
        .toList();
    final distinct = words
        .where((w) => _englishWords.contains(w) || _contraction.hasMatch(w))
        .length;
    final shared = words.where(_sharedWords.contains).length;
    return distinct >= 2 && (distinct + shared) * 2 >= words.length;
  }

  /// Whether a draft too short for the detector is clearly English.
  ///
  /// Stricter than [_readsAsEnglish], because a few words say little: three
  /// in four must be English words, and none may use accented or non-Latin
  /// letters.
  static bool _isShortEnglish(String text) {
    final plain = _plainApostrophes(text.toLowerCase());
    if (_nonEnglishLetter.hasMatch(plain)) return false;
    final words = RegExp(r"[a-z]+(?:'[a-z]+)?")
        .allMatches(plain)
        .map((m) => m.group(0)!)
        .toList();
    final distinct = words
        .where((w) => _englishWords.contains(w) || _contraction.hasMatch(w))
        .toList();
    final shared = words.where(_sharedWords.contains).length;
    return distinct.toSet().length >= 2 &&
        (distinct.length + shared) * 4 >= words.length * 3;
  }

  static final RegExp _nonEnglishLetter = RegExp(
    r'(?![a-z])\p{L}',
    unicode: true,
  );

  static final RegExp _contraction = RegExp(r"(?:n't|'(?:ll|re|ve|m|d))$");

  static final Set<String> _englishWords =
      ('the and you your yours that this these those there their they '
              'them with from has having would could should shall might must '
              'being were are because about which what when where why how who '
              'whose while after before again always never every each other '
              'another some any many much more most than then very really '
              'just only even still already too yet our ours its his she him '
              'myself yourself himself themselves hey hello thanks thank '
              'please sorry yes yeah okay can cannot do does did done doing '
              'get got getting gave given go going gone went come coming came '
              'make made making take took taking sent sending meet know knew '
              'known think thought wanted need needed like liked look looking '
              'see saw seen say said says tell told ask asked asking let lets '
              'helped work working worked call called calling talk talking '
              'move moved pay paid buy bought bring brought find found check '
              'checked finish finished start started leave leaving left keep '
              'kept try trying tried use used wait waiting change changed '
              'today tomorrow yesterday tonight morning afternoon evening '
              'month months year years day days hour hours minutes monday '
              'tuesday wednesday thursday friday saturday sunday next first '
              'soon late early later now good great nice bad new old big '
              'small right wrong sure free happy able ready busy people '
              'person team house home office money car dinner lunch food '
              'meeting report file email message question questions answer '
              'problem thing things something anything nothing everything '
              'someone anyone everyone one two three four five six seven '
              'eight nine ten not but out up down off into through back here '
              'if to by my it be as')
          .split(' ')
          .toSet();

  /// English words that Dutch, Danish, German, French and others also use.
  ///
  /// They can support a guess of English but never make one.
  static const _sharedWords = {
    'a', 'all', 'also', 'am', 'an', 'at', 'been', 'for', 'give', 'had', //
    'have', 'help', 'her', 'hi', 'i', 'in', 'is', 'last', 'me', 'met',
    'no', 'of', 'ok', 'on', 'or', 'over', 'school', 'send', 'so',
    'time', 'under', 'us', 'want', 'was', 'we', 'week', 'weeks', 'will',
  };

  /// A conservative fallback plan for drafts that switch languages at clear
  /// punctuation boundaries. Undetermined short passages stay verbatim.
  static List<LanguagePassage>? mixedPassages(String source) {
    if (inspect(source).languages.length < 2) return null;
    final passages = <LanguagePassage>[];
    var cursor = 0;
    for (final match in RegExp(
      r'[^,.!?;:\n،؛。！？]+[,.!?;:\n،؛。！？]*',
    ).allMatches(source)) {
      if (match.start > cursor) {
        passages.add(LanguagePassage(source.substring(cursor, match.start)));
      }
      final original = match.group(0)!;
      passages.add(LanguagePassage(original, _languageOf(original.trim())));
      cursor = match.end;
    }
    if (cursor < source.length) {
      passages.add(LanguagePassage(source.substring(cursor)));
    }
    if (!passages.any((part) => part.languageCode != null)) return null;
    return passages;
  }

  static List<String> _parts(String text) => text
      .split(RegExp(r'[,.!?;:\n،؛。！？]+'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();

  static String _wholeTextCue(String code) => switch (code) {
    'de' =>
      'Schreibe die gesamte Antwort auf Deutsch. Uebersetze nicht ins Englische.',
    'fr' => 'Réécris toute la réponse en français. Ne traduis pas en anglais.',
    'es' => 'Reescribe toda la respuesta en español. No traduzcas al inglés.',
    'ja' => '回答全体を日本語で書いてください。英語に翻訳しないでください。',
    'ur' => 'پورا جواب اردو میں لکھیں۔ انگریزی میں ترجمہ نہ کریں۔',
    _ =>
      // The guess is weak for short text in less common languages, so don't
      // name one: a wrong name asks the model for a translation.
      'Write the entire rewrite in the same language as the draft. Do not translate it.',
  };

  static String _passageCue(String code) => switch (code) {
    'de' =>
      'German passages: Überarbeite nur die deutschen Textteile auf Deutsch.',
    'fr' => 'French passages: Réécris les passages français en français.',
    'es' => 'Spanish passages: Reescribe las partes en español en español.',
    'en' => 'English passages: edit those passages in English.',
    'ja' => 'Japanese passages: 日本語の部分は日本語のまま書き直してください。',
    'ur' => 'Urdu passages: اردو حصوں کو اردو میں ہی دوبارہ لکھیں۔',
    _ =>
      'Keep every other passage in the language it is written in.',
  };
}

class LanguagePassage {
  const LanguagePassage(this.original, [this.languageCode]);

  final String original;
  final String? languageCode;

  String get sourceText => original.trim();

  String withRewrite(String rewritten) {
    final leading = RegExp(r'^\s*').stringMatch(original) ?? '';
    final trailing = RegExp(r'\s*$').stringMatch(original) ?? '';
    var replacement = rewritten.trim();
    // A standalone model capitalizes a clause that originally followed a
    // comma. Keep its original lower-case start on reconstruction.
    if (RegExp(r'^[a-z]').hasMatch(sourceText) &&
        RegExp(r'^[A-Z]').hasMatch(replacement)) {
      replacement = replacement[0].toLowerCase() + replacement.substring(1);
    }
    return '$leading$replacement$trailing';
  }
}

class LanguageProfile {
  const LanguageProfile(
    this.source,
    this.languages,
    this.promptCues, {
    this.translationRequested = false,
  });

  final String source;
  final Set<String> languages;
  final List<String> promptCues;

  /// The user asked for another language, so [rejects] has nothing to guard.
  final bool translationRequested;

  /// Whether the whole draft is English, so the compact English prompt fits.
  ///
  /// Also true for short drafts that [languages] leaves undetermined. That
  /// only picks the prompt; [rejects] still treats them as undetermined.
  bool get isEnglish => languages.isEmpty
      ? !translationRequested && LanguageFidelity._isShortEnglish(source)
      : languages.length == 1 && languages.single == 'en';

  /// Rejects a clear translation to English or a change of writing script.
  /// Keeps the source visible for the user to retry with another model.
  ///
  /// Numbers are not checked here; see [LanguageFidelity.detailsMayHaveChanged].
  bool rejects(String output) {
    if (translationRequested) return false;

    final sourceScripts = <String>{};
    for (final part in LanguageFidelity._parts(source)) {
      final script = LanguageFidelity._detector.dominantScript(part);
      if (script != null && script != 'Latn') sourceScripts.add(script);
    }
    if (sourceScripts.isNotEmpty) {
      final outputScripts = <String>{};
      for (final part in LanguageFidelity._parts(output)) {
        final script = LanguageFidelity._detector.dominantScript(part);
        if (script != null && script != 'Latn') outputScripts.add(script);
      }
      if (!outputScripts.containsAll(sourceScripts)) return true;
    }

    if (!languages.any((code) => code != 'en')) return false;
    final outputLanguages = <String>{};
    final wholeOutput = LanguageFidelity._languageOf(output);
    if (wholeOutput != null) outputLanguages.add(wholeOutput);
    for (final part in LanguageFidelity._parts(output)) {
      final code = LanguageFidelity._languageOf(part);
      if (code != null) outputLanguages.add(code);
    }
    if (languages.length == 1 &&
        languages.single != 'en' &&
        _hasClearEnglishSyntax(output) &&
        !_hasClearEnglishSyntax(source)) {
      return true;
    }
    // Compare only when the output is unambiguously English. Other pairs of
    // related languages are too easy for a short-text detector to confuse.
    if (!outputLanguages.contains('en') ||
        outputLanguages.length != 1 ||
        !_hasClearEnglishSyntax(output)) {
      return false;
    }
    return languages.any((code) => code != 'en');
  }

  // N-gram detection can call a short German clause English because words
  // such as "online" occur in both. Require several unmistakable English
  // function words before discarding a Latin-script rewrite.
  static bool _hasClearEnglishSyntax(String text) {
    final markers = RegExp(
      r'\b(?:i|but|be|at|the|because|will|would|could|should|have|has|can|cannot|am|is|are|was|were|you|your|we|our|they|their|this|that|with|from|tomorrow)\b',
      caseSensitive: false,
    ).allMatches(text);
    return markers.length >= 2;
  }
}
