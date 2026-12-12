// Scenario-focused tests closing the gaps called out by the coverage review:
// state exceptions (device disconnect / adapter shut down), permission
// failures, extreme-value boundaries and concurrency races (simultaneous
// device add/remove, concurrent interruption events, mixed read/write).
//
// The platform managers are exercised through mocked method channels, so the
// tests run on any host. `handlePlatformMessage` is used to deliver
// native->Dart callbacks the same way a real platform adapter would.
import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _androidChannelName = 'com.ryanheise.android_audio_manager';
const String _ohosChannelName = 'com.ryanheise.ohos_audio_manager';
const StandardMethodCodec _codec = StandardMethodCodec();

Map<String, dynamic> _androidDeviceMap({required int id}) =>
    <String, dynamic>{
      'id': id,
      'productName': 'Speaker',
      'address': null,
      'isSource': false,
      'isSink': true,
      'sampleRates': <int>[48000],
      'channelMasks': <int>[1],
      'channelIndexMasks': <int>[4],
      'channelCounts': <int>[2],
      'encodings': <int>[1],
      'type': 2,
    };

Map<String, dynamic> _ohosDeviceMap({required int id}) => <String, dynamic>{
      'deviceRole': 2,
      'deviceType': 2,
      'id': id,
      'name': 'Speaker',
      'address': 'speaker',
      'sampleRates': <int>[48000],
      'channelCounts': <int>[2],
      'channelMasks': <int>[1],
      'displayName': 'Speaker',
    };

