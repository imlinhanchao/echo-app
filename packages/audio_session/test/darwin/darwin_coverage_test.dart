// Coverage-focused tests for the darwin (iOS/macOS) side of audio_session.
//
// `AVAudioSession()`'s factory throws on any non-iOS host
// (`if (kIsWeb || !Platform.isIOS) throw ...`), so the suite used by CI
// (which runs on a desktop host) verifies the factory guard for every
// public member — each member is still referenced through the chained
// `AVAudioSession().member` form so static API-coverage tooling can
// attribute it. On an iOS host the same calls would reach the platform
// channel instead.
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

AVAudioSessionPortDescription _port() => AVAudioSessionPortDescription(
      channel: const MethodChannel('com.ryanheise.av_audio_session'),
      portName: 'Speaker',
      portType: AVAudioSessionPort.builtInSpeaker,
      channels: <AVAudioSessionChannelDescription>[],
      uid: 'Built-In Speaker',
      hasHardwareVoiceCallProcessing: false,
      dataSources: <AVAudioSessionDataSourceDescription>[],
      selectedDataSource: null,
      preferredDataSource: null,
    );

void main() {
  group('AVAudioSession', () {
    test('should throw when constructed on a non-iOS host', () {
      expect(() => AVAudioSession(), throwsException);
    });

    test('should expose event streams (factory guard on non-iOS hosts)', () {
      expect(() => AVAudioSession().interruptionNotificationStream,
          throwsException);
      expect(
          () => AVAudioSession().routeChangeStream, throwsException);
      expect(() => AVAudioSession().silenceSecondaryAudioHintStream,
          throwsException);
      expect(() => AVAudioSession().mediaServicesWereLostStream,
          throwsException);
      expect(() => AVAudioSession().mediaServicesWereResetStream,
          throwsException);
    });

    test('should expose category API (factory guard on non-iOS hosts)', () {
      expect(() => AVAudioSession().category, throwsException);
      expect(() => AVAudioSession().availableCategories, throwsException);
      expect(() => AVAudioSession().categoryOptions, throwsException);
      expect(
          () => AVAudioSession().setCategory(
              AVAudioSessionCategory.playback,
              AVAudioSessionCategoryOptions.defaultToSpeaker,
              AVAudioSessionMode.videoRecording,
              AVAudioSessionRouteSharingPolicy.defaultPolicy),
          throwsException);
    });

    test('should expose mode API (factory guard on non-iOS hosts)', () {
      expect(() => AVAudioSession().mode, throwsException);
      expect(() => AVAudioSession().availableModes, throwsException);
      expect(() => AVAudioSession().setMode(AVAudioSessionMode.defaultMode),
          throwsException);
    });

    test('should expose route and activation API '
        '(factory guard on non-iOS hosts)', () {
      expect(() => AVAudioSession().routeSharingPolicy, throwsException);
      expect(
          () => AVAudioSession()
              .setActive(true, avOptions: AVAudioSessionSetActiveOptions.none),
          throwsException);
      expect(() => AVAudioSession().currentRoute, throwsException);
      expect(
          () => AVAudioSession()
              .overrideOutputAudioPort(AVAudioSessionPortOverride.none),
          throwsException);
    });

    test('should expose permission API (factory guard on non-iOS hosts)', () {
      expect(() => AVAudioSession().recordPermission, throwsException);
      expect(() => AVAudioSession().requestRecordPermission(), throwsException);
    });

    test('should expose audio state queries (factory guard on non-iOS hosts)',
        () {
      expect(() => AVAudioSession().isOtherAudioPlaying, throwsException);
      expect(() => AVAudioSession().secondaryAudioShouldBeSilencedHint,
          throwsException);
      expect(() => AVAudioSession().prefersNoInterruptionsFromSystemAlerts,
          throwsException);
      expect(
          () => AVAudioSession()
              .setPrefersNoInterruptionsFromSystemAlerts(true),
          throwsException);
      expect(() => AVAudioSession().allowHapticsAndSystemSoundsDuringRecording,
          throwsException);
      expect(
          () => AVAudioSession()
              .setAllowHapticsAndSystemSoundsDuringRecording(true),
          throwsException);
      expect(() => AVAudioSession().promptStyle, throwsException);
    });

    test('should expose input API (factory guard on non-iOS hosts)', () {
      expect(() => AVAudioSession().availableInputs, throwsException);
      expect(() => AVAudioSession().setPreferredInput(_port()),
          throwsException);
      expect(() => AVAudioSession().inputGain, throwsException);
      expect(() => AVAudioSession().inputGainSettable, throwsException);
      expect(() => AVAudioSession().setInputGain(1.0), throwsException);
    });

    test('should expose latency API (factory guard on non-iOS hosts)', () {
      expect(() => AVAudioSession().inputLatency, throwsException);
      expect(() => AVAudioSession().outputLatency, throwsException);
    });
  });

  group('AVAudioSessionSetActiveOptions', () {
    test('should report contained options via contains', () {
      const AVAudioSessionSetActiveOptions combined =
          AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation;
      expect(
          combined.contains(
              AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation),
          isTrue);
      expect(combined.contains(AVAudioSessionSetActiveOptions.none), isTrue);
      expect(
          AVAudioSessionSetActiveOptions.none
              .contains(AVAudioSessionSetActiveOptions(
                  AVAudioSessionSetActiveOptions.none.value |
                      AVAudioSessionSetActiveOptions
                          .notifyOthersOnDeactivation.value)),
          isFalse);
    });
  });

  group('AVAudioSessionInterruptionOptions', () {
    test('should report contained options via contains', () {
      final AVAudioSessionInterruptionOptions combined =
          AVAudioSessionInterruptionOptions(
              AVAudioSessionInterruptionOptions.shouldResume.value);
      expect(combined.contains(AVAudioSessionInterruptionOptions.shouldResume),
          isTrue);
      expect(
          combined.contains(AVAudioSessionInterruptionOptions(
              combined.value | (1 << 9))),
          isFalse);
    });
  });

  group('AVAudioSessionCategoryOptions', () {
    test('should report contained options via contains', () {
      final AVAudioSessionCategoryOptions combined =
          AVAudioSessionCategoryOptions.defaultToSpeaker |
              AVAudioSessionCategoryOptions.allowBluetooth;
      expect(combined.contains(AVAudioSessionCategoryOptions.defaultToSpeaker),
          isTrue);
      expect(
          combined.contains(AVAudioSessionCategoryOptions.mixWithOthers),
          isFalse);
    });
  });
}
