import 'package:flutter_test/flutter_test.dart';
import 'package:rescripto/services/language_fidelity.dart';

void main() {
  test(
    'German translation to English is rejected without rejecting German edits',
    () {
      final profile = LanguageFidelity.inspect(
        'hallo, ich komm morgen nicht ins buero weil mein zug ausfaellt, '
        'bin ab 13 uhr online',
      );
      expect(profile.languages, {'de'});
      expect(profile.promptCues.single, contains('Deutsch'));
      expect(
        profile.rejects(
          'Hallo, I will not be in the office tomorrow because my train '
          'was cancelled. I will be online at 13:00.',
        ),
        isTrue,
      );
      expect(
        profile.rejects(
          'Hallo, ich komme morgen nicht ins Büro, weil mein Zug ausfällt, '
          'und ich bin ab 13 Uhr online.',
        ),
        isFalse,
      );
      expect(
        profile.rejects(
          'Hallo, ich komme morgen nicht ins Büro, but I will be online '
          'at 13 Uhr.',
        ),
        isTrue,
      );
    },
  );

  test('French and Spanish stay in their source languages', () {
    final french = LanguageFidelity.inspect(
      'bonjour, je ne peux pas venir demain parce que mon train est annulé, '
      'je serai en ligne à 13 h',
    );
    expect(french.languages, contains('fr'));
    expect(
      french.rejects(
        'Bonjour, je ne peux pas venir demain parce que mon train est '
        'annulé. Je serai en ligne à 13 h.',
      ),
      isFalse,
    );
    expect(
      french.rejects(
        'Hello, I cannot come tomorrow because my train was cancelled. '
        'I will be online at 13 h.',
      ),
      isTrue,
    );

    final spanish = LanguageFidelity.inspect(
      'hola, no puedo ir a la oficina mañana porque cancelaron mi tren, '
      'estaré en línea desde las 13 h',
    );
    expect(spanish.languages, contains('es'));
    expect(
      spanish.rejects(
        'Hola, no puedo ir a la oficina mañana porque cancelaron mi tren. '
        'Estaré en línea desde las 13 h.',
      ),
      isFalse,
    );
  });

  test('mixed language source requires its substantive German passage', () {
    final profile = LanguageFidelity.inspect(
      'Hi Maria, ich bin ab 13 uhr online. See you tomorrow.',
    );
    expect(profile.languages, contains('de'));
    expect(profile.promptCues.first, contains('Keep the language switches'));
    expect(profile.promptCues.first, contains('copy already-correct passages'));
    expect(profile.promptCues, contains(contains('German passages')));
    expect(
      profile.rejects('Hi Maria, I am online at 13:00. See you tomorrow.'),
      isTrue,
    );
    expect(
      profile.rejects('Hi Maria, ich bin ab 13 Uhr online. See you tomorrow.'),
      isFalse,
    );
  });

  test('a short standalone German passage receives the native cue', () {
    final profile = LanguageFidelity.inspect('ich bin ab 13 uhr online');
    expect(profile.languages, {'de'});
    expect(profile.promptCues.single, contains('Deutsch'));
    expect(profile.rejects('Ich bin ab 13 Uhr online.'), isFalse);
  });

  test('mixed passage plan preserves short greetings and separators', () {
    final passages = LanguageFidelity.mixedPassages(
      'Hi Maria, ich bin ab 13 uhr online. See you tomorrow.',
    );
    expect(passages, isNotNull);
    expect(
      passages!.map((part) => part.original).join(),
      'Hi Maria, ich bin ab 13 uhr online. See you tomorrow.',
    );
    expect(passages.map((part) => part.languageCode).toList(), [
      null,
      'de',
      null,
    ]);
    expect(
      passages[1].withRewrite('Ich bin ab 13 Uhr online.'),
      ' ich bin ab 13 Uhr online.',
    );
  });

  test('non-Latin source cannot silently become Latin-script English', () {
    final profile = LanguageFidelity.inspect('明日は休みです。会議は金曜日です。');
    expect(profile.languages, contains('ja'));
    expect(
      profile.rejects('I am off tomorrow. The meeting is Friday.'),
      isTrue,
    );
    expect(profile.rejects('明日は休みです。会議は金曜日です。'), isFalse);
  });

  test('a non-Latin passage survives an English passage beside it', () {
    final profile = LanguageFidelity.inspect(
      'کل رپورٹ بھیج دوں گا، please check it tomorrow.',
    );
    expect(
      profile.rejects('I will send the report tomorrow, please check it.'),
      isTrue,
    );
    expect(
      profile.rejects('کل رپورٹ بھیج دوں گا، please check it tomorrow.'),
      isFalse,
    );
  });

  test('English draft with numbers is not treated as foreign text', () {
    final profile = LanguageFidelity.inspect(
      'Hey sorry I cannot make the meeting on Tuesday at 3pm, can we '
      'move it to Thursday 10am? I will bring the 12 reports from Maria.',
    );
    expect(profile.languages, isNot(contains('de')));
    expect(
      profile.rejects(
        'Sorry, I cannot make the meeting on Tuesday at 3 pm. Could we '
        'move it to Thursday at 10 am? I will bring the 12 reports from Maria.',
      ),
      isFalse,
    );
  });

  group('detailsMayHaveChanged', () {
    const meeting = "Hey sorry I can't make the meeting on Tuesday at 3pm.";

    test('accepts correct rewrites that only change the wording or format', () {
      const rewrites = [
        (meeting, 'I’m sorry, I can’t make the meeting on Tuesday at 3pm.'),
        (meeting, "I'm unable to join the meeting on Tuesday at 3 PM."),
        (meeting, "I won't be at the meeting on Tuesday at 3:00 PM."),
        (meeting, 'I am unavailable for the meeting on Tuesday at 3pm.'),
        (meeting, 'I have to miss the meeting on Tuesday at 3pm.'),
        ('i got 2 questions', 'I have two questions.'),
        ('i got two questions', 'I have 2 questions.'),
        ('it was 10000 dollars', 'It was 10,000 dollars.'),
        ('from 3pm to 5pm please', 'To 5pm from 3pm, please.'),
        (
          'send the report, then call the client',
          '1. Send the report.\n2. Call the client.',
        ),
        ('ab 13 uhr online', 'Ab 13:00 Uhr online.'),
      ];
      for (final (source, output) in rewrites) {
        expect(
          LanguageFidelity.detailsMayHaveChanged(source, output),
          isFalse,
          reason: output,
        );
      }
    });

    test('flags changed, dropped and invented details', () {
      const rewrites = [
        ('ab 13 uhr online', "I'll be online at 1 PM."),
        ('bring the 12 reports', 'Bring the reports.'),
        ('call me tomorrow', 'Call me tomorrow at 9.'),
        ('it was 10000 dollars', 'It was 1,000 dollars.'),
        ('at 3:30 pm', 'At 3 PM.'),
        (meeting, 'Can we move the meeting on Tuesday at 3pm?'),
      ];
      for (final (source, output) in rewrites) {
        expect(
          LanguageFidelity.detailsMayHaveChanged(source, output),
          isTrue,
          reason: output,
        );
      }
    });
  });

  test('changed numbers alone never reject a rewrite', () {
    final profile = LanguageFidelity.inspect(
      'hey can we talk tomorrow at 3pm about the budget',
    );
    expect(profile.rejects('Could we talk tomorrow at 4pm?'), isFalse);
  });

  test('casual English is not mistaken for Dutch or Afrikaans', () {
    const drafts = [
      ("hey i can't make the meeting on tuesday, can we move it",
        "I can't make the meeting on Tuesday. Could we move it?"),
      ('hey can we meet on friday afternoon',
        'Are you free to meet on Friday afternoon?'),
      ('running late, be there in 10', "I'm running late. I'll be there in 10."),
      ('is it ok if i bring a friend on sunday',
        'Would it be okay if I brought a friend on Sunday?'),
    ];
    for (final (draft, rewrite) in drafts) {
      final profile = LanguageFidelity.inspect(draft);
      expect(profile.languages.difference({'en'}), isEmpty, reason: draft);
      expect(profile.rejects(rewrite), isFalse, reason: draft);
    }
  });

  test('Dutch that shares words with English stays Dutch', () {
    final profile = LanguageFidelity.inspect(
      'we moeten in de week na de vakantie even bellen',
    );
    expect(profile.languages, {'nl'});
    expect(
      profile.rejects('We should have a call in the week after the holiday.'),
      isTrue,
    );
  });

  test('Danish and Dutch that borrow English-looking words are not English', () {
    for (final draft in [
      'kan du komme over for at give mig den her',
      'ik had school want het was week 3',
      'ik had school want',
      'we had over week',
    ]) {
      final profile = LanguageFidelity.inspect(draft);
      expect(profile.languages, isNot(contains('en')), reason: draft);
      expect(profile.isEnglish, isFalse, reason: draft);
    }
  });

  test('a translation the user asked for is kept', () {
    const draft = 'hallo, ich komme morgen nicht ins Büro weil mein Zug ausfällt';
    const english =
        'Hello, I will not be in the office tomorrow because my train was '
        'cancelled.';
    LanguageProfile withInstruction(String text) =>
        LanguageFidelity.inspect(draft, instructions: [text]);

    expect(withInstruction('Translate to English').rejects(english), isFalse);
    expect(withInstruction('Translate to English').promptCues, isEmpty);
    expect(withInstruction('Bitte übersetze das').rejects(english), isFalse);
    expect(withInstruction('Do not translate').rejects(english), isTrue);
    expect(withInstruction('Keep it short').rejects(english), isTrue);
  });

  test('short drafts count as English only when that is clear', () {
    for (final draft in [
      'please bring the keys',
      'see you later',
      'on my way now',
      'pls call me back soon',
      'gonna be late sorry',
      'I can’t come today',
    ]) {
      expect(LanguageFidelity.inspect(draft).isEnglish, isTrue, reason: draft);
    }
    for (final draft in [
      'bis morgen',
      'hasta luego amigo',
      'merci beaucoup',
      'kal milte hain',
      'week of weekend',
      'ik kom later',
      'was ist los',
      'see you mañana',
      'see you later دوست',
      '明日は休み',
      'ok',
      '',
    ]) {
      expect(LanguageFidelity.inspect(draft).isEnglish, isFalse, reason: draft);
    }
  });

  test('a short draft to translate keeps the prompt that can translate', () {
    final profile = LanguageFidelity.inspect(
      'see you later',
      instructions: ['Translate to German'],
    );
    expect(profile.isEnglish, isFalse);
  });

  test('ambiguous short text is not assigned a guessed language', () {
    final profile = LanguageFidelity.inspect('Hi Maria');
    expect(profile.languages, isEmpty);
    expect(profile.promptCues, isEmpty);
    expect(profile.rejects('Hi, Maria.'), isFalse);
  });
}
