import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/data/services/haptic_service.dart';
import 'package:navastra_app/data/services/tts_service.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';

class FakeTtsAdapter implements TtsEngineAdapter {
  FakeTtsAdapter({Set<String>? availableLocales})
      : availableLocales = availableLocales ?? {'en-IN', 'en-US', 'te-IN'};

  Set<String> availableLocales;
  bool throwMissingPlugin = false;

  final List<String> events = [];
  final List<String> spokenTexts = [];
  final List<double> pitches = [];
  final List<double> rates = [];
  String? currentLanguage;
  int stopCalls = 0;

  @override
  Future<void> awaitSpeakCompletion(bool awaitCompletion) async {
    if (throwMissingPlugin) {
      throw MissingPluginException('No TTS plugin');
    }
    events.add('await:$awaitCompletion');
  }

  @override
  Future<bool> isLanguageAvailable(String locale) async {
    return availableLocales.contains(locale);
  }

  @override
  Future<void> setLanguage(String locale) async {
    currentLanguage = locale;
    events.add('lang:$locale');
  }

  @override
  Future<void> setPitch(double pitch) async {
    pitches.add(pitch);
    events.add('pitch:$pitch');
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    rates.add(rate);
    events.add('rate:$rate');
  }

  @override
  Future<void> setVolume(double volume) async {
    events.add('volume:$volume');
  }

  @override
  Future<void> speak(String text) async {
    spokenTexts.add(text);
    events.add('speak:$text');
  }

  @override
  Future<void> stop() async {
    stopCalls += 1;
    events.add('stop');
  }
}

NavigationResponse _resp(
  NavigationDirection dir, {
  double? distanceM,
}) {
  return NavigationResponse(
    direction: dir,
    instruction: dir.spokenFallback,
    confidence: 0.85,
    obstacles: dir == NavigationDirection.stop
        ? const [
            DetectedObstacle(
              label: 'simulated_obstacle',
              confidence: 0.9,
              distanceM: 1.2,
              position: 'center',
            ),
          ]
        : const [],
    distanceM: distanceM ?? (dir == NavigationDirection.stop ? 1.2 : null),
    engine: 'dummy',
    modelVersion: 'dummy-v1',
    frameReceived: false,
    timestamp: DateTime.utc(2026, 12, 21),
  );
}

