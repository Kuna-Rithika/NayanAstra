import 'package:navastra_app/core/constants/app_language.dart';

/// Supported hands-free voice commands in English and Telugu.
enum VoiceCommand {
  startNavigation,
  stopNavigation,
  pauseNavigation,
  resumeNavigation,
  repeatInstruction,
  nextDirection,
  whereAmI,
  distanceToDestination,
  changeDestination,
  switchToEnglish,
  switchToTelugu,
  openSettings,
  help,
  unknown;

  /// Parses raw Speech-to-Text output into a deterministic [VoiceCommand].
  ///
  /// Safety rule: `stopNavigation` is checked BEFORE `startNavigation` so
  /// phrases like "don't start, stop" always stop guidance immediately.
  static VoiceCommand parse(String rawTranscript) {
    final normalized = rawTranscript
        .toLowerCase()
        .replaceAll(RegExp(r'[’‘]'), "'")
        .replaceAll(RegExp(r'[.,!?;"“”]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (normalized.isEmpty) {
      return VoiceCommand.unknown;
    }

    if (_matchesStop(normalized)) {
      return VoiceCommand.stopNavigation;
    }
    if (_matchesAny(normalized, _pausePhrases)) {
      return VoiceCommand.pauseNavigation;
    }
    if (_matchesAny(normalized, _resumePhrases)) {
      return VoiceCommand.resumeNavigation;
    }
    if (_matchesAny(normalized, _changeDestinationPhrases)) {
      return VoiceCommand.changeDestination;
    }
    if (_matchesAny(normalized, _distancePhrases)) {
      return VoiceCommand.distanceToDestination;
    }
    if (_matchesAny(normalized, _startPhrases)) {
      return VoiceCommand.startNavigation;
    }
    if (_matchesAny(normalized, _repeatPhrases)) {
      return VoiceCommand.repeatInstruction;
    }
    if (_matchesAny(normalized, _nextPhrases)) {
      return VoiceCommand.nextDirection;
    }
    if (_matchesAny(normalized, _whereAmIPhrases)) {
      return VoiceCommand.whereAmI;
    }
    if (_matchesAny(normalized, _teluguPhrases)) {
      return VoiceCommand.switchToTelugu;
    }
    if (_matchesAny(normalized, _englishPhrases)) {
      return VoiceCommand.switchToEnglish;
    }
    if (_matchesAny(normalized, _settingsPhrases)) {
      return VoiceCommand.openSettings;
    }
    if (_matchesAny(normalized, _helpPhrases)) {
      return VoiceCommand.help;
    }
    return VoiceCommand.unknown;
  }

  /// Human-readable short summary shown under the Voice Command button.
  String get label => switch (this) {
        VoiceCommand.startNavigation => 'Start Navigation',
        VoiceCommand.stopNavigation => 'Stop Guidance',
        VoiceCommand.pauseNavigation => 'Pause Guidance',
        VoiceCommand.resumeNavigation => 'Resume Guidance',
        VoiceCommand.repeatInstruction => 'Repeat Instruction',
        VoiceCommand.nextDirection => 'Next Direction',
        VoiceCommand.whereAmI => 'Where Am I',
        VoiceCommand.distanceToDestination => 'Distance Remaining',
        VoiceCommand.changeDestination => 'Change Destination',
        VoiceCommand.switchToEnglish => 'Switch to English',
        VoiceCommand.switchToTelugu => 'Switch to Telugu',
        VoiceCommand.openSettings => 'Open Settings',
        VoiceCommand.help => 'Voice Help',
        VoiceCommand.unknown => 'Unrecognized Command',
      };

  /// Spoken confirmation/response in the active [language].
  String spokenFeedback(AppLanguage language) {
    if (language == AppLanguage.telugu) {
      return switch (this) {
        VoiceCommand.startNavigation => 'మార్గదర్శకత్వం ప్రారంభమవుతోంది.',
        VoiceCommand.stopNavigation => 'మార్గదర్శకత్వం ఆపివేయబడింది.',
        VoiceCommand.pauseNavigation => 'మార్గదర్శకత్వం తాత్కాలికంగా ఆపబడింది.',
        VoiceCommand.resumeNavigation => 'మార్గదర్శకత్వం మళ్ళీ ప్రారంభమవుతోంది.',
        VoiceCommand.repeatInstruction => 'మళ్ళీ చెబుతున్నాను.',
        VoiceCommand.nextDirection => 'తదుపరి దిశను తనిఖీ చేస్తున్నాను.',
        VoiceCommand.whereAmI =>
          'జీపీఎస్ స్థానం ఇంకా అందుబాటులో లేదు. లొకేషన్ అనుమతిని తనిఖీ చేయండి.',
        VoiceCommand.distanceToDestination =>
          'ప్రస్తుతం ఎలాంటి గమ్యం ఎంచుకోలేదు.',
        VoiceCommand.changeDestination => 'మీరు ఎక్కడికి వెళ్లాలనుకుంటున్నారు?',
        VoiceCommand.switchToEnglish => 'Switching language to English.',
        VoiceCommand.switchToTelugu => 'భాష తెలుగుకు మార్చబడింది.',
        VoiceCommand.openSettings => 'సెట్టింగ్స్ తెరుస్తున్నాను.',
        VoiceCommand.help =>
          'మీరు ఆపు, విరామం, కొనసాగించు, మళ్ళీ చెప్పు, నేను ఎక్కడ ఉన్నాను, ఎంత దూరం, గమ్యం మార్చు, ఇంగ్లీష్, లేదా తెలుగు అని చెప్పవచ్చు.',
        VoiceCommand.unknown =>
          'క్షమించండి, అర్థం కాలేదు. ఆపు, విరామం, మళ్ళీ చెప్పు, నేను ఎక్కడ ఉన్నాను లేదా సహాయం అని చెప్పండి.',
      };
    }

    return switch (this) {
      VoiceCommand.startNavigation => 'Starting navigation guidance.',
      VoiceCommand.stopNavigation => 'Navigation guidance stopped.',
      VoiceCommand.pauseNavigation => 'Navigation paused. Say resume to continue.',
      VoiceCommand.resumeNavigation => 'Resuming navigation guidance.',
      VoiceCommand.repeatInstruction => 'Repeating last instruction.',
      VoiceCommand.nextDirection => 'Checking next direction.',
      VoiceCommand.whereAmI =>
        'GPS location is not available yet. Enable location permission and GPS.',
      VoiceCommand.distanceToDestination =>
        'No destination is currently selected.',
      VoiceCommand.changeDestination => 'Where would you like to go instead?',
      VoiceCommand.switchToEnglish => 'Language switched to English.',
      VoiceCommand.switchToTelugu => 'భాష తెలుగుకు మార్చబడింది.',
      VoiceCommand.openSettings => 'Opening settings.',
      VoiceCommand.help =>
        'You can say stop, pause, resume, repeat, where am I, how far is my destination, change destination, Telugu, or English.',
      VoiceCommand.unknown =>
        'Sorry, I did not catch that. Say stop, pause, resume, repeat, where am I, or help.',
    };
  }

  static final RegExp _asciiOnlyPattern = RegExp(r"^[a-z0-9\s']+$");
  static final RegExp _nonCommandStopContext =
      RegExp(r'\b(bus|train|metro|rest|next|last|pit)\s+stop\b');

  static bool _matchesStop(String text) {
    // Avoid treating phrases like "where is the bus stop" as a stop command.
    final explicitStop = _matchesAny(text, _explicitStopPhrases);
    if (explicitStop) {
      return true;
    }
    if (_nonCommandStopContext.hasMatch(text)) {
      final withoutContext = text.replaceAll(_nonCommandStopContext, ' ').trim();
      return _matchesAny(withoutContext, _stopPhrases);
    }
    return _matchesAny(text, _stopPhrases);
  }

  static bool _matchesAny(String text, List<String> phrases) {
    for (final phrase in phrases) {
      if (text == phrase) {
        return true;
      }
      if (_asciiOnlyPattern.hasMatch(phrase)) {
        final pattern = RegExp(r'\b' + RegExp.escape(phrase) + r'\b');
        if (pattern.hasMatch(text)) {
          return true;
        }
      } else if (text.contains(phrase)) {
        return true;
      }
    }
    return false;
  }

  static const List<String> _explicitStopPhrases = [
    'stop navigation',
    'stop guidance',
    'stop walking',
  ];

  static const List<String> _stopPhrases = [
    'stop',
    'cancel',
    'halt',
    'ఆపివేయండి',
    'ఆపండి',
    'ఆగండి',
    'ఆపు',
    'ఆగు',
  ];

  static const List<String> _pausePhrases = [
    'pause navigation',
    'pause guidance',
    'pause',
    'hold on',
    'విరామం',
    'తాత్కాలికంగా ఆపు',
  ];

  static const List<String> _resumePhrases = [
    'resume navigation',
    'resume guidance',
    'continue navigation',
    'resume',
    'కొనసాగించు',
    'మళ్ళీ ప్రారంభించు',
  ];

  static const List<String> _changeDestinationPhrases = [
    'change destination',
    'new destination',
    'different place',
    'go somewhere else',
    'గమ్యం మార్చు',
    'కొత్త గమ్యం',
  ];

  static const List<String> _distancePhrases = [
    'how far is my destination',
    'how far is the destination',
    'how far left',
    'how far',
    'distance remaining',
    'distance left',
    'ఎంత దూరం',
    'ఇంకా ఎంత దూరం',
  ];

  static const List<String> _startPhrases = [
    'start navigation',
    'start guidance',
    'begin navigation',
    'start',
    'begin',
    'navigate',
    'ప్రారంభించండి',
    'ప్రారంభించు',
    'మొదలుపెట్టు',
    'నడువు',
  ];

  static const List<String> _repeatPhrases = [
    'repeat instruction',
    'say again',
    'repeat that',
    'repeat',
    'again',
    'మళ్ళీ చెప్పు',
    'మళ్లీ చెప్పు',
    'మళ్ళీ',
    'మళ్లీ',
    'పునరావృతం',
  ];

  static const List<String> _nextPhrases = [
    'next direction',
    'whats ahead',
    "what's ahead",
    'check ahead',
    'next step',
    'next',
    'తదుపరి దిశ',
    'తదుపరి',
    'ముందు ఏముంది',
  ];

  static const List<String> _whereAmIPhrases = [
    'where am i',
    'my location',
    'current location',
    'location',
    'address',
    'నేను ఎక్కడ ఉన్నాను',
    'ఎక్కడ ఉన్నాను',
    'నా స్థానం',
    'స్థానం',
    'లొకేషన్',
  ];

  static const List<String> _teluguPhrases = [
    'switch to telugu',
    'speak telugu',
    'telugu',
    'తెలుగు',
  ];

  static const List<String> _englishPhrases = [
    'switch to english',
    'speak english',
    'english',
    'ఇంగ్లీష్',
    'ఆంగ్లం',
  ];

  static const List<String> _settingsPhrases = [
    'open settings',
    'settings',
    'సెట్టింగ్స్',
  ];

  static const List<String> _helpPhrases = [
    'what can i say',
    'voice commands',
    'commands',
    'help',
    'సహాయం',
  ];
}
