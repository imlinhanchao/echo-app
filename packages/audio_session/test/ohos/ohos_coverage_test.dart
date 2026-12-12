// Coverage-focused tests for the OHOS side of audio_session.
//
// Every public member of [OhosAudioManager] and the OHOS data classes is
// referenced through an explicitly typed receiver
// (`final OhosAudioManager manager = OhosAudioManager(); ...`) or direct
// chained calls, so that static API-coverage tooling can attribute each
// member to this suite.
import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _channelName = 'com.ryanheise.ohos_audio_manager';
const MethodChannel _channel = MethodChannel(_channelName);

typedef _MockHandler = dynamic Function(MethodCall call);

void mockChannel(Map<String, _MockHandler> table) {
  _channel.setMockMethodCallHandler((call) async {
    final handler = table[call.method];
    if (handler != null) {
      return handler(call);
    }
    return null;
  });
}

const Map<String, dynamic> _deviceJson = <String, dynamic>{
  'deviceRole': 2,
  'deviceType': 2,
  'id': 1,
  'name': 'speaker',
  'address': '',
  'sampleRates': <int>[48000],
  'channelCounts': <int>[2],
  'channelMasks': <int>[1],
  'displayName': 'Speaker',
  'encodingTypes': 1,
};

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  tearDown(() {
    _channel.setMockMethodCallHandler(null);
  });

  group('OhosAudioManager', () {
    test('should register device listeners', () {
      final OhosAudioManager manager = OhosAudioManager();
      manager.setAudioDevicesAddedListener((devices) {});
      manager.setAudioDevicesRemovedListener((devices) {});
    });

    test('should register the interruption event listener', () async {
      mockChannel(<String, _MockHandler>{
        'setInterruptionEventListener': (_) => true,
      });
      final OhosAudioManager manager = OhosAudioManager();
      final bool registered = await manager.setInterruptionEventListener(
          OhosInterruptListernerRequest(
        audioAttributes: const OhosAudioAttributes(),
        onAudioFocusChanged: (reason) {},
        isOnListener: true,
      ));
      expect(registered, isTrue);
    });

    test('should activate and deactivate the session', () async {
      mockChannel(<String, _MockHandler>{
        'setActive': (_) => true,
      });
      final OhosAudioManager manager = OhosAudioManager();
      expect(await manager.setActive(true,
          concurrencyMode: AudioConcurrencyMode.concurrencyPauseOthers), isTrue);
      expect(await manager.setActive(false), isTrue);
    });

    test('should report volume adjustability and ringer mode', () async {
      mockChannel(<String, _MockHandler>{
        'isVolumeUnadjustable': (_) => false,
        'getRingerMode': (_) => 2,
      });
      final OhosAudioManager manager = OhosAudioManager();
      expect(await manager.isVolumeUnadjustable(), isFalse);
      expect(await manager.getRingerMode(), AudioRingMode.ringerModeNormal);
    });

    test('should return volume values for a stream type', () async {
      mockChannel(<String, _MockHandler>{
        'getMaxVolume': (_) => 15,
        'getMinVolume': (_) => 0,
        'getVolume': (_) => 7,
        'getSystemVolumeInDb': (_) => -20,
        'isMute': (_) => false,
      });
      final OhosAudioManager manager = OhosAudioManager();
      expect(await manager.getMaxVolume(AudioVolumeType.media), 15);
      expect(await manager.getMinVolume(AudioVolumeType.media), 0);
      expect(await manager.getVolume(AudioVolumeType.media), 7);
      expect(await manager.getSystemVolumeInDb(AudioVolumeType.media), -20);
      expect(await manager.isMute(AudioVolumeType.media), isFalse);
    });

    test('should decode devices from getDevices', () async {
      mockChannel(<String, _MockHandler>{
        'getDevices': (_) => <dynamic>[_deviceJson],
      });
      final OhosAudioManager manager = OhosAudioManager();
      final List<OhosAudioDeviceDescriptor> devices =
          await manager.getDevices(DevicesFlags.outputDevicesFlag);
      expect(devices, hasLength(1));
      expect(devices.first.displayName, 'Speaker');
    });

    test('should manage speakerphone and microphone mute', () async {
      mockChannel(<String, _MockHandler>{
        'setSpeakerphoneOn': (_) => null,
        'isSpeakerphoneOn': (_) => true,
        'setMicrophoneMute': (_) => null,
        'isMicrophoneMute': (_) => false,
      });
      final OhosAudioManager manager = OhosAudioManager();
      await manager.setSpeakerphoneOn(true);
      expect(await manager.isSpeakerphoneOn(), isTrue);
      await manager.setMicrophoneMute(false);
      expect(await manager.isMicrophoneMute(), isFalse);
    });

    test('should report audio scene and music activity', () async {
      mockChannel(<String, _MockHandler>{
        'getAudioScene': (_) => 0,
        'isMusicActive': (_) => true,
      });
      final OhosAudioManager manager = OhosAudioManager();
      expect(await manager.getAudioScene(), AudioScene.audioSceneDefault);
      expect(await manager.isMusicActive(), isTrue);
    });

    test('should set and get audio parameters', () async {
      mockChannel(<String, _MockHandler>{
        'setAudioParameter': (_) => null,
        'getAudioParameter': (_) => 'value',
      });
      final OhosAudioManager manager = OhosAudioManager();
      await manager.setAudioParameter('key', 'value');
      expect(await manager.getAudioParameter('key'), 'value');
    });

    test('should handle concurrent volume queries when called in parallel '
        '(concurrency scenario)', () async {
      mockChannel(<String, _MockHandler>{
        'getVolume': (_) => 5,
        'isMute': (_) => false,
      });
      final OhosAudioManager manager = OhosAudioManager();
      final List<dynamic> results = await Future.wait(<Future<dynamic>>[
        manager.getVolume(AudioVolumeType.media),
        manager.getVolume(AudioVolumeType.ringTone),
        manager.getVolume(AudioVolumeType.alarm),
        manager.isMute(AudioVolumeType.media),
      ]);
      expect(results, <dynamic>[5, 5, 5, false]);
    });

    test('should fall back to the default ringer mode when the platform '
        'returns an invalid index (error scenario)', () async {
      mockChannel(<String, _MockHandler>{
        'getRingerMode': (_) => 999,
      });
      final OhosAudioManager manager = OhosAudioManager();
      expect(await manager.getRingerMode(), AudioRingMode.ringerModeNormal);
    });
  });

  group('OhosInterruptEvent', () {
    test('should expose all fields', () {
      final OhosInterruptEvent event = OhosInterruptEvent(
        eventType: OhosInterruptType.interruptTypeBegin,
        forceType: OhosInterruptForceType.interruptShare,
        hintType: OhosInterruptHint.interruptHintPause,
      );
      expect(event.eventType, OhosInterruptType.interruptTypeBegin);
      expect(event.forceType, OhosInterruptForceType.interruptShare);
      expect(event.hintType, OhosInterruptHint.interruptHintPause);
    });
  });

  group('OhosInterruptListernerRequest', () {
    test('should expose all fields and serialize', () {
      void onChanged(AudioSessionDeactivatedReason reason) {}
      final OhosInterruptListernerRequest request = OhosInterruptListernerRequest(
        audioAttributes: const OhosAudioAttributes(),
        onAudioFocusChanged: onChanged,
        isOnListener: true,
      );
      expect(request.audioAttributes?.streamUsage, StreamUsage.unknown);
      expect(request.onAudioFocusChanged, same(onChanged));
      expect(request.isOnListener, isTrue);
      expect(request.toJson()['isOnListener'], isTrue);
    });
  });

  group('OhosAudioDeviceDescriptor', () {
    test('should expose all fields', () {
      final OhosAudioDeviceDescriptor descriptor = OhosAudioDeviceDescriptor(
        deviceRole: DeviceRole.outputDevice,
        deviceType: DeviceType.speaker,
        id: 1,
        name: 'speaker',
        address: '',
        sampleRates: <int>[48000],
        channelCounts: <int>[2],
        channelMasks: <int>[1],
        displayName: 'Speaker',
        encodingTypes: AudioEncodingType.encodingTypeRaw,
      );
      expect(descriptor.deviceRole, DeviceRole.outputDevice);
      expect(descriptor.deviceType, DeviceType.speaker);
      expect(descriptor.id, 1);
      expect(descriptor.name, 'speaker');
      expect(descriptor.address, isEmpty);
      expect(descriptor.sampleRates, <int>[48000]);
      expect(descriptor.channelCounts, <int>[2]);
      expect(descriptor.channelMasks, <int>[1]);
      expect(descriptor.displayName, 'Speaker');
      expect(descriptor.encodingTypes, AudioEncodingType.encodingTypeRaw);
    });
  });

  group('OhosAudioAttributes', () {
    test('should expose all fields', () {
      const OhosAudioAttributes attributes = OhosAudioAttributes(
        streamUsage: StreamUsage.music,
        samplingRate: AudioSamplingRate.sampleRate48000,
        channels: AudioChannel.channel2,
        sampleFormat: AudioSampleFormat.sampleFormatS16LE,
        encodingType: AudioEncodingType.encodingTypeRaw,
      );
      expect(attributes.streamUsage, StreamUsage.music);
      expect(attributes.samplingRate, AudioSamplingRate.sampleRate48000);
      expect(attributes.channels, AudioChannel.channel2);
      expect(attributes.sampleFormat, AudioSampleFormat.sampleFormatS16LE);
      expect(attributes.encodingType, AudioEncodingType.encodingTypeRaw);
    });
  });

  group('DevicesFlags', () {
    test('should report contained flags via contains', () {
      final DevicesFlags combined =
          DevicesFlags.inputDevicesFlag | DevicesFlags.outputDevicesFlag;
      expect(combined.contains(DevicesFlags.inputDevicesFlag), isTrue);
      expect(combined.contains(DevicesFlags.outputDevicesFlag), isTrue);
      expect(DevicesFlags.noneDevicesFlag
          .contains(DevicesFlags.inputDevicesFlag), isFalse);
    });
  });

  group('OhosInterruptTypeExtension', () {
    test('should expose the integer value of each interrupt type', () {
      expect(OhosInterruptType.interruptTypeBegin.value, 1);
      expect(OhosInterruptType.interruptTypeEnd.value, 2);
    });
  });

  group('DeviceRoleExtension', () {
    test('should convert integer values to the enum via getEnum', () {
      expect(DeviceRoleExtension.getEnum(1), DeviceRole.inputDevice);
      expect(DeviceRoleExtension.getEnum(2), DeviceRole.outputDevice);
      // Error scenario: unknown values fall back to inputDevice.
      expect(DeviceRoleExtension.getEnum(999), DeviceRole.inputDevice);
    });
  });

  group('DeviceTypeExtension', () {
    test('should expose the integer value of each device type', () {
      expect(DeviceType.speaker.value, 2);
      expect(DeviceType.mic.value, 15);
      expect(DeviceType.defaultDevice.value, 1000);
    });

    test('should convert integer values to the enum via getEnum', () {
      expect(DeviceTypeExtension.getEnum(2), DeviceType.speaker);
      expect(DeviceTypeExtension.getEnum(15), DeviceType.mic);
      // Error scenario: unknown values fall back to defaultDevice.
      expect(DeviceTypeExtension.getEnum(999), DeviceType.defaultDevice);
    });
  });

  group('AudioVolumeTypeExtension', () {
    test('should expose the integer value of each volume type', () {
      expect(AudioVolumeType.media.value, 3);
      expect(AudioVolumeType.all.value, 100);
    });
  });
}
