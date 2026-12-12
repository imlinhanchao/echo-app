import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OhosInterruptForceType', () {
    test('should expose exactly two members in declared order when enumerated',
        () {
      expect(OhosInterruptForceType.values.length, 2);
      expect(OhosInterruptForceType.values, [
        OhosInterruptForceType.interruptForce,
        OhosInterruptForceType.interruptShare,
      ]);
    });

    test('should resolve each member by name when referenced individually', () {
      expect(OhosInterruptForceType.interruptForce.index, 0);
      expect(OhosInterruptForceType.interruptShare.index, 1);
    });

    test('should be identity-equal when comparing the same member', () {
      for (final v in OhosInterruptForceType.values) {
        expect(v, same(v));
        expect(v == v, isTrue);
      }
    });
  });

  group('InterruptMode', () {
    test('should expose exactly two members in declared order when enumerated',
        () {
      expect(InterruptMode.values.length, 2);
      expect(InterruptMode.values, [
        InterruptMode.shareMode,
        InterruptMode.indepentMode,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(InterruptMode.shareMode.index, 0);
      expect(InterruptMode.indepentMode.index, 1);
    });
  });

  group('OhosInterruptHint', () {
    test('should expose exactly six members in declared order when enumerated',
        () {
      expect(OhosInterruptHint.values.length, 6);
      expect(OhosInterruptHint.values, [
        OhosInterruptHint.interruptHintNone,
        OhosInterruptHint.interruptHintResume,
        OhosInterruptHint.interruptHintPause,
        OhosInterruptHint.interruptHintStop,
        OhosInterruptHint.interruptHintDuck,
        OhosInterruptHint.interruptHintUnduck,
      ]);
    });

    test('should assign sequential indices 0..5 when members referenced', () {
      expect(OhosInterruptHint.interruptHintNone.index, 0);
      expect(OhosInterruptHint.interruptHintResume.index, 1);
      expect(OhosInterruptHint.interruptHintPause.index, 2);
      expect(OhosInterruptHint.interruptHintStop.index, 3);
      expect(OhosInterruptHint.interruptHintDuck.index, 4);
      expect(OhosInterruptHint.interruptHintUnduck.index, 5);
    });
  });

  group('AudioRingMode', () {
    test('should expose exactly three members in declared order when enumerated',
        () {
      expect(AudioRingMode.values.length, 3);
      expect(AudioRingMode.values, [
        AudioRingMode.ringerModeSilent,
        AudioRingMode.ringerModeVibrate,
        AudioRingMode.ringerModeNormal,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AudioRingMode.ringerModeSilent.index, 0);
      expect(AudioRingMode.ringerModeVibrate.index, 1);
      expect(AudioRingMode.ringerModeNormal.index, 2);
    });
  });

  group('AudioScene', () {
    test('should expose exactly four members in declared order when enumerated',
        () {
      expect(AudioScene.values.length, 4);
      expect(AudioScene.values, [
        AudioScene.audioSceneDefault,
        AudioScene.audioSceneRinging,
        AudioScene.audioScenePhoneCall,
        AudioScene.audioSceneVoiceChat,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AudioScene.audioSceneDefault.index, 0);
      expect(AudioScene.audioSceneRinging.index, 1);
      expect(AudioScene.audioScenePhoneCall.index, 2);
      expect(AudioScene.audioSceneVoiceChat.index, 3);
    });
  });

  group('AudioSessionDeactivatedReason', () {
    test('should expose exactly two members in declared order when enumerated',
        () {
      expect(AudioSessionDeactivatedReason.values.length, 2);
      expect(AudioSessionDeactivatedReason.values, [
        AudioSessionDeactivatedReason.deactivatedLowerPriority,
        AudioSessionDeactivatedReason.deactivatedTimeout,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AudioSessionDeactivatedReason.deactivatedLowerPriority.index, 0);
      expect(AudioSessionDeactivatedReason.deactivatedTimeout.index, 1);
    });
  });

  group('DeviceRole', () {
    test('should expose exactly two members in declared order when enumerated',
        () {
      expect(DeviceRole.values.length, 2);
      expect(DeviceRole.values,
          [DeviceRole.inputDevice, DeviceRole.outputDevice]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(DeviceRole.inputDevice.index, 0);
      expect(DeviceRole.outputDevice.index, 1);
    });

    test('should return inputDevice when DeviceRoleExtension.getEnum(1)',
        () {
      expect(DeviceRoleExtension.getEnum(1), DeviceRole.inputDevice);
    });

    test('should return outputDevice when DeviceRoleExtension.getEnum(2)', () {
      expect(DeviceRoleExtension.getEnum(2), DeviceRole.outputDevice);
    });

    test(
        'should fall back to inputDevice when DeviceRoleExtension.getEnum receives an unknown value',
        () {
      expect(DeviceRoleExtension.getEnum(999), DeviceRole.inputDevice);
      expect(DeviceRoleExtension.getEnum(0), DeviceRole.inputDevice);
      expect(DeviceRoleExtension.getEnum(-1), DeviceRole.inputDevice);
    });
  });

  group('DeviceType', () {
    test('should expose exactly ten members in declared order when enumerated',
        () {
      expect(DeviceType.values.length, 10);
      expect(DeviceType.values, [
        DeviceType.invalid,
        DeviceType.earpiece,
        DeviceType.speaker,
        DeviceType.wiredHeadset,
        DeviceType.wiredHeadphones,
        DeviceType.bluetoothSco,
        DeviceType.bluetoothA2dp,
        DeviceType.mic,
        DeviceType.usbHeadset,
        DeviceType.defaultDevice,
      ]);
    });

    test('should map each member to its native value via the value getter', () {
      final expected = <DeviceType, int>{
        DeviceType.invalid: 0,
        DeviceType.earpiece: 1,
        DeviceType.speaker: 2,
        DeviceType.wiredHeadset: 3,
        DeviceType.wiredHeadphones: 4,
        DeviceType.bluetoothSco: 7,
        DeviceType.bluetoothA2dp: 8,
        DeviceType.mic: 15,
        DeviceType.usbHeadset: 22,
        DeviceType.defaultDevice: 1000,
      };
      for (final type in DeviceType.values) {
        expect(type.value, expected[type]);
      }
    });

    test(
        'should round-trip via DeviceTypeExtension.getEnum(type.value) for every member',
        () {
      for (final type in DeviceType.values) {
        expect(DeviceTypeExtension.getEnum(type.value), type);
      }
    });

    test(
        'should map boundary value 0 to invalid when DeviceTypeExtension.getEnum(0)',
        () {
      expect(DeviceTypeExtension.getEnum(0), DeviceType.invalid);
    });

    test(
        'should fall back to defaultDevice when DeviceTypeExtension.getEnum receives an out-of-range value',
        () {
      expect(DeviceTypeExtension.getEnum(99999), DeviceType.defaultDevice);
      expect(DeviceTypeExtension.getEnum(-1), DeviceType.defaultDevice);
      expect(DeviceTypeExtension.getEnum(5), DeviceType.defaultDevice);
      expect(DeviceTypeExtension.getEnum(6), DeviceType.defaultDevice);
    });
  });

  group('AudioVolumeType', () {
    test('should expose exactly eight members in declared order when enumerated',
        () {
      expect(AudioVolumeType.values.length, 8);
      expect(AudioVolumeType.values, [
        AudioVolumeType.voiceCall,
        AudioVolumeType.ringTone,
        AudioVolumeType.media,
        AudioVolumeType.alarm,
        AudioVolumeType.accessibility,
        AudioVolumeType.voiceAssistant,
        AudioVolumeType.ultraSonic,
        AudioVolumeType.all,
      ]);
    });

    test('should map each member to its native value via the value getter', () {
      final expected = <AudioVolumeType, int>{
        AudioVolumeType.voiceCall: 0,
        AudioVolumeType.ringTone: 2,
        AudioVolumeType.media: 3,
        AudioVolumeType.alarm: 4,
        AudioVolumeType.accessibility: 5,
        AudioVolumeType.voiceAssistant: 9,
        AudioVolumeType.ultraSonic: 10,
        AudioVolumeType.all: 100,
      };
      for (final type in AudioVolumeType.values) {
        expect(type.value, expected[type]);
      }
    });

    test(
        'should produce non-negative value for every AudioVolumeType member',
        () {
      for (final type in AudioVolumeType.values) {
        expect(type.value, greaterThanOrEqualTo(0));
      }
    });

    test('should map boundary value 0 to voiceCall (first member)', () {
      expect(AudioVolumeType.voiceCall.value, 0);
      expect(AudioVolumeType.values.first, AudioVolumeType.voiceCall);
    });
  });

  group('AudioConcurrencyMode', () {
    test('should expose exactly four members in declared order when enumerated',
        () {
      expect(AudioConcurrencyMode.values.length, 4);
      expect(AudioConcurrencyMode.values, [
        AudioConcurrencyMode.concurrencyDefault,
        AudioConcurrencyMode.concurrencyMixWithOthers,
        AudioConcurrencyMode.concurrencyDuckOthers,
        AudioConcurrencyMode.concurrencyPauseOthers,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AudioConcurrencyMode.concurrencyDefault.index, 0);
      expect(AudioConcurrencyMode.concurrencyMixWithOthers.index, 1);
      expect(AudioConcurrencyMode.concurrencyDuckOthers.index, 2);
      expect(AudioConcurrencyMode.concurrencyPauseOthers.index, 3);
    });
  });
}
