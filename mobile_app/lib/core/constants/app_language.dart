import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';

/// Supported spoken languages for NavAstra voice output (and Day 4 voice input).
enum AppLanguage {
  english,
  telugu;

  String get storageValue => switch (this) {
        AppLanguage.english => 'en',
        AppLanguage.telugu => 'te',
      };

  String get displayLabel => switch (this) {
        AppLanguage.english => 'English',
        AppLanguage.telugu => 'తెలుగు (Telugu)',
      };

  String get shortLabel => switch (this) {
        AppLanguage.english => 'EN',
        AppLanguage.telugu => 'TE',
      };

  /// Preferred BCP-47 locale candidates tried in order on Android TTS.
  List<String> get ttsLocaleCandidates => switch (this) {
        AppLanguage.english => const ['en-IN', 'en-US', 'en-GB'],
        AppLanguage.telugu => const ['te-IN', 'te'],
      };

  /// Preferred Speech-to-Text locale IDs tried in order (underscore or hyphen).
  List<String> get sttLocaleCandidates => switch (this) {
        AppLanguage.english => const ['en_IN', 'en-IN', 'en_US', 'en-US', 'en_GB'],
        AppLanguage.telugu => const ['te_IN', 'te-IN', 'te'],
      };

  String get testPhrase => switch (this) {
        AppLanguage.english =>
          'NavAstra voice guidance is ready. Please walk safely.',
        AppLanguage.telugu =>
          'నవ్‌అస్త్ర వాయిస్ మార్గదర్శకత్వం సిద్ధంగా ఉంది. దయచేసి జాగ్రత్తగా నడవండి.',
      };

  String get networkErrorPhrase => switch (this) {
        AppLanguage.english =>
          'Cannot reach server. Please check your connection.',
        AppLanguage.telugu =>
          'సర్వర్‌తో కనెక్ట్ కాలేకపోయాము. దయచేసి కనెక్షన్ తనిఖీ చేయండి.',
      };

  String get guidanceStartedPhrase => switch (this) {
        AppLanguage.english => 'Navigation guidance started.',
        AppLanguage.telugu => 'మార్గదర్శకత్వం ప్రారంభమైంది.',
      };

  String get guidanceStoppedPhrase => switch (this) {
        AppLanguage.english => 'Navigation guidance stopped.',
        AppLanguage.telugu => 'మార్గదర్శకత్వం ఆపివేయబడింది.',
      };

  /// Returns the localized spoken message for a navigation response.
  String instructionFor(NavigationResponse response) {
    final direction = response.direction;
    if (this == AppLanguage.english) {
      final base = response.instruction.trim().isNotEmpty
          ? response.instruction.trim()
          : direction.spokenFallback;
      if (direction == NavigationDirection.stop && response.distanceM != null) {
        final dist = response.distanceM!.toStringAsFixed(1);
        return 'Stop! Obstacle ahead, $dist meters.';
      }
      return base;
    }

    // Telugu spoken instructions (used cleanly until backend sends Telugu text).
    return switch (direction) {
      NavigationDirection.forward =>
        'దారి స్పష్టంగా ఉంది. జాగ్రత్తగా ముందుకు వెళ్ళండి.',
      NavigationDirection.left => 'దయచేసి ఎడమవైపు తిరగండి.',
      NavigationDirection.right => 'దయచేసి కుడివైపు తిరగండి.',
      NavigationDirection.stop => response.distanceM != null
          ? 'ఆగండి! ${response.distanceM!.toStringAsFixed(1)} మీటర్ల దూరంలో అడ్డంకి ఉంది.'
          : 'ఆగండి! ముందు అడ్డంకి ఉంది.',
    };
  }

  static AppLanguage fromStorageValue(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'te' || 'telugu' => AppLanguage.telugu,
      _ => AppLanguage.english,
    };
  }
}