void main() {
  group('AppLanguage localized instructions', () {
    test('returns clear English and Telugu phrases including STOP distance', () {
      final stop = _resp(NavigationDirection.stop, distanceM: 1.2);
      expect(
        AppLanguage.english.instructionFor(stop),
        'Stop! Obstacle ahead, 1.2 meters.',
      );
      expect(
        AppLanguage.telugu.instructionFor(stop),
        contains('ఆగండి'),
      );
      expect(
        AppLanguage.telugu.instructionFor(stop),
        contains('1.2'),
      );
      expect(
        AppLanguage.telugu.instructionFor(_resp(NavigationDirection.left)),
        contains('ఎడమవైపు'),
      );
      expect(
        AppLanguage.telugu.instructionFor(_resp(NavigationDirection.right)),
        contains('కుడివైపు'),
      );
      expect(
        AppLanguage.telugu.instructionFor(_resp(NavigationDirection.forward)),
        contains('ముందుకు'),
      );
    });
  });

  group('HapticService multi-pulse patterns', () {
    test('emits distinct tactile patterns per direction and error alert',
        () async {
      final cues = <HapticCue>[];
      final haptics = HapticService(
        delay: (_) async {},
        trigger: (cue) async => cues.add(cue),
      );

      await haptics.playForDirection(NavigationDirection.stop);
      expect(cues, [HapticCue.heavy, HapticCue.heavy, HapticCue.heavy]);

      cues.clear();
      await haptics.playForDirection(NavigationDirection.left);
      expect(cues, [HapticCue.medium, HapticCue.medium]);

      cues.clear();
      await haptics.playForDirection(NavigationDirection.right);
      expect(cues, [HapticCue.medium]);

      cues.clear();
      await haptics.playForDirection(NavigationDirection.forward);
      expect(cues, [HapticCue.light]);

      cues.clear();
      await haptics.playAlert();
      expect(cues, [HapticCue.heavy, HapticCue.heavy]);
    });
  });

  group('TtsService', () {
    test('uses Telugu locale when installed and speaks Telugu', () async {
      final adapter = FakeTtsAdapter(availableLocales: {'en-IN', 'te-IN'});
      final tts = TtsService(adapter: adapter);

      await tts.initialize(language: AppLanguage.telugu, speechRate: 0.48);
      expect(tts.activeLocale, 'te-IN');
      expect(tts.lastWarning, isNull);

      final spoke = await tts.speakNavigation(
        _resp(NavigationDirection.left),
        language: AppLanguage.telugu,
      );
      expect(spoke, isTrue);
      expect(adapter.spokenTexts.single, contains('ఎడమవైపు'));
    });

    test('falls back cleanly to English speech if Telugu voice pack missing',
        () async {
      final adapter = FakeTtsAdapter(availableLocales: {'en-IN'});
      final tts = TtsService(adapter: adapter);

      await tts.initialize(language: AppLanguage.telugu, speechRate: 0.48);
      expect(tts.activeLocale, 'en-IN');
      expect(tts.lastWarning, contains('Telugu voice pack'));

      await tts.speakNavigation(
        _resp(NavigationDirection.right),
        language: AppLanguage.telugu,
      );
      // Must speak readable English fallback, never gibberish Telugu to en-IN voice!
      expect(adapter.spokenTexts.single, 'Please turn right.');
    });

    test('STOP always interrupts immediately with elevated pitch and no cooldown',
        () async {
      var now = DateTime.utc(2026, 12, 21, 10, 0, 0);
      final adapter = FakeTtsAdapter();
      final tts = TtsService(
        adapter: adapter,
        clock: () => now,
        repeatCooldown: const Duration(seconds: 4),
      );

      await tts.initialize(language: AppLanguage.english, speechRate: 0.48);
      final stopsBefore = adapter.stopCalls;

      await tts.speakNavigation(
        _resp(NavigationDirection.stop),
        language: AppLanguage.english,
      );
      now = now.add(const Duration(seconds: 1));
      final secondStop = await tts.speakNavigation(
        _resp(NavigationDirection.stop),
        language: AppLanguage.english,
      );

      expect(secondStop, isTrue);
      expect(adapter.stopCalls, stopsBefore + 2);
      expect(adapter.pitches.last, 1.12);
    });

    test('rate-limits identical non-STOP directions unless forced or cooled down',
        () async {
      var now = DateTime.utc(2026, 12, 21, 10, 0, 0);
      final adapter = FakeTtsAdapter();
      final tts = TtsService(
        adapter: adapter,
        clock: () => now,
        repeatCooldown: const Duration(seconds: 4),
      );

      await tts.initialize(language: AppLanguage.english, speechRate: 0.5);

      expect(
        await tts.speakNavigation(
          _resp(NavigationDirection.forward),
          language: AppLanguage.english,
        ),
        isTrue,
      );

      now = now.add(const Duration(seconds: 2));
      expect(
        await tts.speakNavigation(
          _resp(NavigationDirection.forward),
          language: AppLanguage.english,
        ),
        isFalse,
      );

      // Manual force speaks immediately even within cooldown.
      expect(
        await tts.speakNavigation(
          _resp(NavigationDirection.forward),
          language: AppLanguage.english,
          force: true,
        ),
        isTrue,
      );

      // After cooldown, auto mode speaks again.
      now = now.add(const Duration(seconds: 5));
      expect(
        await tts.speakNavigation(
          _resp(NavigationDirection.forward),
          language: AppLanguage.english,
        ),
        isTrue,
      );

      expect(adapter.spokenTexts, hasLength(3));
    });

    test('repeatLastInstruction replays latest spoken instruction', () async {
      final adapter = FakeTtsAdapter();
      final tts = TtsService(adapter: adapter);

      await tts.initialize(language: AppLanguage.english, speechRate: 0.5);
      expect(await tts.repeatLastInstruction(), isFalse);

      await tts.speakNavigation(
        _resp(NavigationDirection.left),
        language: AppLanguage.english,
      );
      expect(await tts.repeatLastInstruction(), isTrue);
      expect(adapter.spokenTexts, ['Please turn left.', 'Please turn left.']);
    });

    test('MissingPluginException marks TTS unavailable without crashing',
        () async {
      final adapter = FakeTtsAdapter()..throwMissingPlugin = true;
      final tts = TtsService(adapter: adapter);

      await tts.initialize(language: AppLanguage.english, speechRate: 0.5);
      expect(tts.isAvailable, isFalse);
      expect(tts.lastWarning, contains('not available'));
      expect(
        await tts.speakNavigation(
          _resp(NavigationDirection.forward),
          language: AppLanguage.english,
        ),
        isFalse,
      );
      expect(await tts.repeatLastInstruction(), isFalse);
    });

    test('clears activeLocale when no compatible voice pack is installed',
        () async {
      final adapter = FakeTtsAdapter(availableLocales: {'en-IN'});
      final tts = TtsService(adapter: adapter);

      await tts.initialize(language: AppLanguage.english, speechRate: 0.5);
      expect(tts.activeLocale, 'en-IN');

      adapter.availableLocales = <String>{};
      await tts.configureLanguage(AppLanguage.telugu);
      expect(tts.activeLocale, isNull);
      expect(tts.isUsingEnglishFallback, isFalse);
      expect(tts.lastWarning, contains('No compatible voice pack'));
    });
  });
}
