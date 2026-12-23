import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/voice_command.dart';
import 'package:navastra_app/data/services/permission_service.dart';
import 'package:navastra_app/data/services/stt_service.dart';
import 'package:permission_handler/permission_handler.dart';

class FakePermissionAdapter implements PermissionAdapter {
  FakePermissionAdapter({this.status = PermissionStatus.granted});

  PermissionStatus status;
  bool throwMissingPlugin = false;
  bool openSettingsCalled = false;
  Completer<PermissionStatus>? pendingCompleter;

  @override
  Future<bool> openSettings() async {
    openSettingsCalled = true;
    return true;
  }

  @override
  Future<PermissionStatus> request(Permission permission) async {
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    if (throwMissingPlugin) {
      throw MissingPluginException('No permission plugin');
    }
    return status;
  }
}

class FakeSttAdapter implements SpeechToTextAdapter {
  FakeSttAdapter({
    this.available = true,
    List<String>? locales,
  }) : locales = locales ?? ['en_IN', 'en_US', 'te_IN'];

  bool available;
  bool throwMissingPlugin = false;
  bool throwOnLocales = false;
  List<String> locales;

  String? lastLocaleId;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  void Function(String words, bool isFinal)? _onResult;
  void Function(String status)? _onStatus;
  void Function(String error)? _onError;

  void emitResult(String words, {bool isFinal = true}) {
    _onResult?.call(words, isFinal);
  }

  void emitStatus(String status) {
    _onStatus?.call(status);
  }

  void emitError(String error) {
    _onError?.call(error);
  }

  @override
  Future<List<String>> availableLocaleIds() async {
    if (throwOnLocales) {
      throw PlatformException(code: 'LOCALES_FAILED');
    }
    return locales;
  }

  @override
  Future<void> cancel() async {
    cancelCalls += 1;
  }

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String error) onError,
  }) async {
    _onStatus = onStatus;
    _onError = onError;
    if (throwMissingPlugin) {
      throw MissingPluginException('No STT plugin');
    }
    return available;
  }

  @override
  Future<void> listen({
    required String? localeId,
    required void Function(String words, bool isFinal) onResult,
    required Duration listenFor,
    required Duration pauseFor,
  }) async {
    lastLocaleId = localeId;
    _onResult = onResult;
    listenCalls += 1;
  }

  @override
  Future<void> stop() async {
    stopCalls += 1;
  }
}

