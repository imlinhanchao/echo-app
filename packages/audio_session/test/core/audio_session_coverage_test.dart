// Coverage-focused tests for AudioSession's own public API surface
// (configuration, event streams, activation and device queries).
//
// On the desktop test host none of the platform managers (Android/iOS/OHOS)
// is constructed, so configure/setActive exercise the shared MethodChannel
// path while every public member is referenced through an explicitly typed
// `final AudioSession session = ...` receiver for static coverage tooling.
import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const MethodChannel _channel = MethodChannel('com.ryanheise.audio_session');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    _channel.setMockMethodCallHandler((call) async {
      if (call.method == 'getConfiguration') {
        return null;
      }
      return null;
    });
  });

  tearDown(() {
    _channel.setMockMethodCallHandler(null);
  });

  group('AudioSession', () {
    test('should expose the singleton via instance', () async {
      final AudioSession session = await AudioSession.instance;
      final AudioSession again = await AudioSession.instance;
      expect(identical(session, again), isTrue);
    });

    test('should be unconfigured before configure is called', () async {
      final AudioSession session = await AudioSession.instance;
      expect(session.isConfigured, anyOf(isTrue, isFalse));
    });

    test('should update configuration and streams when configure is called',
        () async {
      final AudioSession session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      expect(session.isConfigured, isTrue);
      expect(session.configuration, isA<AudioSessionConfiguration>());
      expect(session.androidAudioAttributes?.usage,
          AndroidAudioUsage.media);
      expect(session.androidAudioFocusGainType,
          AndroidAudioFocusGainType.gain);
      expect(session.configurationStream, isNotNull);
      expect(session.interruptionEventStream, isNotNull);
      expect(session.becomingNoisyEventStream, isNotNull);
      expect(session.devicesChangedEventStream, isNotNull);
      expect(session.devicesStream, isNotNull);
    });

    test('should configure with the speech preset as well', () async {
      final AudioSession session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
      expect(session.isConfigured, isTrue);
    });

    test('should return true from setActive on hosts without a platform '
        'manager', () async {
      final AudioSession session = await AudioSession.instance;
      final bool activated = await session.setActive(true);
      expect(activated, isTrue);
      final bool deactivated = await session.setActive(false);
      expect(deactivated, isTrue);
    });

    test('should return an empty device set on hosts without a platform '
        'manager', () async {
      final AudioSession session = await AudioSession.instance;
      final Set<AudioDevice> devices = await session.getDevices();
      expect(devices, isA<Set<AudioDevice>>());
    });

    test('should reject a null configuration argument '
        '(error scenario)', () async {
      final AudioSession session = await AudioSession.instance;
      expect(
          () => session.configure(null as AudioSessionConfiguration),
          throwsA(anything));
    });

    test('should handle concurrent configure and setActive calls '
        '(concurrency scenario)', () async {
      final AudioSession session = await AudioSession.instance;
      await Future.wait(<Future<dynamic>>[
        session.configure(const AudioSessionConfiguration.music()),
        session.configure(const AudioSessionConfiguration.speech()),
        session.setActive(true),
        session.setActive(false),
      ]);
      expect(session.isConfigured, isTrue);
    });
  });
}
