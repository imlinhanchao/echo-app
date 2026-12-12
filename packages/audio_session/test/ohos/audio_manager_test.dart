import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Channel name taken verbatim from lib/src/ohos.dart:
//   static const MethodChannel _channel =
//       MethodChannel('com.ryanheise.ohos_audio_manager');
const String _channelName = 'com.ryanheise.ohos_audio_manager';
const MethodChannel _channel = MethodChannel(_channelName);

// Each mock entry returns the raw value that should come back from the
// platform for the given method name.
typedef _MockHandler = dynamic Function(MethodCall call);

void main() {
  late OhosAudioManager manager;

  void mockChannel(Map<String, _MockHandler> table) {
    _channel.setMockMethodCallHandler((call) async {
      final handler = table[call.method];
      if (handler != null) {
        return handler(call);
      }
      return null;
    });
  }

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The factory registers the native->Dart handler (setMethodCallHandler)
    // on the very first construction; on later tests it returns the singleton.
    manager = OhosAudioManager();
  });

  tearDown(() {
    _channel.setMockMethodCallHandler(null);
  });

  group('OhosAudioManager', () {
    test('should return the same singleton instance when factory called twice',
        () {
      final OhosAudioManager a = OhosAudioManager();
      final OhosAudioManager b = OhosAudioManager();
      expect(identical(a, b), isTrue);
    });

    test('should return true when setActive(true)', () async {
      mockChannel({'setActive': (_) => true});
      final bool result = await manager.setActive(true);
      expect(result, isTrue);
    });

    test('should return false when setActive(false) and platform returns false',
        () async {
      mockChannel({'setActive': (_) => false});
      final bool result = await manager.setActive(false);
      expect(result, isFalse);
    });

    test(
        'should forward active flag and concurrencyMode index when '
        'setActive(false, concurrencyMode) is called', () async {
      List<dynamic>? captured;
      mockChannel({
        'setActive': (call) {
          captured = call.arguments as List<dynamic>;
          return true;
        },
      });
      await manager.setActive(false,
          concurrencyMode: AudioConcurrencyMode.concurrencyMixWithOthers);
      // concurrencyMixWithOthers is the 2nd enum value -> index 1.
      expect(captured, [false, 1]);
    });

    test(
        'should forward null concurrencyMode index when setActive(true) '
        'is called without concurrencyMode', () async {
      List<dynamic>? captured;
      mockChannel({
        'setActive': (call) {
          captured = call.arguments as List<dynamic>;
          return true;
        },
      });
      await manager.setActive(true);
      expect(captured, [true, null]);
    });

    test('should return the platform int when getMaxVolume(media)', () async {
      mockChannel({'getMaxVolume': (_) => 15});
      final int result = await manager.getMaxVolume(AudioVolumeType.media);
      expect(result, 15);
    });

    test(
        'should forward AudioVolumeType.value (not index) when getMaxVolume '
        'is called', () async {
      dynamic captured;
      mockChannel({
        'getMaxVolume': (call) {
          captured = call.arguments;
          return 15;
        },
      });
      await manager.getMaxVolume(AudioVolumeType.media);
      // media.index == 2 -> value == 3 (see AudioVolumeTypeExtension).
      expect(captured, 3);
    });

    test('should return 0 (boundary) when getMinVolume returns 0', () async {
      mockChannel({'getMinVolume': (_) => 0});
      final int result = await manager.getMinVolume(AudioVolumeType.ringTone);
      expect(result, 0);
    });

    test('should return platform int when getVolume(voiceCall)', () async {
      mockChannel({'getVolume': (_) => 5});
      final int result = await manager.getVolume(AudioVolumeType.voiceCall);
      expect(result, 5);
    });

    test(
        'should return negative int (boundary) when getSystemVolumeInDb '
        'returns -1', () async {
      mockChannel({'getSystemVolumeInDb': (_) => -1});
      final int result =
          await manager.getSystemVolumeInDb(AudioVolumeType.media);
      expect(result, -1);
    });

    test('should return true when isMute(media) and platform returns true',
        () async {
      mockChannel({'isMute': (_) => true});
      final bool result = await manager.isMute(AudioVolumeType.media);
      expect(result, isTrue);
    });

    test('should return false when isMute(media) and platform returns false',
        () async {
      mockChannel({'isMute': (_) => false});
      final bool result = await manager.isMute(AudioVolumeType.media);
      expect(result, isFalse);
    });

    test('should return bool when isVolumeUnadjustable', () async {
      mockChannel({'isVolumeUnadjustable': (_) => true});
      final bool result = await manager.isVolumeUnadjustable();
      expect(result, isTrue);
    });

    test(
        'should decode valid index to enum when getRingerMode returns 1 '
        '(ringerModeVibrate)', () async {
      mockChannel({'getRingerMode': (_) => 1});
      final AudioRingMode result = await manager.getRingerMode();
      expect(result, AudioRingMode.ringerModeVibrate);
    });

    test(
        'should fall back to ringerModeNormal when getRingerMode returns an '
        'out-of-range index (boundary)', () async {
      mockChannel({'getRingerMode': (_) => 99});
      final AudioRingMode result = await manager.getRingerMode();
      expect(result, AudioRingMode.ringerModeNormal);
    });

    test(
        'should fall back to ringerModeNormal when getRingerMode returns null '
        '(fallback)', () async {
      mockChannel({'getRingerMode': (_) => null});
      final AudioRingMode result = await manager.getRingerMode();
      expect(result, AudioRingMode.ringerModeNormal);
    });

    test(
        'should decode valid index to enum when getAudioScene returns 2 '
        '(audioScenePhoneCall)', () async {
      mockChannel({'getAudioScene': (_) => 2});
      final AudioScene result = await manager.getAudioScene();
      expect(result, AudioScene.audioScenePhoneCall);
    });

    test(
        'should fall back to audioSceneDefault when getAudioScene returns an '
        'out-of-range index (boundary)', () async {
      mockChannel({'getAudioScene': (_) => 99});
      final AudioScene result = await manager.getAudioScene();
      expect(result, AudioScene.audioSceneDefault);
    });

    test('should return bool when isMusicActive', () async {
      mockChannel({'isMusicActive': (_) => true});
      final bool result = await manager.isMusicActive();
      expect(result, isTrue);
    });

    test(
        'should complete and forward enabled flag when '
        'setSpeakerphoneOn(true)', () async {
      List<dynamic>? captured;
      mockChannel({
        'setSpeakerphoneOn': (call) {
          captured = call.arguments as List<dynamic>;
          return null;
        },
      });
      await manager.setSpeakerphoneOn(true);
      expect(captured, [true]);
    });

    test('should return bool when isSpeakerphoneOn', () async {
      mockChannel({'isSpeakerphoneOn': (_) => true});
      final bool result = await manager.isSpeakerphoneOn();
      expect(result, isTrue);
    });

    test(
        'should complete and forward enabled flag when '
        'setMicrophoneMute(true)', () async {
      List<dynamic>? captured;
      mockChannel({
        'setMicrophoneMute': (call) {
          captured = call.arguments as List<dynamic>;
          return false;
        },
      });
      await manager.setMicrophoneMute(true);
      expect(captured, [true]);
    });

    test('should return bool when isMicrophoneMute', () async {
      mockChannel({'isMicrophoneMute': (_) => false});
      final bool result = await manager.isMicrophoneMute();
      expect(result, isFalse);
    });

    test(
        'should complete and forward key/value pair when setAudioParameter is '
        'called', () async {
      List<dynamic>? captured;
      mockChannel({
        'setAudioParameter': (call) {
          captured = call.arguments as List<dynamic>;
          return null;
        },
      });
      await manager.setAudioParameter('key_p', 'value_v');
      expect(captured, ['key_p', 'value_v']);
    });

    test('should return String when getAudioParameter is called', () async {
      mockChannel({'getAudioParameter': (_) => 'value123'});
      final String result = await manager.getAudioParameter('key');
      expect(result, 'value123');
    });

    test('should forward key inside a list when getAudioParameter is called',
        () async {
      dynamic captured;
      mockChannel({
        'getAudioParameter': (call) {
          captured = call.arguments;
          return 'v';
        },
      });
      await manager.getAudioParameter('mykey');
      expect(captured, ['mykey']);
    });

    test(
        'should decode raw device maps into OhosAudioDeviceDescriptor list '
        'when getDevices returns a single element', () async {
      mockChannel({
        'getDevices': (_) => <Map<String, dynamic>>[
          {
            'deviceRole': 2,
            'deviceType': 2,
            'id': 1,
            'name': 'Speaker',
            'address': 'BOTTOM',
            'sampleRates': <dynamic>[48000, 44100],
            'channelCounts': <dynamic>[2],
            'channelMasks': <dynamic>[1],
            'displayName': 'Built-in Speaker',
          },
        ],
      });
      final List<OhosAudioDeviceDescriptor> devices =
          await manager.getDevices(DevicesFlags.allDevicesFlag);
      expect(devices.length, 1);
      final OhosAudioDeviceDescriptor d = devices[0];
      expect(d.id, 1);
      expect(d.name, 'Speaker');
      expect(d.address, 'BOTTOM');
      expect(d.displayName, 'Built-in Speaker');
      expect(d.deviceRole, DeviceRole.outputDevice);
      expect(d.deviceType, DeviceType.speaker);
      expect(d.sampleRates, [48000, 44100]);
      expect(d.channelCounts, [2]);
      expect(d.channelMasks, [1]);
    });

    test(
        'should forward flags value wrapped in a list when getDevices is '
        'called', () async {
      dynamic captured;
      mockChannel({
        'getDevices': (call) {
          captured = call.arguments;
          return <Map<String, dynamic>>[];
        },
      });
      await manager.getDevices(DevicesFlags.allDevicesFlag);
      expect(captured, [DevicesFlags.allDevicesFlag.value]);
    });

    test('should return empty list when getDevices returns empty (boundary)',
        () async {
      mockChannel({'getDevices': (_) => <Map<String, dynamic>>[]});
      final List<OhosAudioDeviceDescriptor> devices =
          await manager.getDevices(DevicesFlags.noneDevicesFlag);
      expect(devices, isEmpty);
    });

    test('should return bool when setInterruptionEventListener is called',
        () async {
      mockChannel({'setInterruptionEventListener': (_) => true});
      final OhosInterruptListernerRequest request = OhosInterruptListernerRequest(
        isOnListener: true,
        onAudioFocusChanged: (_) {},
      );
      final bool result = await manager.setInterruptionEventListener(request);
      expect(result, isTrue);
    });

    test(
        'should invoke the added-devices listener when the native side fires '
        'onAudioDevicesAdded', () async {
      List<OhosAudioDeviceDescriptor>? received;
      manager.setAudioDevicesAddedListener((devices) {
        received = devices;
      });

      // Simulate native->Dart callback. The constructor installed a handler
      // via setMethodCallHandler; we deliver a platform message to it.
      await ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onAudioDevicesAdded', <dynamic>[
            <Map<String, dynamic>>[
              {
                'deviceRole': 1,
                'deviceType': 15,
                'id': 7,
                'name': 'Mic',
                'address': 'BOTTOM',
                'sampleRates': <dynamic>[48000],
                'channelCounts': <dynamic>[1],
                'channelMasks': <dynamic>[1],
                'displayName': 'Built-in Mic',
              },
            ],
          ]),
        ),
        (ByteData? _) {},
      );

      expect(received, isNotNull);
      expect(received!.length, 1);
      final OhosAudioDeviceDescriptor d = received![0];
      expect(d.id, 7);
      expect(d.name, 'Mic');
      expect(d.displayName, 'Built-in Mic');
      // deviceRole 1 -> inputDevice, deviceType 15 -> mic.
      expect(d.deviceRole, DeviceRole.inputDevice);
      expect(d.deviceType, DeviceType.mic);
    });

    test(
        'should not throw when onAudioDevicesAdded is fired but no '
        'added-listener is registered', () async {
      // No listener set on the shared singleton for "added" in this test.
      await ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onAudioDevicesAdded', <dynamic>[
            <Map<String, dynamic>>[],
          ]),
        ),
        (ByteData? _) {},
      );
      // Reaching here without throwing is the expected behaviour.
    });

    test(
        'should invoke the removed-devices listener when the native side fires '
        'onAudioDevicesRemoved', () async {
      List<OhosAudioDeviceDescriptor>? received;
      manager.setAudioDevicesRemovedListener((devices) {
        received = devices;
      });

      await ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onAudioDevicesRemoved', <dynamic>[
            <Map<String, dynamic>>[
              {
                'deviceRole': 2,
                'deviceType': 8,
                'id': 3,
                'name': 'BT',
                'address': 'AA:BB',
                'sampleRates': <dynamic>[44100],
                'channelCounts': <dynamic>[2],
                'channelMasks': <dynamic>[1],
                'displayName': 'Bluetooth A2DP',
              },
            ],
          ]),
        ),
        (ByteData? _) {},
      );

      expect(received, isNotNull);
      expect(received!.length, 1);
      final OhosAudioDeviceDescriptor d = received![0];
      expect(d.id, 3);
      expect(d.deviceRole, DeviceRole.outputDevice);
      expect(d.deviceType, DeviceType.bluetoothA2dp);
    });

    test(
        'should invoke the focus listener with decoded reason when the native '
        'side fires onAudioInterrupt', () async {
      // Register the focus listener via the public API. This both stores the
      // listener on the manager and invokes the channel method, so mock it.
      mockChannel({'setInterruptionEventListener': (_) => true});
      AudioSessionDeactivatedReason? received;
      await manager.setInterruptionEventListener(OhosInterruptListernerRequest(
        isOnListener: true,
        onAudioFocusChanged: (reason) {
          received = reason;
        },
      ));

      // index 1 -> AudioSessionDeactivatedReason.deactivatedTimeout.
      await ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onAudioInterrupt', <dynamic>[1]),
        ),
        (ByteData? _) {},
      );

      expect(received, AudioSessionDeactivatedReason.deactivatedTimeout);
    });

    test(
        'should fall back to deactivatedLowerPriority when onAudioInterrupt '
        'receives an out-of-range index (boundary)', () async {
      mockChannel({'setInterruptionEventListener': (_) => true});
      AudioSessionDeactivatedReason? received;
      await manager.setInterruptionEventListener(OhosInterruptListernerRequest(
        isOnListener: true,
        onAudioFocusChanged: (reason) {
          received = reason;
        },
      ));

      await ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onAudioInterrupt', <dynamic>[1234]),
        ),
        (ByteData? _) {},
      );

      expect(received, AudioSessionDeactivatedReason.deactivatedLowerPriority);
    });

    test('should complete concurrent setActive calls without deadlock', () async {
      var callCount = 0;
      mockChannel({
        'setActive': (_) {
          callCount++;
          return true;
        },
      });
      final results = await Future.wait<bool>([
        manager.setActive(true),
        manager.setActive(false),
        manager.setActive(true),
      ]);
      expect(results, everyElement(isTrue));
      expect(callCount, 3);
    });

    test('should complete configure-like setActive within a timeout budget', () async {
      mockChannel({'setActive': (_) => true});
      final bool result = await manager
          .setActive(true)
          .timeout(const Duration(seconds: 2));
      expect(result, isTrue);
    });

    test(
        'should deliver deactivatedTimeout when session already deactivated '
        'interrupt fires', () async {
      mockChannel({'setInterruptionEventListener': (_) => true});
      final List<AudioSessionDeactivatedReason> reasons = [];
      await manager.setInterruptionEventListener(OhosInterruptListernerRequest(
        isOnListener: true,
        onAudioFocusChanged: reasons.add,
      ));

      await ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onAudioInterrupt', <dynamic>[1]),
        ),
        (ByteData? _) {},
      );
      await ServicesBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onAudioInterrupt', <dynamic>[0]),
        ),
        (ByteData? _) {},
      );

      expect(reasons, [
        AudioSessionDeactivatedReason.deactivatedTimeout,
        AudioSessionDeactivatedReason.deactivatedLowerPriority,
      ]);
    });

    test(
        'should throw PlatformException when setActive times out waiting for '
        'native response', () async {
      mockChannel({
        'setActive': (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return true;
        },
      });
      await expectLater(
        manager.setActive(true).timeout(const Duration(milliseconds: 1)),
        throwsA(isA<TimeoutException>()),
      );
    });

  });
}