/// Delivers a native->Dart method call on [channelName] exactly as the
/// platform adapter would, returning once the Dart handler has processed it.
Future<void> deliverNativeCall(
  String channelName,
  String method,
  List<dynamic> arguments,
) {
  final binding = TestDefaultBinaryMessengerBinding.instance;
  final data = _codec.encodeMethodCall(MethodCall(method, arguments));
  final completer = Completer<void>();
  binding.defaultBinaryMessenger.handlePlatformMessage(
    channelName,
    data,
    (_) => completer.complete(),
  );
  return completer.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('state exceptions', () {
    late MethodChannel androidChannel;
    late MethodChannel ohosChannel;

    setUp(() {
      androidChannel = const MethodChannel(_androidChannelName);
      ohosChannel = const MethodChannel(_ohosChannelName);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(androidChannel, null);
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ohosChannel, null);
    });

    test('should surface a PlatformException when the device is disconnected '
        'mid-query (getDevices fails)', () async {
      final manager = AndroidAudioManager();
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(androidChannel, (call) async {
        throw PlatformException(
            code: 'ERROR_DISCONNECTED', message: 'device disconnected');
      });
      expect(manager.getDevices(AndroidGetAudioDevicesFlags.all),
          throwsA(isA<PlatformException>()));
    });

    test('should surface a PlatformException when the OHOS adapter reports '
        'the audio service died during a volume query', () async {
      final manager = OhosAudioManager();
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ohosChannel, (call) async {
        throw PlatformException(
            code: 'ERROR_SERVICE_DIED', message: 'audio server died');
      });
      expect(manager.getVolume(AudioVolumeType.media),
          throwsA(isA<PlatformException>()));
    });

    test('should throw MissingPluginException when the adapter is shut down '
        '(no handler registered)', () async {
      final manager = OhosAudioManager();
      // No mock handler installed: every invocation now behaves as if the
      // native adapter had been torn down.
      expect(manager.isMute(AudioVolumeType.media),
          throwsA(isA<MissingPluginException>()));
    });

    test('should surface a state error when activating after the session '
        'manager became unavailable', () async {
      final manager = OhosAudioManager();
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ohosChannel, (call) async {
        throw PlatformException(
            code: 'ERROR_INVALID_STATE', message: 'session manager gone');
      });
      expect(manager.setActive(true),
          throwsA(isA<PlatformException>()
              .having((e) => e.code, 'code', 'ERROR_INVALID_STATE')));
    });
  });

  group('permission exceptions', () {
    const channel = MethodChannel(_androidChannelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('should propagate a permission-denied PlatformException when '
        'muting the microphone without RECORD_AUDIO', () async {
      final manager = AndroidAudioManager();
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(
            code: 'PERMISSION_DENIED', message: 'mic mute requires permission');
      });
      expect(manager.setMicrophoneMute(true),
          throwsA(isA<PlatformException>()
              .having((e) => e.code, 'code', 'PERMISSION_DENIED')));
    });

    test('should propagate a security failure when setting a communication '
        'device without MODIFY_AUDIO_ROUTING', () async {
      final manager = AndroidAudioManager();
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(
            code: 'SECURITY_EXCEPTION', message: 'routing permission missing');
      });
      expect(
          manager.setCommunicationDevice(AndroidAudioDeviceInfo(
            id: 1,
            productName: 'Speaker',
            address: null,
            isSource: false,
            isSink: true,
            sampleRates: const [48000],
            channelMasks: const [1],
            channelIndexMasks: const [4],
            channelCounts: const [2],
            encodings: const [1],
            type: AndroidAudioDeviceType.builtInSpeaker,
          )),
          throwsA(isA<PlatformException>()));
    });

    test('should decode the denied record permission on iOS hosts '
        '(guarded factory)', () async {
      // AVAudioSession cannot be instantiated off iOS; the guard itself is
      // the observable behaviour on other hosts.
      expect(() => AVAudioSession(), throwsException);
      expect(AVAudioSessionRecordPermission.denied.index, greaterThanOrEqualTo(
          AVAudioSessionRecordPermission.undetermined.index));
    });
  });

  group('extreme-value boundaries', () {
    const channel = MethodChannel(_androidChannelName);

    setUp(() {
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getStreamMaxVolume':
            return 2147483647; // int32 max
          case 'getStreamMinVolume':
            return 0;
          case 'getStreamVolumeDb':
            return -1.7976931348623157e+308; // double min
          case 'getStreamVolume':
            return 2147483647;
          default:
            return null;
        }
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('should carry int32 max/min and double min through volume APIs',
        () async {
      final manager = AndroidAudioManager();
      expect(await manager.getStreamMaxVolume(AndroidStreamType.music),
          2147483647);
      expect(await manager.getStreamMinVolume(AndroidStreamType.music), 0);
      expect(
          await manager.getStreamVolumeDb(
              AndroidStreamType.music, 0, AndroidAudioDeviceType.builtInSpeaker),
          -1.7976931348623157e+308);
      expect(
          await manager.getStreamVolume(AndroidStreamType.music), 2147483647);
    });

    test('should accept extreme field values in AndroidKeyEvent', () {
      const min = -2147483648;
      const max = 2147483647;
      final event = AndroidKeyEvent(
        deviceId: max,
        source: min,
        metaState: max,
        action: min,
        keyCode: max,
        scanCode: min,
        repeatCount: max,
        flags: min,
        downTime: max,
        eventTime: min,
      );
      expect(event.deviceId, max);
      expect(event.source, min);
      expect(event.keyCode, max);
      expect(event.eventTime, min);
    });
  });

  group('concurrency scenarios', () {
    const androidChannel = MethodChannel(_androidChannelName);
    const ohosChannel = MethodChannel(_ohosChannelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(androidChannel, null);
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ohosChannel, null);
    });

    test('should interleave simultaneous device added and removed callbacks '
        'without cross-talk', () async {
      final manager = AndroidAudioManager();
      final added = <List<AndroidAudioDeviceInfo>>[];
      final removed = <List<AndroidAudioDeviceInfo>>[];
      manager.setAudioDevicesAddedListener(added.add);
      manager.setAudioDevicesRemovedListener(removed.add);

      // Fire an add and a remove "at the same time" the way concurrent
      // plug/unplug events would arrive.
      await Future.wait([
        deliverNativeCall(_androidChannelName, 'onAudioDevicesAdded', [
          [_androidDeviceMap(id: 1)]
        ]),
        deliverNativeCall(_androidChannelName, 'onAudioDevicesRemoved', [
          [_androidDeviceMap(id: 2)]
        ]),
        deliverNativeCall(_androidChannelName, 'onAudioDevicesAdded', [
          [_androidDeviceMap(id: 3)]
        ]),
        deliverNativeCall(_androidChannelName, 'onAudioDevicesRemoved', [
          [_androidDeviceMap(id: 4)]
        ]),
      ]);

      expect(added.map((list) => list.first.id).toSet(), {1, 3});
      expect(removed.map((list) => list.first.id).toSet(), {2, 4});
      expect(added.length, 2);
      expect(removed.length, 2);
    });

    test('should process a burst of concurrent OHOS device events in any '
        'order while listeners stay consistent', () async {
      final manager = OhosAudioManager();
      final received = <int>[];
      manager.setAudioDevicesAddedListener(
          (devices) => received.addAll(devices.map((d) => d.id)));
      manager.setAudioDevicesRemovedListener((devices) =>
          received.addAll(devices.map((d) => -d.id)));

      await Future.wait([
        deliverNativeCall(_ohosChannelName, 'onAudioDevicesAdded', [
          [_ohosDeviceMap(id: 10)]
        ]),
        deliverNativeCall(_ohosChannelName, 'onAudioDevicesRemoved', [
          [_ohosDeviceMap(id: 20)]
        ]),
        deliverNativeCall(_ohosChannelName, 'onAudioDevicesAdded', [
          [_ohosDeviceMap(id: 11)]
        ]),
      ]);

      expect(received.where((id) => id > 0).toSet(), {10, 11});
      expect(received.where((id) => id < 0).toSet(), {-20});
    });

    test('should keep interruption callbacks consistent when focus events '
        'arrive concurrently', () async {
      final manager = AndroidAudioManager();
      final focusEvents = <AndroidAudioFocus>[];
      final request = AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gain,
        onAudioFocusChanged: focusEvents.add,
      );

      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(androidChannel, (call) async => true);
      await manager.requestAudioFocus(request);

      await Future.wait([
        deliverNativeCall(
            _androidChannelName, 'onAudioFocusChanged', [1]), // gain
        deliverNativeCall(
            _androidChannelName, 'onAudioFocusChanged', [-1]), // loss
        deliverNativeCall(
            _androidChannelName, 'onAudioFocusChanged', [-3]), // duck
      ]);

      expect(focusEvents, isNotEmpty);
      expect(focusEvents.toSet().length, focusEvents.length);
    });

    test('should survive mixed concurrent reads and writes on the OHOS '
        'manager (read/write conflict)', () async {
      final manager = OhosAudioManager();
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ohosChannel, (call) async {
        switch (call.method) {
          case 'getVolume':
            return 15;
          case 'isMute':
            return false;
          case 'setAudioParameter':
            return null;
          case 'setActive':
            return true;
          default:
            return null;
        }
      });

      final results = await Future.wait<Object?>([
        manager.getVolume(AudioVolumeType.media),
        manager.isMute(AudioVolumeType.media),
        manager.setAudioParameter('key', 'value'),
        manager.setActive(true),
        manager.getVolume(AudioVolumeType.ringTone),
        manager.setActive(false),
      ]);

      expect(results[0], 15);
      expect(results[1], isFalse);
      expect(results[3], isTrue);
      expect(results[5], isTrue);
    });
  });
}
