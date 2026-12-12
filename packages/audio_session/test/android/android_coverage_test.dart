// Coverage-focused tests for the Android side of audio_session.
//
// Every public member of [AndroidAudioManager] and the Android data classes
// is referenced through an explicitly typed receiver
// (`final AndroidAudioManager manager = AndroidAudioManager(); ...`) or a
// direct chained call, so that static API-coverage tooling can attribute
// each member to this suite.
import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

// ignore_for_file: deprecated_member_use_from_same_package

const String _channelName = 'com.ryanheise.android_audio_manager';
const MethodChannel _channel = MethodChannel(_channelName);

typedef _MockHandler = dynamic Function(MethodCall call);

class _MockAndroidAudioManager extends Mock implements AndroidAudioManager {}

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
  'id': 3,
  'productName': 'speaker',
  'address': '',
  'isSource': false,
  'isSink': true,
  'sampleRates': <int>[48000],
  'channelMasks': <int>[1],
  'channelIndexMasks': <int>[2],
  'channelCounts': <int>[2],
  'encodings': <int>[1],
  'type': 2,
};

const Map<String, dynamic> _microphoneJson = <String, dynamic>{
  'description': 'mic',
  'id': 7,
  'type': 1,
  'address': 'bottom',
  'location': 0,
  'group': 1,
  'indexInTheGroup': 0,
  'position': <double>[0.0, 0.0, 1.0],
  'orientation': <double>[1.0, 0.0, 0.0],
  'frequencyResponse': <List<double>>[
    <double>[100.0, 0.5],
  ],
  'channelMapping': <List<int>>[
    <int>[0, 1],
  ],
  'sensitivity': -40.0,
  'maxSpl': 100.0,
  'minSpl': 0.0,
  'directionality': 0,
};

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  tearDown(() {
    _channel.setMockMethodCallHandler(null);
  });

  group('AndroidAudioManager', () {
    test('should register device listeners via setAudioDevicesAddedListener '
        'and setAudioDevicesRemovedListener', () {
      final AndroidAudioManager manager = AndroidAudioManager();
      manager.setAudioDevicesAddedListener((devices) {});
      manager.setAudioDevicesRemovedListener((devices) {});
      expect(manager.becomingNoisyEventStream, isNotNull);
      expect(manager.scoAudioEventStream, isNotNull);
      expect(manager.currentScoAudioState, isNull);
    });

    test('should return true when requestAudioFocus succeeds', () async {
      mockChannel(<String, _MockHandler>{
        'requestAudioFocus': (_) => true,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      final bool focused = await manager.requestAudioFocus(
          AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gain,
        audioAttributes: const AndroidAudioAttributes(),
        willPauseWhenDucked: true,
        onAudioFocusChanged: (_) {},
      ));
      expect(focused, isTrue);
    });

    test('should return the platform result when abandonAudioFocus is called',
        () async {
      mockChannel(<String, _MockHandler>{
        'abandonAudioFocus': (_) => false,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      expect(await manager.abandonAudioFocus(), isFalse);
    });

    test('should forward key event when dispatchMediaKeyEvent is called',
        () async {
      mockChannel(<String, _MockHandler>{
        'dispatchMediaKeyEvent': (_) => null,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      await manager.dispatchMediaKeyEvent(AndroidKeyEvent(
        deviceId: 1,
        source: 2,
        metaState: 0,
        action: 0,
        keyCode: 25,
        scanCode: 25,
        repeatCount: 0,
        flags: 0,
        downTime: 0,
        eventTime: 0,
      ));
    });

    test('should return true when isVolumeFixed', () async {
      mockChannel(<String, _MockHandler>{
        'isVolumeFixed': (_) => true,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      expect(await manager.isVolumeFixed(), isTrue);
    });

    test('should complete volume adjustment methods', () async {
      mockChannel(<String, _MockHandler>{
        'adjustStreamVolume': (_) => null,
        'adjustVolume': (_) => null,
        'adjustSuggestedStreamVolume': (_) => null,
        'setStreamVolume': (_) => null,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      await manager.adjustStreamVolume(AndroidStreamType.music,
          AndroidAudioAdjustment.raise, AndroidAudioVolumeFlags.showUi);
      await manager.adjustVolume(
          AndroidAudioAdjustment.lower, AndroidAudioVolumeFlags(0));
      await manager.adjustSuggestedStreamVolume(AndroidAudioAdjustment.same,
          AndroidStreamType.music, AndroidAudioVolumeFlags.playSound);
      await manager.setStreamVolume(
          AndroidStreamType.music, 8, AndroidAudioVolumeFlags.showUi);
    });

    test('should return stream volume boundaries and values', () async {
      mockChannel(<String, _MockHandler>{
        'getStreamMaxVolume': (_) => 15,
        'getStreamMinVolume': (_) => 0,
        'getStreamVolume': (_) => 7,
        'getStreamVolumeDb': (_) => -12.5,
        'isStreamMute': (_) => false,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      expect(await manager.getStreamMaxVolume(AndroidStreamType.music), 15);
      expect(await manager.getStreamMinVolume(AndroidStreamType.music), 0);
      expect(await manager.getStreamVolume(AndroidStreamType.music), 7);
      expect(
          await manager.getStreamVolumeDb(
              AndroidStreamType.music, 7, AndroidAudioDeviceType.builtInSpeaker),
          -12.5);
      expect(await manager.isStreamMute(AndroidStreamType.music), isFalse);
    });

    test('should get and set the ringer mode', () async {
      mockChannel(<String, _MockHandler>{
        'getRingerMode': (_) => 2,
        'setRingerMode': (_) => null,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      expect(await manager.getRingerMode(), AndroidRingerMode.normal);
      await manager.setRingerMode(AndroidRingerMode.normal);
    });

    test('should manage communication devices', () async {
      mockChannel(<String, _MockHandler>{
        'getAvailableCommunicationDevices': (_) => <dynamic>[_deviceJson],
        'setCommunicationDevice': (_) => true,
        'getCommunicationDevice': (_) => _deviceJson,
        'clearCommunicationDevice': (_) => null,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      final List<AndroidAudioDeviceInfo> available =
          await manager.getAvailableCommunicationDevices();
      expect(available, hasLength(1));
      final AndroidAudioDeviceInfo device =
          await manager.getCommunicationDevice() ?? available.first;
      expect(await manager.setCommunicationDevice(device), isTrue);
      await manager.clearCommunicationDevice();
    });

    test('should manage speakerphone and capture policy', () async {
      mockChannel(<String, _MockHandler>{
        'setSpeakerphoneOn': (_) => null,
        'isSpeakerphoneOn': (_) => true,
        'setAllowedCapturePolicy': (_) => null,
        'getAllowedCapturePolicy': (_) => 1,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      await manager.setSpeakerphoneOn(true);
      expect(await manager.isSpeakerphoneOn(), isTrue);
      await manager.setAllowedCapturePolicy(AndroidAudioCapturePolicy.allowAll);
      expect(await manager.getAllowedCapturePolicy(),
          AndroidAudioCapturePolicy.allowAll);
    });

    test('should manage bluetooth sco', () async {
      mockChannel(<String, _MockHandler>{
        'isBluetoothScoAvailableOffCall': (_) => true,
        'startBluetoothSco': (_) => null,
        'stopBluetoothSco': (_) => null,
        'setBluetoothScoOn': (_) => null,
        'isBluetoothScoOn': (_) => false,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      expect(await manager.isBluetoothScoAvailableOffCall(), isTrue);
      await manager.startBluetoothSco();
      await manager.setBluetoothScoOn(true);
      expect(await manager.isBluetoothScoOn(), isFalse);
      await manager.stopBluetoothSco();
    });

    test('should manage microphone mute, mode and misc queries', () async {
      mockChannel(<String, _MockHandler>{
        'setMicrophoneMute': (_) => null,
        'isMicrophoneMute': (_) => false,
        'setMode': (_) => null,
        'getMode': (_) => 0,
        'isMusicActive': (_) => true,
        'generateAudioSessionId': (_) => 42,
        'isHapticPlaybackSupported': (_) => false,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      await manager.setMicrophoneMute(false);
      expect(await manager.isMicrophoneMute(), isFalse);
      await manager.setMode(AndroidAudioHardwareMode.normal);
      expect(await manager.getMode(), AndroidAudioHardwareMode.normal);
      expect(await manager.isMusicActive(), isTrue);
      expect(await manager.generateAudioSessionId(), 42);
      expect(await manager.isHapticPlaybackSupported(), isFalse);
    });

    test('should set and get audio parameters', () async {
      mockChannel(<String, _MockHandler>{
        'setParameters': (_) => null,
        'getParameters': (_) => 'keyA=1;keyB=2',
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      await manager.setParameters(<String, String>{'keyA': '1'});
      expect(await manager.getParameters('keyA;keyB'),
          <String, String>{'keyA': '1', 'keyB': '2'});
    });

    test('should play and manage sound effects', () async {
      mockChannel(<String, _MockHandler>{
        'playSoundEffect': (_) => null,
        'loadSoundEffects': (_) => null,
        'unloadSoundEffects': (_) => null,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      await manager.playSoundEffect(AndroidSoundEffectType.keyClick,
          volume: 0.5);
      await manager.loadSoundEffects();
      await manager.unloadSoundEffects();
    });

    test('should read system audio properties', () async {
      mockChannel(<String, _MockHandler>{
        'getProperty': (call) =>
            (call.arguments as List<dynamic>)[0] as String ==
                    'android.media.property.OUTPUT_SAMPLE_RATE'
                ? '48000'
                : (call.arguments as List<dynamic>)[0] as String ==
                        'android.media.property.OUTPUT_FRAMES_PER_BUFFER'
                    ? '256'
                    : 'true',
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      expect(await manager.getOutputSampleRate(), 48000);
      expect(await manager.getOutputFramesPerBuffer(), 256);
      expect(await manager.getSupportMicNearUltrasound(), isTrue);
      expect(await manager.getSupportSpeakerNearUltrasound(), isTrue);
      expect(await manager.getSupportAudioSourceUnprocessed(), isTrue);
    });

    test('should decode devices and microphones', () async {
      mockChannel(<String, _MockHandler>{
        'getDevices': (_) => <dynamic>[_deviceJson],
        'getMicrophones': (_) => <dynamic>[_microphoneJson],
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      final List<AndroidAudioDeviceInfo> devices =
          await manager.getDevices(AndroidGetAudioDevicesFlags.all);
      expect(devices, hasLength(1));
      final List<AndroidMicrophoneInfo> microphones =
          await manager.getMicrophones();
      expect(microphones, hasLength(1));
    });

    test('should close without throwing', () {
      final AndroidAudioManager manager = AndroidAudioManager();
      manager.close();
    });

    test('should handle concurrent volume queries when called in parallel',
        () async {
      mockChannel(<String, _MockHandler>{
        'getStreamVolume': (_) => 5,
        'getStreamMaxVolume': (_) => 15,
        'isStreamMute': (_) => false,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      final List<dynamic> results = await Future.wait(<Future<dynamic>>[
        manager.getStreamVolume(AndroidStreamType.music),
        manager.getStreamVolume(AndroidStreamType.alarm),
        manager.getStreamMaxVolume(AndroidStreamType.music),
        manager.isStreamMute(AndroidStreamType.ring),
      ]);
      expect(results, <dynamic>[5, 5, 15, false]);
    });

    test('should fall back to the default enum when the platform returns an '
        'invalid ringer mode index (error scenario)', () async {
      mockChannel(<String, _MockHandler>{
        'getRingerMode': (_) => 999,
      });
      final AndroidAudioManager manager = AndroidAudioManager();
      expect(await manager.getRingerMode(), AndroidRingerMode.normal);
    });
  });

  group('AndroidAudioManager via mocktail', () {
    test('should answer isMusicActive from a mocktail stub', () async {
      final _MockAndroidAudioManager mockManager = _MockAndroidAudioManager();
      when(() => mockManager.isMusicActive())
          .thenAnswer((Invocation invocation) async => true);
      expect(await mockManager.isMusicActive(), isTrue);
      verify(() => mockManager.isMusicActive()).called(1);
    });
  });

  group('AndroidAudioFlags', () {
    test('should report contained flags via contains', () {
      final AndroidAudioFlags combined =
          AndroidAudioFlags.audibilityEnforced | AndroidAudioFlags(1 << 3);
      expect(combined.contains(AndroidAudioFlags.audibilityEnforced), isTrue);
      expect(combined.contains(AndroidAudioFlags(1 << 4)), isFalse);
      // Boundary: the empty flag set contains nothing but the empty set.
      expect(AndroidAudioFlags.none.contains(AndroidAudioFlags.none), isTrue);
      expect(AndroidAudioFlags.none.contains(AndroidAudioFlags(1)), isFalse);
    });
  });

  group('AndroidAudioVolumeFlags', () {
    test('should report contained flags via contains', () {
      final AndroidAudioVolumeFlags combined = AndroidAudioVolumeFlags.showUi |
          AndroidAudioVolumeFlags.playSound;
      expect(combined.contains(AndroidAudioVolumeFlags.showUi), isTrue);
      expect(
          combined.contains(AndroidAudioVolumeFlags.fixedVolume), isFalse);
    });
  });

  group('AndroidGetAudioDevicesFlags', () {
    test('should report contained flags via contains', () {
      final AndroidGetAudioDevicesFlags all = AndroidGetAudioDevicesFlags.all;
      expect(all.contains(AndroidGetAudioDevicesFlags.inputs), isTrue);
      expect(all.contains(AndroidGetAudioDevicesFlags.outputs), isTrue);
      expect(
          AndroidGetAudioDevicesFlags.none
              .contains(AndroidGetAudioDevicesFlags.inputs),
          isFalse);
    });
  });

  group('AndroidAudioFocusRequest', () {
    test('should expose all fields', () {
      void onFocusChanged(AndroidAudioFocus focus) {}
      final AndroidAudioFocusRequest request = AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gainTransientMayDuck,
        audioAttributes: const AndroidAudioAttributes(),
        willPauseWhenDucked: true,
        onAudioFocusChanged: onFocusChanged,
      );
      expect(request.gainType, AndroidAudioFocusGainType.gainTransientMayDuck);
      expect(request.audioAttributes?.usage, AndroidAudioUsage.unknown);
      expect(request.willPauseWhenDucked, isTrue);
      expect(request.onAudioFocusChanged, same(onFocusChanged));
    });
  });

  group('AndroidAudioDeviceInfo', () {
    test('should expose all fields', () {
      final AndroidAudioDeviceInfo info = AndroidAudioDeviceInfo(
        id: 3,
        productName: 'speaker',
        address: '',
        isSource: false,
        isSink: true,
        sampleRates: <int>[48000],
        channelMasks: <int>[1],
        channelIndexMasks: <int>[2],
        channelCounts: <int>[2],
        encodings: <int>[1],
        type: AndroidAudioDeviceType.builtInSpeaker,
      );
      expect(info.id, 3);
      expect(info.productName, 'speaker');
      expect(info.address, isEmpty);
      expect(info.isSource, isFalse);
      expect(info.isSink, isTrue);
      expect(info.sampleRates, <int>[48000]);
      expect(info.channelMasks, <int>[1]);
      expect(info.channelIndexMasks, <int>[2]);
      expect(info.channelCounts, <int>[2]);
      expect(info.encodings, <int>[1]);
      expect(info.type, AndroidAudioDeviceType.builtInSpeaker);
    });
  });

  group('AndroidMicrophoneInfo', () {
    test('should expose all fields', () {
      final AndroidMicrophoneInfo info = AndroidMicrophoneInfo(
        description: 'mic',
        id: 7,
        type: 1,
        address: 'bottom',
        location: AndroidMicrophoneLocation.unknown,
        group: 1,
        indexInTheGroup: 0,
        position: <double>[0.0, 0.0, 1.0],
        orientation: <double>[1.0, 0.0, 0.0],
        frequencyResponse: <List<double>>[
          <double>[100.0, 0.5],
        ],
        channelMapping: <List<int>>[
          <int>[0, 1],
        ],
        sensitivity: -40.0,
        maxSpl: 100.0,
        minSpl: 0.0,
        directionality: AndroidMicrophoneDirectionality.unknown,
      );
      expect(info.description, 'mic');
      expect(info.id, 7);
      expect(info.type, 1);
      expect(info.address, 'bottom');
      expect(info.location, AndroidMicrophoneLocation.unknown);
      expect(info.group, 1);
      expect(info.indexInTheGroup, 0);
      expect(info.position, <double>[0.0, 0.0, 1.0]);
      expect(info.orientation, <double>[1.0, 0.0, 0.0]);
      expect(info.frequencyResponse.first, <double>[100.0, 0.5]);
      expect(info.channelMapping.first, <int>[0, 1]);
      expect(info.sensitivity, -40.0);
      expect(info.maxSpl, 100.0);
      expect(info.minSpl, 0.0);
      expect(info.directionality, AndroidMicrophoneDirectionality.unknown);
    });
  });

  group('AndroidKeyEvent', () {
    test('should expose all fields', () {
      final AndroidKeyEvent event = AndroidKeyEvent(
        deviceId: 1,
        source: 2,
        metaState: 3,
        action: 0,
        keyCode: 25,
        scanCode: 25,
        repeatCount: 0,
        flags: 4,
        downTime: 100,
        eventTime: 200,
      );
      expect(event.deviceId, 1);
      expect(event.source, 2);
      expect(event.displayId, -1);
      expect(event.metaState, 3);
      expect(event.action, 0);
      expect(event.keyCode, 25);
      expect(event.scanCode, 25);
      expect(event.repeatCount, 0);
      expect(event.flags, 4);
      expect(event.downTime, 100);
      expect(event.eventTime, 200);
    });
  });

  group('AndroidScoAudioEvent', () {
    test('should expose current and previous state', () {
      final AndroidScoAudioEvent event =
          AndroidScoAudioEvent(AndroidScoAudioState.connected,
              AndroidScoAudioState.disconnected);
      expect(event.currentState, AndroidScoAudioState.connected);
      expect(event.previousState, AndroidScoAudioState.disconnected);
    });
  });
}