void main() {
  group('VoiceCommand.parse (English + Telugu)', () {
    test('parses core English commands', () {
      expect(
        VoiceCommand.parse('Start Navigation!'),
        VoiceCommand.startNavigation,
      );
      expect(VoiceCommand.parse('please stop now'), VoiceCommand.stopNavigation);
      expect(VoiceCommand.parse('repeat that'), VoiceCommand.repeatInstruction);
      expect(VoiceCommand.parse('next direction'), VoiceCommand.nextDirection);
      expect(VoiceCommand.parse('where am I?'), VoiceCommand.whereAmI);
      expect(
        VoiceCommand.parse('switch to Telugu'),
        VoiceCommand.switchToTelugu,
      );
      expect(
        VoiceCommand.parse('speak English'),
        VoiceCommand.switchToEnglish,
      );
      expect(VoiceCommand.parse('open settings'), VoiceCommand.openSettings);
      expect(VoiceCommand.parse('what can I say'), VoiceCommand.help);
      expect(VoiceCommand.parse('banana sandwich'), VoiceCommand.unknown);
      expect(VoiceCommand.parse('   '), VoiceCommand.unknown);
    });

    test('parses Telugu commands', () {
      expect(
        VoiceCommand.parse('ప్రారంభించండి'),
        VoiceCommand.startNavigation,
      );
      expect(VoiceCommand.parse('ఆగండి'), VoiceCommand.stopNavigation);
      expect(VoiceCommand.parse('ఆపు'), VoiceCommand.stopNavigation);
      expect(
        VoiceCommand.parse('మళ్ళీ చెప్పు'),
        VoiceCommand.repeatInstruction,
      );
      expect(VoiceCommand.parse('తదుపరి'), VoiceCommand.nextDirection);
      expect(
        VoiceCommand.parse('నేను ఎక్కడ ఉన్నాను'),
        VoiceCommand.whereAmI,
      );
      expect(VoiceCommand.parse('తెలుగు'), VoiceCommand.switchToTelugu);
      expect(VoiceCommand.parse('ఇంగ్లీష్'), VoiceCommand.switchToEnglish);
      expect(VoiceCommand.parse('సెట్టింగ్స్'), VoiceCommand.openSettings);
      expect(VoiceCommand.parse('సహాయం'), VoiceCommand.help);
    });

    test('safety rule: stop overrides start if both appear', () {
      expect(
        VoiceCommand.parse("don't start, stop"),
        VoiceCommand.stopNavigation,
      );
      expect(
        VoiceCommand.parse('ప్రారంభించు కాదు ఆపు'),
        VoiceCommand.stopNavigation,
      );
    });

    test('avoids substring false positives and normalizes curly apostrophes', () {
      expect(VoiceCommand.parse('that was helpful'), VoiceCommand.unknown);
      expect(VoiceCommand.parse('show context'), VoiceCommand.unknown);
      expect(VoiceCommand.parse('restarting phone'), VoiceCommand.unknown);
      expect(VoiceCommand.parse('already started'), VoiceCommand.unknown);
      expect(
        VoiceCommand.parse('where is the bus stop'),
        VoiceCommand.unknown,
      );
      expect(
        VoiceCommand.parse('what’s ahead'),
        VoiceCommand.nextDirection,
      );
    });
  });

  group('PermissionService', () {
    test('maps granted, denied, permanentlyDenied, and missing plugin', () async {
      final adapter = FakePermissionAdapter(status: PermissionStatus.granted);
      final service = PermissionService(adapter: adapter);

      expect(await service.requestMicrophone(), PermissionOutcome.granted);

      adapter.status = PermissionStatus.denied;
      expect(await service.requestMicrophone(), PermissionOutcome.denied);

      adapter.status = PermissionStatus.permanentlyDenied;
      expect(
        await service.requestMicrophone(),
        PermissionOutcome.permanentlyDenied,
      );
      expect(await service.openSystemSettings(), isTrue);
      expect(adapter.openSettingsCalled, isTrue);

      adapter.throwMissingPlugin = true;
      expect(await service.requestMicrophone(), PermissionOutcome.unavailable);
    });
  });

  group('SttService', () {
    test('selects Telugu locale when available and delivers final result',
        () async {
      final adapter = FakeSttAdapter(locales: ['en_IN', 'te_IN']);
      final stt = SttService(adapter: adapter);

      String? heard;
      bool? isFinalResult;
      final started = await stt.startListening(
        language: AppLanguage.telugu,
        onResult: (words, isFinal) {
          heard = words;
          isFinalResult = isFinal;
        },
      );

      expect(started, isTrue);
      expect(adapter.lastLocaleId, 'te_IN');
      expect(stt.isListening, isTrue);

      adapter.emitResult('ఆగండి', isFinal: true);
      expect(heard, 'ఆగండి');
      expect(isFinalResult, isTrue);
      expect(stt.isListening, isFalse);
    });

    test('falls back to English with warning if Telugu STT pack is missing',
        () async {
      final adapter = FakeSttAdapter(locales: ['en_IN', 'en_US']);
      final stt = SttService(adapter: adapter);

      final started = await stt.startListening(
        language: AppLanguage.telugu,
        onResult: (_, _) {},
      );

      expect(started, isTrue);
      expect(adapter.lastLocaleId, 'en_IN');
      expect(stt.lastWarning, contains('Telugu speech recognition'));
    });

    test('warns when neither requested language nor English STT exists',
        () async {
      final adapter = FakeSttAdapter(locales: ['fr_FR']);
      final stt = SttService(adapter: adapter);

      await stt.startListening(
        language: AppLanguage.telugu,
        onResult: (_, _) {},
      );

      expect(adapter.lastLocaleId, 'fr_FR');
      expect(stt.lastWarning, contains('Neither'));
    });

    test('handles missing plugin and errors gracefully without crashing',
        () async {
      final missing = FakeSttAdapter()..throwMissingPlugin = true;
      final sttMissing = SttService(adapter: missing);
      expect(
        await sttMissing.startListening(
          language: AppLanguage.english,
          onResult: (_, _) {},
        ),
        isFalse,
      );
      expect(sttMissing.lastWarning, contains('not available'));

      final failing = FakeSttAdapter();
      final sttFailing = SttService(adapter: failing);
      String? err;
      await sttFailing.startListening(
        language: AppLanguage.english,
        onResult: (_, _) {},
        onError: (e) => err = e,
      );
      failing.emitError('error_no_match');
      expect(err, contains('No speech detected'));
      expect(sttFailing.isListening, isFalse);
    });

    test('keeps STT available if availableLocaleIds throws', () async {
      final adapter = FakeSttAdapter()..throwOnLocales = true;
      final stt = SttService(adapter: adapter);

      final started = await stt.startListening(
        language: AppLanguage.english,
        onResult: (_, _) {},
      );
      expect(started, isTrue);
      expect(stt.isAvailable, isTrue);
      expect(adapter.lastLocaleId, AppLanguage.english.sttLocaleCandidates.first);
    });
  });
}
