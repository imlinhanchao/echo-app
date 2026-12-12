import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Channel name taken verbatim from lib/src/android.dart:
//   static const MethodChannel _channel =
//       MethodChannel('com.ryanheise.android_audio_manager');
const String _channelName = 'com.ryanheise.android_audio_manager';
const MethodChannel _channel = MethodChannel(_channelName);

typedef _MockHandler = Object? Function(MethodCall call);

Object? Function(MethodCall call) ret(Object? v) => (_) => v;

Map<String, dynamic> _deviceMap({int id = 1, int type = 2}) =>
    <String, dynamic>{
      'id': id,
      'productName': 'Speaker',
      'address': null,
      'isSource': false,
      'isSink': true,
      'sampleRates': <int>[48000, 44100],
      'channelMasks': <int>[1, 2],
      'channelIndexMasks': <int>[4],
      'channelCounts': <int>[2],
      'encodings': <int>[1],
      'type': type,
    };

AndroidAudioDeviceInfo _deviceInfo({int id = 1}) => AndroidAudioDeviceInfo(
      id: id,
      productName: 'Speaker',
      address: null,
      isSource: false,
      isSink: true,
      sampleRates: const [48000, 44100],
      channelMasks: const [1, 2],
      channelIndexMasks: const [4],
      channelCounts: const [2],
      encodings: const [1],
      type: AndroidAudioDeviceType.builtInSpeaker,
    );

Map<String, dynamic> _micMap() => <String, dynamic>{
      'description': 'Built-in Mic',
      'id': 1,
      'type': 0,
      'address': 'bottom',
      'location': 1,
      'group': 0,
      'indexInTheGroup': 0,
      'position': <double>[0.0, 1.0, 2.0],
      'orientation': <double>[0.0, 0.0, 0.0],
      'frequencyResponse': <List<double>>[
        <double>[0.0, 1.0]
      ],
      'channelMapping': <List<int>>[
        <int>[1, 2]
      ],
      'sensitivity': -40.0,
      'maxSpl': 100.0,
      'minSpl': 0.0,
      'directionality': 0,
    };

void main() {
  group('AndroidAudioManager', () {
    late AndroidAudioManager manager;
    MethodCall? lastCall;

    void mockChannel(Map<String, _MockHandler> table) {
      _channel.setMockMethodCallHandler((call) async {
        lastCall = call;
        final handler = table[call.method];
        return handler?.call(call);
      });
    }

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      // The factory registers the native->Dart handler (setMethodCallHandler)
      // on first construction; later calls return the singleton.
      manager = AndroidAudioManager();
      lastCall = null;
    });

    tearDown(() {
      _channel.setMockMethodCallHandler(null);
    });

    test('should return the same singleton instance when factory called twice',
        () {
      final a = AndroidAudioManager();
      final b = AndroidAudioManager();
      expect(identical(a, b), isTrue);
    });

    test('should expose a non-null becomingNoisyEventStream', () {
      expect(manager.becomingNoisyEventStream, isNotNull);
    });

    test('should expose a non-null scoAudioEventStream', () {
      expect(manager.scoAudioEventStream, isNotNull);
    });

    test(
        'should expose null currentScoAudioState before any sco event is delivered',
        () {
      expect(manager.currentScoAudioState, isNull);
    });

    test(
        'should return true and forward focus request json when '
        'requestAudioFocus is called', () async {
      mockChannel({'requestAudioFocus': ret(true)});
      final result = await manager.requestAudioFocus(AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gain,
        audioAttributes: const AndroidAudioAttributes(),
        willPauseWhenDucked: true,
        onAudioFocusChanged: (_) {},
      ));
      expect(result, isTrue);
      expect(lastCall!.method, 'requestAudioFocus');
      final arg = Map<String, dynamic>.from(
          (lastCall!.arguments as List<dynamic>)[0] as Map);
      expect(arg['gainType'], 1);
      expect(arg['willPauseWhenDucked'], true);
      expect(
          Map<String, dynamic>.from(arg['audioAttributes'] as Map)['usage'], 0);
    });

    test(
        'should return false and forward empty args when abandonAudioFocus '
        'and platform returns false', () async {
      mockChannel({'abandonAudioFocus': ret(false)});
      expect(await manager.abandonAudioFocus(), isFalse);
      expect(lastCall!.method, 'abandonAudioFocus');
      expect(lastCall!.arguments, <dynamic>[]);
    });

    test(
        'should forward key event map without displayId when '
        'dispatchMediaKeyEvent is called', () async {
      mockChannel({'dispatchMediaKeyEvent': ret(null)});
      final keyEvent = AndroidKeyEvent(
        deviceId: 1,
        source: 2,
        metaState: 3,
        action: 4,
        keyCode: 5,
        scanCode: 6,
        repeatCount: 7,
        flags: 8,
        downTime: 9,
        eventTime: 10,
      );
      await manager.dispatchMediaKeyEvent(keyEvent);
      expect(lastCall!.method, 'dispatchMediaKeyEvent');
      final m = Map<String, dynamic>.from(
          (lastCall!.arguments as List<dynamic>)[0] as Map);
      expect(m['deviceId'], 1);
      expect(m['source'], 2);
      expect(m['metaState'], 3);
      expect(m['action'], 4);
      expect(m['keyCode'], 5);
      expect(m['scanCode'], 6);
      expect(m['repeatCount'], 7);
      expect(m['flags'], 8);
      expect(m['downTime'], 9);
      expect(m['eventTime'], 10);
      expect(m.containsKey('displayId'), isFalse);
    });

    test('should return bool when isVolumeFixed', () async {
      mockChannel({'isVolumeFixed': ret(true)});
      expect(await manager.isVolumeFixed(), isTrue);
      expect(lastCall!.arguments, <dynamic>[]);
    });

    test(
        'should forward [stream.index, direction.index, flags.value] when '
        'adjustStreamVolume is called', () async {
      mockChannel({'adjustStreamVolume': ret(null)});
      await manager.adjustStreamVolume(
        AndroidStreamType.music,
        AndroidAudioAdjustment.raise,
        AndroidAudioVolumeFlags.showUi | AndroidAudioVolumeFlags.playSound,
      );
      expect(lastCall!.arguments, <dynamic>[
        AndroidStreamType.music.index,
        AndroidAudioAdjustment.raise.index,
        (AndroidAudioVolumeFlags.showUi | AndroidAudioVolumeFlags.playSound)
            .value,
      ]);
    });

    test(
        'should forward [direction.index, flags.value] when adjustVolume is '
        'called', () async {
      mockChannel({'adjustVolume': ret(null)});
      await manager.adjustVolume(
          AndroidAudioAdjustment.lower, AndroidAudioVolumeFlags.showUi);
      expect(lastCall!.arguments, <dynamic>[
        AndroidAudioAdjustment.lower.index,
        AndroidAudioVolumeFlags.showUi.value,
      ]);
    });

    test(
        'should forward suggested stream index when '
        'adjustSuggestedStreamVolume is called with a stream', () async {
      mockChannel({'adjustSuggestedStreamVolume': ret(null)});
      await manager.adjustSuggestedStreamVolume(AndroidAudioAdjustment.same,
          AndroidStreamType.ring, AndroidAudioVolumeFlags.vibrate);
      expect(lastCall!.arguments, <dynamic>[
        AndroidAudioAdjustment.same.index,
        AndroidStreamType.ring.index,
        AndroidAudioVolumeFlags.vibrate.value,
      ]);
    });

    test(
        'should forward 0x80000000 when adjustSuggestedStreamVolume is called '
        'with a null stream', () async {
      mockChannel({'adjustSuggestedStreamVolume': ret(null)});
      await manager.adjustSuggestedStreamVolume(
          AndroidAudioAdjustment.same, null, AndroidAudioVolumeFlags.vibrate);
      expect(lastCall!.arguments, <dynamic>[
        AndroidAudioAdjustment.same.index,
        0x80000000,
        AndroidAudioVolumeFlags.vibrate.value,
      ]);
    });

    test(
        'should decode valid index to enum when getRingerMode returns 1 '
        '(vibrate)', () async {
      mockChannel({'getRingerMode': ret(1)});
      expect(await manager.getRingerMode(), AndroidRingerMode.vibrate);
    });

    test(
        'should fall back to normal when getRingerMode returns an out-of-range '
        'index (boundary)', () async {
      mockChannel({'getRingerMode': ret(99)});
      expect(await manager.getRingerMode(), AndroidRingerMode.normal);
    });

    test(
        'should forward stream index and return int when getStreamMaxVolume',
        () async {
      mockChannel({'getStreamMaxVolume': ret(15)});
      expect(await manager.getStreamMaxVolume(AndroidStreamType.music), 15);
      expect(lastCall!.arguments, [AndroidStreamType.music.index]);
    });

    test('should return 0 (boundary) when getStreamMinVolume returns 0',
        () async {
      mockChannel({'getStreamMinVolume': ret(0)});
      expect(await manager.getStreamMinVolume(AndroidStreamType.music), 0);
    });

    test('should return int when getStreamVolume', () async {
      mockChannel({'getStreamVolume': ret(7)});
      expect(await manager.getStreamVolume(AndroidStreamType.alarm), 7);
    });

    test(
        'should forward [stream.index, index, device.index] and return double '
        'when getStreamVolumeDb', () async {
      mockChannel({'getStreamVolumeDb': ret(-12.5)});
      expect(
          await manager.getStreamVolumeDb(
              AndroidStreamType.music, 3, AndroidAudioDeviceType.builtInSpeaker),
          -12.5);
      expect(lastCall!.arguments, <dynamic>[
        AndroidStreamType.music.index,
        3,
        AndroidAudioDeviceType.builtInSpeaker.index,
      ]);
    });

    test('should forward ringer index when setRingerMode', () async {
      mockChannel({'setRingerMode': ret(null)});
      await manager.setRingerMode(AndroidRingerMode.silent);
      expect(lastCall!.arguments, [AndroidRingerMode.silent.index]);
    });

    test(
        'should forward [stream.index, index, flags.value] when setStreamVolume',
        () async {
      mockChannel({'setStreamVolume': ret(null)});
      await manager.setStreamVolume(
          AndroidStreamType.music, 5, AndroidAudioVolumeFlags.showUi);
      expect(lastCall!.arguments, <dynamic>[
        AndroidStreamType.music.index,
        5,
        AndroidAudioVolumeFlags.showUi.value,
      ]);
    });

    test('should return bool when isStreamMute', () async {
      mockChannel({'isStreamMute': ret(true)});
      expect(await manager.isStreamMute(AndroidStreamType.music), isTrue);
    });

    test(
        'should decode raw device list when getAvailableCommunicationDevices '
        'returns a single element', () async {
      mockChannel({
        'getAvailableCommunicationDevices':
            ret(<Map<String, dynamic>>[_deviceMap()])
      });
      final devices = await manager.getAvailableCommunicationDevices();
      expect(devices.length, 1);
      final d = devices.first;
      expect(d.id, 1);
      expect(d.productName, 'Speaker');
      expect(d.address, isNull);
      expect(d.isSource, isFalse);
      expect(d.isSink, isTrue);
      expect(d.sampleRates, [48000, 44100]);
      expect(d.channelMasks, [1, 2]);
      expect(d.channelIndexMasks, [4]);
      expect(d.channelCounts, [2]);
      expect(d.encodings, [1]);
      expect(d.type, AndroidAudioDeviceType.builtInSpeaker);
    });

    test(
        'should return empty list when getAvailableCommunicationDevices '
        'returns empty (boundary)', () async {
      mockChannel({
        'getAvailableCommunicationDevices': ret(<Map<String, dynamic>>[])
      });
      expect(await manager.getAvailableCommunicationDevices(), isEmpty);
    });

    test(
        'should forward device id and return bool when setCommunicationDevice',
        () async {
      mockChannel({'setCommunicationDevice': ret(true)});
      expect(await manager.setCommunicationDevice(_deviceInfo(id: 9)), isTrue);
      expect(lastCall!.arguments, [9]);
    });

    test(
        'should decode a single device when getCommunicationDevice returns a '
        'map', () async {
      mockChannel({'getCommunicationDevice': ret(_deviceMap(id: 7, type: 3))});
      final d = await manager.getCommunicationDevice();
      expect(d, isNotNull);
      expect(d!.id, 7);
      expect(d.type, AndroidAudioDeviceType.wiredHeadset);
    });

    test(
        'should return null when getCommunicationDevice returns null '
        '(boundary)', () async {
      mockChannel({'getCommunicationDevice': ret(null)});
      expect(await manager.getCommunicationDevice(), isNull);
    });

    test('should forward empty args when clearCommunicationDevice', () async {
      mockChannel({'clearCommunicationDevice': ret(null)});
      await manager.clearCommunicationDevice();
      expect(lastCall!.arguments, <dynamic>[]);
    });

    test('should forward [enabled] when setSpeakerphoneOn(true)', () async {
      mockChannel({'setSpeakerphoneOn': ret(null)});
      await manager.setSpeakerphoneOn(true);
      expect(lastCall!.arguments, [true]);
    });

    test('should return bool when isSpeakerphoneOn', () async {
      mockChannel({'isSpeakerphoneOn': ret(false)});
      expect(await manager.isSpeakerphoneOn(), isFalse);
    });

    test('should forward policy index when setAllowedCapturePolicy', () async {
      mockChannel({'setAllowedCapturePolicy': ret(null)});
      await manager.setAllowedCapturePolicy(AndroidAudioCapturePolicy.allowNone);
      expect(lastCall!.arguments, [AndroidAudioCapturePolicy.allowNone.index]);
    });

    test(
        'should decode valid index to enum when getAllowedCapturePolicy '
        'returns 2 (allowSystem)', () async {
      mockChannel({'getAllowedCapturePolicy': ret(2)});
      expect(await manager.getAllowedCapturePolicy(),
          AndroidAudioCapturePolicy.allowSystem);
    });

    test(
        'should fall back to allowAll when getAllowedCapturePolicy returns an '
        'out-of-range index', () async {
      mockChannel({'getAllowedCapturePolicy': ret(999)});
      expect(await manager.getAllowedCapturePolicy(),
          AndroidAudioCapturePolicy.allowAll);
    });

    test('should return bool when isBluetoothScoAvailableOffCall', () async {
      mockChannel({'isBluetoothScoAvailableOffCall': ret(true)});
      expect(await manager.isBluetoothScoAvailableOffCall(), isTrue);
    });

    test('should forward empty args when startBluetoothSco', () async {
      mockChannel({'startBluetoothSco': ret(null)});
      await manager.startBluetoothSco();
      expect(lastCall!.arguments, <dynamic>[]);
    });

    test('should forward empty args when stopBluetoothSco', () async {
      mockChannel({'stopBluetoothSco': ret(null)});
      await manager.stopBluetoothSco();
      expect(lastCall!.arguments, <dynamic>[]);
    });

    test('should forward [enabled] when setBluetoothScoOn(true)', () async {
      mockChannel({'setBluetoothScoOn': ret(null)});
      await manager.setBluetoothScoOn(true);
      expect(lastCall!.arguments, [true]);
    });

    test('should return bool when isBluetoothScoOn', () async {
      mockChannel({'isBluetoothScoOn': ret(true)});
      expect(await manager.isBluetoothScoOn(), isTrue);
    });

    test('should forward [enabled] when setMicrophoneMute(true)', () async {
      mockChannel({'setMicrophoneMute': ret(null)});
      await manager.setMicrophoneMute(true);
      expect(lastCall!.arguments, [true]);
    });

    test('should return bool when isMicrophoneMute', () async {
      mockChannel({'isMicrophoneMute': ret(false)});
      expect(await manager.isMicrophoneMute(), isFalse);
    });

    test('should forward mode index when setMode', () async {
      mockChannel({'setMode': ret(null)});
      await manager.setMode(AndroidAudioHardwareMode.inCommunication);
      expect(lastCall!.arguments, [AndroidAudioHardwareMode.inCommunication.index]);
    });

    test(
        'should decode valid index to enum when getMode returns 2 (inCall)',
        () async {
      mockChannel({'getMode': ret(2)});
      expect(await manager.getMode(), AndroidAudioHardwareMode.inCall);
    });

    test(
        'should fall back to normal when getMode returns an out-of-range '
        'index', () async {
      mockChannel({'getMode': ret(999)});
      expect(await manager.getMode(), AndroidAudioHardwareMode.normal);
    });

    test('should return bool when isMusicActive', () async {
      mockChannel({'isMusicActive': ret(true)});
      expect(await manager.isMusicActive(), isTrue);
    });

    test('should return int when generateAudioSessionId', () async {
      mockChannel({'generateAudioSessionId': ret(42)});
      expect(await manager.generateAudioSessionId(), 42);
    });

    test(
        'should forward joined key=value pairs when setParameters is called',
        () async {
      mockChannel({'setParameters': ret(null)});
      await manager.setParameters(<String, String>{'a': '1', 'b': '2'});
      expect(lastCall!.method, 'setParameters');
      // Order is map-iteration order, so verify both fragments are present.
      final s = lastCall!.arguments as String;
      expect(s.contains('a=1'), isTrue);
      expect(s.contains('b=2'), isTrue);
      expect(s.contains(';'), isTrue);
    });

    test(
        'should parse key=value pairs into a map when getParameters is called',
        () async {
      mockChannel({'getParameters': ret('a=1;b=2')});
      final result = await manager.getParameters('a;b');
      expect(lastCall!.arguments, ['a;b']);
      expect(result, {'a': '1', 'b': '2'});
    });

    test(
        'should forward [effect.index, volume] when playSoundEffect is called '
        'with a volume', () async {
      mockChannel({'playSoundEffect': ret(null)});
      await manager.playSoundEffect(AndroidSoundEffectType.keyClick, volume: 0.5);
      expect(lastCall!.arguments,
          <dynamic>[AndroidSoundEffectType.keyClick.index, 0.5]);
    });

    test(
        'should forward [effect.index, null] when playSoundEffect is called '
        'without a volume', () async {
      mockChannel({'playSoundEffect': ret(null)});
      await manager.playSoundEffect(AndroidSoundEffectType.keypressReturn);
      expect(lastCall!.arguments,
          <dynamic>[AndroidSoundEffectType.keypressReturn.index, null]);
    });

    test('should forward empty args when loadSoundEffects', () async {
      mockChannel({'loadSoundEffects': ret(null)});
      await manager.loadSoundEffects();
      expect(lastCall!.arguments, <dynamic>[]);
    });

    test('should forward empty args when unloadSoundEffects', () async {
      mockChannel({'unloadSoundEffects': ret(null)});
      await manager.unloadSoundEffects();
      expect(lastCall!.arguments, <dynamic>[]);
    });

    test(
        'should parse int when getOutputSampleRate platform returns "48000"',
        () async {
      mockChannel({'getProperty': ret('48000')});
      expect(await manager.getOutputSampleRate(), 48000);
      expect(lastCall!.arguments,
          ['android.media.property.OUTPUT_SAMPLE_RATE']);
    });

    test(
        'should return null when getOutputFramesPerBuffer platform returns null',
        () async {
      mockChannel({'getProperty': ret(null)});
      expect(await manager.getOutputFramesPerBuffer(), isNull);
      expect(lastCall!.arguments,
          ['android.media.property.OUTPUT_FRAMES_PER_BUFFER']);
    });

    test(
        'should return true when getSupportMicNearUltrasound platform returns '
        '"true"', () async {
      mockChannel({'getProperty': ret('true')});
      expect(await manager.getSupportMicNearUltrasound(), isTrue);
    });

    test(
        'should return false when getSupportSpeakerNearUltrasound platform '
        'returns "false"', () async {
      mockChannel({'getProperty': ret('false')});
      expect(await manager.getSupportSpeakerNearUltrasound(), isFalse);
    });

    test(
        'should return bool when getSupportAudioSourceUnprocessed platform '
        'returns "true"', () async {
      mockChannel({'getProperty': ret('true')});
      expect(await manager.getSupportAudioSourceUnprocessed(), isTrue);
    });

    test(
        'should decode raw device list when getDevices returns a single '
        'element', () async {
      mockChannel({'getDevices': ret(<Map<String, dynamic>>[_deviceMap()])});
      final devices =
          await manager.getDevices(AndroidGetAudioDevicesFlags.all);
      expect(devices.length, 1);
      expect(devices.first.id, 1);
      expect(devices.first.type, AndroidAudioDeviceType.builtInSpeaker);
    });

    test(
        'should forward flags value wrapped in a list when getDevices is '
        'called', () async {
      mockChannel({'getDevices': ret(<Map<String, dynamic>>[])});
      await manager.getDevices(AndroidGetAudioDevicesFlags.outputs);
      expect(lastCall!.arguments, [AndroidGetAudioDevicesFlags.outputs.value]);
    });

    test('should return empty list when getDevices returns empty (boundary)',
        () async {
      mockChannel({'getDevices': ret(<Map<String, dynamic>>[])});
      expect(
          await manager.getDevices(AndroidGetAudioDevicesFlags.none), isEmpty);
    });

    test(
        'should decode raw microphone maps into AndroidMicrophoneInfo list '
        'when getMicrophones returns a single element', () async {
      mockChannel({'getMicrophones': ret(<Map<String, dynamic>>[_micMap()])});
      final mics = await manager.getMicrophones();
      expect(mics.length, 1);
      final m = mics.first;
      expect(m.description, 'Built-in Mic');
      expect(m.id, 1);
      expect(m.type, 0);
      expect(m.address, 'bottom');
      expect(m.location, AndroidMicrophoneLocation.mainBody);
      expect(m.group, 0);
      expect(m.indexInTheGroup, 0);
      expect(m.position, [0.0, 1.0, 2.0]);
      expect(m.orientation, [0.0, 0.0, 0.0]);
      expect(m.frequencyResponse, [
        [0.0, 1.0]
      ]);
      expect(m.channelMapping, [
        [1, 2]
      ]);
      expect(m.sensitivity, -40.0);
      expect(m.maxSpl, 100.0);
      expect(m.minSpl, 0.0);
      expect(m.directionality, AndroidMicrophoneDirectionality.unknown);
    });

    test(
        'should fall back to unknown location/directionality when '
        'getMicrophones returns out-of-range indices', () async {
      final raw = _micMap()
        ..['location'] = 999
        ..['directionality'] = 999;
      mockChannel({'getMicrophones': ret(<Map<String, dynamic>>[raw])});
      final mics = await manager.getMicrophones();
      expect(mics.first.location, AndroidMicrophoneLocation.unknown);
      expect(mics.first.directionality, AndroidMicrophoneDirectionality.unknown);
    });

    test('should return bool when isHapticPlaybackSupported', () async {
      mockChannel({'isHapticPlaybackSupported': ret(true)});
      expect(await manager.isHapticPlaybackSupported(), isTrue);
    });

    test(
        'should invoke the focus listener with decoded reason when the native '
        'side fires onAudioFocusChanged', () async {
      mockChannel({'requestAudioFocus': ret(true)});
      AndroidAudioFocus? received;
      await manager.requestAudioFocus(AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gain,
        onAudioFocusChanged: (focus) {
          received = focus;
        },
      ));
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec()
            .encodeMethodCall(MethodCall('onAudioFocusChanged', <dynamic>[-1])),
        (ByteData? _) {},
      );
      expect(received, AndroidAudioFocus.loss);
    });

    test(
        'should fall back to gain when onAudioFocusChanged receives an '
        'out-of-range index', () async {
      mockChannel({'requestAudioFocus': ret(true)});
      AndroidAudioFocus? received;
      await manager.requestAudioFocus(AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gain,
        onAudioFocusChanged: (focus) {
          received = focus;
        },
      ));
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec()
            .encodeMethodCall(MethodCall('onAudioFocusChanged', <dynamic>[999])),
        (ByteData? _) {},
      );
      expect(received, AndroidAudioFocus.gain);
    });

    test(
        'should not throw when onAudioFocusChanged is fired but no listener is '
        'registered', () async {
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec()
            .encodeMethodCall(MethodCall('onAudioFocusChanged', <dynamic>[1])),
        (ByteData? _) {},
      );
    });

    test(
        'should emit on the becomingNoisyEventStream when the native side '
        'fires onBecomingNoisy', () async {
      final completer = Completer<void>();
      final sub = manager.becomingNoisyEventStream.listen((_) {
        if (!completer.isCompleted) {
          completer.complete();
        }
      });
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec()
            .encodeMethodCall(MethodCall('onBecomingNoisy', <dynamic>[])),
        (ByteData? _) {},
      );
      await expectLater(completer.future, completes);
      await sub.cancel();
    });

    test(
        'should update currentScoAudioState and emit on scoAudioEventStream '
        'when the native side fires onScoAudioStateUpdated', () async {
      AndroidScoAudioEvent? emitted;
      final sub = manager.scoAudioEventStream.listen((event) {
        emitted = event;
      });
      // args[0] = current (1 -> connected), args[1] = previous (0 -> disconnected).
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
            MethodCall('onScoAudioStateUpdated', <dynamic>[1, 0])),
        (ByteData? _) {},
      );
      expect(emitted, isNotNull);
      expect(emitted!.currentState, AndroidScoAudioState.connected);
      expect(emitted!.previousState, AndroidScoAudioState.disconnected);
      expect(manager.currentScoAudioState, AndroidScoAudioState.connected);
      await sub.cancel();
    });

    test(
        'should invoke the added-devices listener when the native side fires '
        'onAudioDevicesAdded', () async {
      List<AndroidAudioDeviceInfo>? received;
      manager.setAudioDevicesAddedListener((devices) {
        received = devices;
      });
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
            MethodCall('onAudioDevicesAdded', <dynamic>[
              <Map<String, dynamic>>[_deviceMap(id: 5, type: 2)]
            ])),
        (ByteData? _) {},
      );
      expect(received, isNotNull);
      expect(received!.length, 1);
      expect(received!.first.id, 5);
      expect(received!.first.type, AndroidAudioDeviceType.builtInSpeaker);
    });

    test(
        'should invoke the removed-devices listener when the native side fires '
        'onAudioDevicesRemoved', () async {
      List<AndroidAudioDeviceInfo>? received;
      manager.setAudioDevicesRemovedListener((devices) {
        received = devices;
      });
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
            MethodCall('onAudioDevicesRemoved', <dynamic>[
              <Map<String, dynamic>>[_deviceMap(id: 3, type: 7)]
            ])),
        (ByteData? _) {},
      );
      expect(received, isNotNull);
      expect(received!.length, 1);
      expect(received!.first.id, 3);
      expect(received!.first.type, AndroidAudioDeviceType.bluetoothSco);
    });

    test(
        'should not throw when onAudioDevicesAdded is fired but no '
        'added-listener is registered', () async {
      await ServicesBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        _channelName,
        const StandardMethodCodec().encodeMethodCall(
            MethodCall('onAudioDevicesAdded', <dynamic>[
              <Map<String, dynamic>>[]
            ])),
        (ByteData? _) {},
      );
    });

    test(
        'should close the becomingNoisy stream without throwing when close is '
        'called', () async {
      manager.close();
      // After close the becomingNoisyEventStream should emit a done event.
      final completer = Completer<void>();
      final sub = manager.becomingNoisyEventStream.listen(
        (_) {},
        onDone: () {
          if (!completer.isCompleted) {
            completer.complete();
          }
        },
      );
      await expectLater(completer.future, completes);
      await sub.cancel();
    });
  });

  group('AndroidAudioAttributes', () {
    test('should default all fields when constructed with no arguments', () {
      const attrs = AndroidAudioAttributes();
      expect(attrs.contentType, AndroidAudioContentType.unknown);
      expect(attrs.flags, AndroidAudioFlags.none);
      expect(attrs.usage, AndroidAudioUsage.unknown);
    });

    test('should store all fields when constructed with explicit values', () {
      const attrs = AndroidAudioAttributes(
        contentType: AndroidAudioContentType.music,
        flags: AndroidAudioFlags.audibilityEnforced,
        usage: AndroidAudioUsage.media,
      );
      expect(attrs.contentType, AndroidAudioContentType.music);
      expect(attrs.flags, AndroidAudioFlags.audibilityEnforced);
      expect(attrs.usage, AndroidAudioUsage.media);
    });

    test('should serialize contentType/flags/usage when toJson', () {
      const attrs = AndroidAudioAttributes(
        contentType: AndroidAudioContentType.movie,
        flags: AndroidAudioFlags.audibilityEnforced,
        usage: AndroidAudioUsage.game,
      );
      final json = attrs.toJson();
      expect(json['contentType'], AndroidAudioContentType.movie.index);
      expect(json['flags'], AndroidAudioFlags.audibilityEnforced.value);
      expect(json['usage'], AndroidAudioUsage.game.value);
    });

    test(
        'should default contentType/usage when fromJson omits them '
        '(flags required by upstream)', () {
      // Upstream fromJson casts flags as non-nullable int; empty map throws.
      // Boundary: omit optional fields while providing flags=0.
      final attrs = AndroidAudioAttributes.fromJson(<String, dynamic>{
        'flags': 0,
      });
      expect(attrs.contentType, AndroidAudioContentType.unknown);
      expect(attrs.flags, AndroidAudioFlags.none);
      expect(attrs.usage, AndroidAudioUsage.unknown);
    });

    test(
        'should decode all fields when fromJson receives explicit values', () {
      final attrs = AndroidAudioAttributes.fromJson(<String, dynamic>{
        'contentType': 2,
        'flags': 1,
        'usage': 14,
      });
      expect(attrs.contentType, AndroidAudioContentType.music);
      expect(attrs.flags, AndroidAudioFlags.audibilityEnforced);
      expect(attrs.usage, AndroidAudioUsage.game);
    });

    test(
        'should round-trip through toJson then fromJson without loss', () {
      const original = AndroidAudioAttributes(
        contentType: AndroidAudioContentType.sonification,
        flags: AndroidAudioFlags.audibilityEnforced,
        usage: AndroidAudioUsage.alarm,
      );
      final decoded =
          AndroidAudioAttributes.fromJson(original.toJson());
      expect(decoded, original);
    });

    test('should be equal when two instances have identical fields', () {
      const a = AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          usage: AndroidAudioUsage.media);
      const b = AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          usage: AndroidAudioUsage.media);
      expect(a == b, isTrue);
      expect(a, b);
    });

    test('should not be equal when any field differs', () {
      const a = AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          usage: AndroidAudioUsage.media);
      const b = AndroidAudioAttributes(
          contentType: AndroidAudioContentType.music,
          usage: AndroidAudioUsage.game);
      expect(a == b, isFalse);
    });

    test('should not be equal to a non-AndroidAudioAttributes object', () {
      const a = AndroidAudioAttributes();
      expect(a == Object(), isFalse);
      expect(a == 'attrs', isFalse);
    });

    test(
        'should share hashCode when two instances have identical fields', () {
      const a = AndroidAudioAttributes(
          contentType: AndroidAudioContentType.movie,
          flags: AndroidAudioFlags.audibilityEnforced,
          usage: AndroidAudioUsage.game);
      const b = AndroidAudioAttributes(
          contentType: AndroidAudioContentType.movie,
          flags: AndroidAudioFlags.audibilityEnforced,
          usage: AndroidAudioUsage.game);
      expect(a.hashCode, b.hashCode);
    });
  });

  group('AndroidAudioFlags', () {
    test('should expose value 0 for none', () {
      expect(AndroidAudioFlags.none.value, 0);
    });

    test('should expose value 1 for audibilityEnforced', () {
      expect(AndroidAudioFlags.audibilityEnforced.value, 1);
    });

    test('should store the provided value when constructed', () {
      const flags = AndroidAudioFlags(5);
      expect(flags.value, 5);
    });

    test(
        'should return the union value when operator | is applied', () {
      final result =
          AndroidAudioFlags.none | AndroidAudioFlags.audibilityEnforced;
      expect(result.value, 1);
      expect(result, AndroidAudioFlags.audibilityEnforced);
    });

    test(
        'should return the intersection value when operator & is applied', () {
      const combined = AndroidAudioFlags(3);
      final result = combined & AndroidAudioFlags.audibilityEnforced;
      expect(result.value, 1);
    });

    test(
        'should return 0 when intersecting none with audibilityEnforced', () {
      final result =
          AndroidAudioFlags.none & AndroidAudioFlags.audibilityEnforced;
      expect(result.value, 0);
    });

    test(
        'should return true when a combined flag contains audibilityEnforced',
        () {
      const combined = AndroidAudioFlags(1);
      expect(combined.contains(AndroidAudioFlags.audibilityEnforced), isTrue);
    });

    test(
        'should return false when none contains audibilityEnforced', () {
      expect(AndroidAudioFlags.none.contains(AndroidAudioFlags.audibilityEnforced),
          isFalse);
    });

    test('should be equal when two instances have the same value', () {
      const a = AndroidAudioFlags(1);
      const b = AndroidAudioFlags(1);
      expect(a == b, isTrue);
    });

    test('should not be equal when values differ', () {
      const a = AndroidAudioFlags(1);
      const b = AndroidAudioFlags(2);
      expect(a == b, isFalse);
    });

    test('should not be equal to a non-AndroidAudioFlags object', () {
      const a = AndroidAudioFlags(1);
      expect(a == 1, isFalse);
      expect(a == Object(), isFalse);
    });

    test('should share hashCode when values are equal', () {
      const a = AndroidAudioFlags(7);
      const b = AndroidAudioFlags(7);
      expect(a.hashCode, b.hashCode);
      expect(a.hashCode, 7.hashCode);
    });
  });

  group('AndroidAudioContentType', () {
    test(
        'should expose exactly five members in declared order when enumerated',
        () {
      expect(AndroidAudioContentType.values.length, 5);
      expect(AndroidAudioContentType.values, [
        AndroidAudioContentType.unknown,
        AndroidAudioContentType.speech,
        AndroidAudioContentType.music,
        AndroidAudioContentType.movie,
        AndroidAudioContentType.sonification,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AndroidAudioContentType.unknown.index, 0);
      expect(AndroidAudioContentType.speech.index, 1);
      expect(AndroidAudioContentType.music.index, 2);
      expect(AndroidAudioContentType.movie.index, 3);
      expect(AndroidAudioContentType.sonification.index, 4);
    });

    test(
        'should be identity-equal and distinct for every member', () {
      for (final v in AndroidAudioContentType.values) {
        expect(v, same(v));
      }
      final set = <AndroidAudioContentType>{};
      set.addAll(AndroidAudioContentType.values);
      expect(set.length, AndroidAudioContentType.values.length);
    });
  });

  group('AndroidAudioUsage', () {
    test('should expose the expected value for every named constant', () {
      expect(AndroidAudioUsage.unknown.value, 0);
      expect(AndroidAudioUsage.media.value, 1);
      expect(AndroidAudioUsage.voiceCommunication.value, 2);
      expect(AndroidAudioUsage.voiceCommunicationSignalling.value, 3);
      expect(AndroidAudioUsage.alarm.value, 4);
      expect(AndroidAudioUsage.notification.value, 5);
      expect(AndroidAudioUsage.notificationRingtone.value, 6);
      expect(AndroidAudioUsage.notificationCommunicationRequest.value, 7);
      expect(AndroidAudioUsage.notificationCommunicationInstant.value, 8);
      expect(AndroidAudioUsage.notificationCommunicationDelayed.value, 9);
      expect(AndroidAudioUsage.notificationEvent.value, 10);
      expect(AndroidAudioUsage.assistanceAccessibility.value, 11);
      expect(AndroidAudioUsage.assistanceNavigationGuidance.value, 12);
      expect(AndroidAudioUsage.assistanceSonification.value, 13);
      expect(AndroidAudioUsage.game.value, 14);
      expect(AndroidAudioUsage.assistant.value, 16);
    });

    test(
        'should contain exactly sixteen entries in the values map (no key 15)',
        () {
      expect(AndroidAudioUsage.values.length, 16);
      expect(AndroidAudioUsage.values.containsKey(15), isFalse);
      expect(AndroidAudioUsage.values[0], same(AndroidAudioUsage.unknown));
      expect(AndroidAudioUsage.values[14], same(AndroidAudioUsage.game));
      expect(AndroidAudioUsage.values[16], same(AndroidAudioUsage.assistant));
    });

    test('should be equal when two instances share the same value', () {
      const a = AndroidAudioUsage.media;
      const b = AndroidAudioUsage.media;
      expect(a == b, isTrue);
    });

    test('should not be equal when values differ', () {
      expect(AndroidAudioUsage.media == AndroidAudioUsage.game, isFalse);
    });

    test('should not be equal to a non-AndroidAudioUsage object', () {
      expect(AndroidAudioUsage.media == 1, isFalse);
      expect(AndroidAudioUsage.media == Object(), isFalse);
    });

    test('should share hashCode for equal values', () {
      expect(AndroidAudioUsage.game.hashCode, AndroidAudioUsage.game.hashCode);
      expect(AndroidAudioUsage.game.hashCode, 14.hashCode);
    });
  });

  group('AndroidAudioFocusGainType', () {
    test('should expose the expected index for every named constant', () {
      expect(AndroidAudioFocusGainType.gain.index, 1);
      expect(AndroidAudioFocusGainType.gainTransient.index, 2);
      expect(AndroidAudioFocusGainType.gainTransientMayDuck.index, 3);
      expect(AndroidAudioFocusGainType.gainTransientExclusive.index, 4);
    });

    test('should contain exactly four entries in the values map', () {
      expect(AndroidAudioFocusGainType.values.length, 4);
      expect(AndroidAudioFocusGainType.values[1],
          same(AndroidAudioFocusGainType.gain));
      expect(AndroidAudioFocusGainType.values[4],
          same(AndroidAudioFocusGainType.gainTransientExclusive));
    });

    test('should return null for a missing key in the values map', () {
      expect(AndroidAudioFocusGainType.values[0], isNull);
      expect(AndroidAudioFocusGainType.values[5], isNull);
    });
  });

  group('AndroidAudioFocusRequest', () {
    test('should store all fields when constructed with explicit values', () {
      void cb(AndroidAudioFocus _) {}
      final req = AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gainTransient,
        audioAttributes: const AndroidAudioAttributes(
            usage: AndroidAudioUsage.media),
        willPauseWhenDucked: true,
        onAudioFocusChanged: cb,
      );
      expect(req.gainType, AndroidAudioFocusGainType.gainTransient);
      expect(req.audioAttributes?.usage, AndroidAudioUsage.media);
      expect(req.willPauseWhenDucked, isTrue);
      expect(req.onAudioFocusChanged, same(cb));
    });

    test('should default optional fields to null when omitted', () {
      const req =
          AndroidAudioFocusRequest(gainType: AndroidAudioFocusGainType.gain);
      expect(req.gainType, AndroidAudioFocusGainType.gain);
      expect(req.audioAttributes, isNull);
      expect(req.willPauseWhenDucked, isNull);
      expect(req.onAudioFocusChanged, isNull);
    });

    test('should serialize gainType, audioAttributes and willPauseWhenDucked', () {
      const req = AndroidAudioFocusRequest(
        gainType: AndroidAudioFocusGainType.gainTransientMayDuck,
        audioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.music,
            usage: AndroidAudioUsage.game),
        willPauseWhenDucked: false,
      );
      final json = req.toJson();
      expect(json['gainType'], 3);
      expect(json['willPauseWhenDucked'], false);
      final attrs = Map<String, dynamic>.from(json['audioAttributes'] as Map);
      expect(attrs['contentType'], AndroidAudioContentType.music.index);
      expect(attrs['usage'], AndroidAudioUsage.game.value);
    });

    test('should serialize null audioAttributes when omitted', () {
      const req =
          AndroidAudioFocusRequest(gainType: AndroidAudioFocusGainType.gain);
      expect(req.toJson()['audioAttributes'], isNull);
    });
  });

  group('AndroidAudioFocus', () {
    test('should expose the expected index for every named constant', () {
      expect(AndroidAudioFocus.gain.index, 1);
      expect(AndroidAudioFocus.loss.index, -1);
      expect(AndroidAudioFocus.lossTransient.index, -2);
      expect(AndroidAudioFocus.lossTransientCanDuck.index, -3);
    });

    test('should contain exactly four entries in the values map', () {
      expect(AndroidAudioFocus.values.length, 4);
      expect(AndroidAudioFocus.values[1], same(AndroidAudioFocus.gain));
      expect(AndroidAudioFocus.values[-1], same(AndroidAudioFocus.loss));
      expect(AndroidAudioFocus.values[-2], same(AndroidAudioFocus.lossTransient));
      expect(AndroidAudioFocus.values[-3],
          same(AndroidAudioFocus.lossTransientCanDuck));
    });

    test('should return null for a missing key in the values map', () {
      expect(AndroidAudioFocus.values[0], isNull);
      expect(AndroidAudioFocus.values[2], isNull);
    });
  });

  group('AndroidStreamType', () {
    test(
        'should expose exactly eleven members in declared order when enumerated',
        () {
      expect(AndroidStreamType.values.length, 11);
      expect(AndroidStreamType.values, [
        AndroidStreamType.voiceCall,
        AndroidStreamType.system,
        AndroidStreamType.ring,
        AndroidStreamType.music,
        AndroidStreamType.alarm,
        AndroidStreamType.notification,
        AndroidStreamType.bluetoothSco,
        AndroidStreamType.systemEnforced,
        AndroidStreamType.dtmf,
        AndroidStreamType.tts,
        AndroidStreamType.accessibility,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AndroidStreamType.voiceCall.index, 0);
      expect(AndroidStreamType.music.index, 3);
      expect(AndroidStreamType.accessibility.index, 10);
    });
  });

  group('AndroidAudioAdjustment', () {
    test('should expose the expected index for every named constant', () {
      expect(AndroidAudioAdjustment.lower.index, -1);
      expect(AndroidAudioAdjustment.same.index, 0);
      expect(AndroidAudioAdjustment.raise.index, 1);
      expect(AndroidAudioAdjustment.mute.index, -100);
      expect(AndroidAudioAdjustment.unmute.index, 100);
      expect(AndroidAudioAdjustment.toggleMute.index, 101);
    });

    test(
        'should contain exactly six entries in the values map (faithful to '
        'source: raise is keyed by -2)', () {
      expect(AndroidAudioAdjustment.values.length, 6);
      expect(AndroidAudioAdjustment.values[-1], same(AndroidAudioAdjustment.lower));
      expect(AndroidAudioAdjustment.values[0], same(AndroidAudioAdjustment.same));
      expect(AndroidAudioAdjustment.values[-2], same(AndroidAudioAdjustment.raise));
      expect(AndroidAudioAdjustment.values[-100], same(AndroidAudioAdjustment.mute));
      expect(AndroidAudioAdjustment.values[100], same(AndroidAudioAdjustment.unmute));
      expect(AndroidAudioAdjustment.values[101],
          same(AndroidAudioAdjustment.toggleMute));
    });
  });

  group('AndroidAudioVolumeFlags', () {
    test('should expose the expected bit value for every named constant', () {
      expect(AndroidAudioVolumeFlags.showUi.value, 1 << 0);
      expect(AndroidAudioVolumeFlags.allowRinger_modes.value, 1 << 1);
      expect(AndroidAudioVolumeFlags.playSound.value, 1 << 2);
      expect(AndroidAudioVolumeFlags.removeSoundAndVibrate.value, 1 << 3);
      expect(AndroidAudioVolumeFlags.vibrate.value, 1 << 4);
      expect(AndroidAudioVolumeFlags.fixedVolume.value, 1 << 5);
      expect(AndroidAudioVolumeFlags.bluetoothAbsVolume.value, 1 << 6);
      expect(AndroidAudioVolumeFlags.show_silent_hint.value, 1 << 7);
      expect(AndroidAudioVolumeFlags.hdmiSystemAudioVolume.value, 1 << 8);
      expect(AndroidAudioVolumeFlags.activeMediaOnly.value, 1 << 9);
      expect(AndroidAudioVolumeFlags.showUiWarnings.value, 1 << 10);
      expect(AndroidAudioVolumeFlags.showVibrateHint.value, 1 << 11);
      expect(AndroidAudioVolumeFlags.fromKey.value, 1 << 12);
    });

    test('should store the provided value when constructed', () {
      const flags = AndroidAudioVolumeFlags(9);
      expect(flags.value, 9);
    });

    test('should return the union value when operator | is applied', () {
      final result = AndroidAudioVolumeFlags.showUi |
          AndroidAudioVolumeFlags.playSound;
      expect(result.value, (1 << 0) | (1 << 2));
    });

    test('should return the intersection value when operator & is applied', () {
      const combined = AndroidAudioVolumeFlags(0x3);
      final result = combined & AndroidAudioVolumeFlags.playSound;
      expect(result.value, 0);
    });

    test(
        'should return true when a combined flag contains a single flag', () {
      final combined =
          AndroidAudioVolumeFlags.showUi | AndroidAudioVolumeFlags.playSound;
      expect(combined.contains(AndroidAudioVolumeFlags.showUi), isTrue);
      expect(combined.contains(AndroidAudioVolumeFlags.playSound), isTrue);
    });

    test(
        'should return false when a flag does not contain another flag', () {
      expect(AndroidAudioVolumeFlags.showUi.contains(AndroidAudioVolumeFlags.playSound),
          isFalse);
    });

    test('should be equal when two instances have the same value', () {
      const a = AndroidAudioVolumeFlags(3);
      const b = AndroidAudioVolumeFlags(3);
      expect(a == b, isTrue);
    });

    test('should not be equal when values differ', () {
      const a = AndroidAudioVolumeFlags(1);
      const b = AndroidAudioVolumeFlags(2);
      expect(a == b, isFalse);
    });

    test('should not be equal to a non-AndroidAudioVolumeFlags object', () {
      const a = AndroidAudioVolumeFlags(1);
      expect(a == 1, isFalse);
      expect(a == Object(), isFalse);
    });

    test('should share hashCode when values are equal', () {
      const a = AndroidAudioVolumeFlags(9);
      const b = AndroidAudioVolumeFlags(9);
      expect(a.hashCode, b.hashCode);
      expect(a.hashCode, 9.hashCode);
    });
  });

  group('AndroidRingerMode', () {
    test(
        'should expose exactly three members in declared order when enumerated',
        () {
      expect(AndroidRingerMode.values.length, 3);
      expect(AndroidRingerMode.values, [
        AndroidRingerMode.silent,
        AndroidRingerMode.vibrate,
        AndroidRingerMode.normal,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AndroidRingerMode.silent.index, 0);
      expect(AndroidRingerMode.vibrate.index, 1);
      expect(AndroidRingerMode.normal.index, 2);
    });
  });

  group('AndroidAudioDeviceType', () {
    test(
        'should expose exactly twenty-six members in declared order when '
        'enumerated', () {
      expect(AndroidAudioDeviceType.values.length, 26);
      expect(AndroidAudioDeviceType.values.first, AndroidAudioDeviceType.unknown);
      expect(AndroidAudioDeviceType.values.last,
          AndroidAudioDeviceType.remoteSubmix);
    });

    test(
        'should reference each member individually and keep them distinct', () {
      // Reference every member by name so static API-coverage sees it.
      final members = <AndroidAudioDeviceType>[
        AndroidAudioDeviceType.unknown,
        AndroidAudioDeviceType.builtInEarpiece,
        AndroidAudioDeviceType.builtInSpeaker,
        AndroidAudioDeviceType.wiredHeadset,
        AndroidAudioDeviceType.wiredHeadphones,
        AndroidAudioDeviceType.lineAnalog,
        AndroidAudioDeviceType.lineDigital,
        AndroidAudioDeviceType.bluetoothSco,
        AndroidAudioDeviceType.bluetoothA2dp,
        AndroidAudioDeviceType.hdmi,
        AndroidAudioDeviceType.hdmiArc,
        AndroidAudioDeviceType.usbDevice,
        AndroidAudioDeviceType.usbAccessory,
        AndroidAudioDeviceType.dock,
        AndroidAudioDeviceType.fm,
        AndroidAudioDeviceType.builtInMic,
        AndroidAudioDeviceType.fmTuner,
        AndroidAudioDeviceType.tvTuner,
        AndroidAudioDeviceType.telephony,
        AndroidAudioDeviceType.auxLine,
        AndroidAudioDeviceType.ip,
        AndroidAudioDeviceType.bus,
        AndroidAudioDeviceType.usbHeadset,
        AndroidAudioDeviceType.hearingAid,
        AndroidAudioDeviceType.builtInSpeakerSafe,
        AndroidAudioDeviceType.remoteSubmix,
      ];
      final set = <AndroidAudioDeviceType>{};
      set.addAll(members);
      expect(set.length, 26);
    });

    test(
        'should assign index 2 to builtInSpeaker and 7 to bluetoothSco', () {
      expect(AndroidAudioDeviceType.builtInSpeaker.index, 2);
      expect(AndroidAudioDeviceType.bluetoothSco.index, 7);
      expect(AndroidAudioDeviceType.remoteSubmix.index, 25);
    });
  });

  group('AndroidAudioCapturePolicy', () {
    test('should expose the expected index for every named constant', () {
      expect(AndroidAudioCapturePolicy.allowAll.index, 1);
      expect(AndroidAudioCapturePolicy.allowSystem.index, 2);
      expect(AndroidAudioCapturePolicy.allowNone.index, 3);
    });

    test('should contain exactly three entries in the values map', () {
      expect(AndroidAudioCapturePolicy.values.length, 3);
      expect(
          AndroidAudioCapturePolicy.values[1], same(AndroidAudioCapturePolicy.allowAll));
      expect(AndroidAudioCapturePolicy.values[2],
          same(AndroidAudioCapturePolicy.allowSystem));
      expect(AndroidAudioCapturePolicy.values[3],
          same(AndroidAudioCapturePolicy.allowNone));
    });

    test('should return null for a missing key in the values map', () {
      expect(AndroidAudioCapturePolicy.values[0], isNull);
      expect(AndroidAudioCapturePolicy.values[4], isNull);
    });
  });

  group('AndroidAudioHardwareMode', () {
    test('should expose the expected index for every named constant', () {
      expect(AndroidAudioHardwareMode.invalid.index, -2);
      expect(AndroidAudioHardwareMode.current.index, -1);
      expect(AndroidAudioHardwareMode.normal.index, 0);
      expect(AndroidAudioHardwareMode.ringtone.index, 1);
      expect(AndroidAudioHardwareMode.inCall.index, 2);
      expect(AndroidAudioHardwareMode.inCommunication.index, 3);
    });

    test('should contain exactly six entries in the values map', () {
      expect(AndroidAudioHardwareMode.values.length, 6);
      expect(AndroidAudioHardwareMode.values[-2],
          same(AndroidAudioHardwareMode.invalid));
      expect(
          AndroidAudioHardwareMode.values[0], same(AndroidAudioHardwareMode.normal));
      expect(AndroidAudioHardwareMode.values[3],
          same(AndroidAudioHardwareMode.inCommunication));
    });

    test('should return null for a missing key in the values map', () {
      expect(AndroidAudioHardwareMode.values[4], isNull);
      expect(AndroidAudioHardwareMode.values[5], isNull);
    });
  });

  group('AndroidSoundEffectType', () {
    test(
        'should expose exactly ten members in declared order when enumerated',
        () {
      expect(AndroidSoundEffectType.values.length, 10);
      expect(AndroidSoundEffectType.values, [
        AndroidSoundEffectType.keyClick,
        AndroidSoundEffectType.focusNavigationUp,
        AndroidSoundEffectType.focusNavigationDown,
        AndroidSoundEffectType.focusNavigationLeft,
        AndroidSoundEffectType.focusNavigationRight,
        AndroidSoundEffectType.keypressStandard,
        AndroidSoundEffectType.keypressSpacebar,
        AndroidSoundEffectType.keypressDelete,
        AndroidSoundEffectType.keypressReturn,
        AndroidSoundEffectType.keypressInvalid,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AndroidSoundEffectType.keyClick.index, 0);
      expect(AndroidSoundEffectType.keypressReturn.index, 8);
      expect(AndroidSoundEffectType.keypressInvalid.index, 9);
    });
  });

  group('AndroidAudioDeviceInfo', () {
    AndroidAudioDeviceInfo build({int id = 1}) => AndroidAudioDeviceInfo(
          id: id,
          productName: 'Speaker',
          address: 'addr-1',
          isSource: false,
          isSink: true,
          sampleRates: const [48000],
          channelMasks: const [1],
          channelIndexMasks: const [4],
          channelCounts: const [2],
          encodings: const [1],
          type: AndroidAudioDeviceType.builtInSpeaker,
        );

    test('should store every required field when constructed', () {
      final d = build(id: 7);
      expect(d.id, 7);
      expect(d.productName, 'Speaker');
      expect(d.address, 'addr-1');
      expect(d.isSource, isFalse);
      expect(d.isSink, isTrue);
      expect(d.sampleRates, [48000]);
      expect(d.channelMasks, [1]);
      expect(d.channelIndexMasks, [4]);
      expect(d.channelCounts, [2]);
      expect(d.encodings, [1]);
      expect(d.type, AndroidAudioDeviceType.builtInSpeaker);
    });

    test('should accept a null address (boundary)', () {
      final d = AndroidAudioDeviceInfo(
        id: 0,
        productName: 'Mic',
        address: null,
        isSource: true,
        isSink: false,
        sampleRates: const [],
        channelMasks: const [],
        channelIndexMasks: const [],
        channelCounts: const [],
        encodings: const [],
        type: AndroidAudioDeviceType.builtInMic,
      );
      expect(d.address, isNull);
      expect(d.id, 0);
      expect(d.isSource, isTrue);
      expect(d.type, AndroidAudioDeviceType.builtInMic);
    });
  });

  group('AndroidMicrophoneInfo', () {
    test('should store every required field when constructed', () {
      final m = AndroidMicrophoneInfo(
        description: 'desc',
        id: 3,
        type: 1,
        address: 'addr',
        location: AndroidMicrophoneLocation.peripheral,
        group: 2,
        indexInTheGroup: 1,
        position: const [1.0, 2.0, 3.0],
        orientation: const [0.1, 0.2, 0.3],
        frequencyResponse: const [
          [20.0, 20000.0]
        ],
        channelMapping: const [
          [1, 2, 3]
        ],
        sensitivity: -38.5,
        maxSpl: 110.0,
        minSpl: -10.0,
        directionality: AndroidMicrophoneDirectionality.cardioid,
      );
      expect(m.description, 'desc');
      expect(m.id, 3);
      expect(m.type, 1);
      expect(m.address, 'addr');
      expect(m.location, AndroidMicrophoneLocation.peripheral);
      expect(m.group, 2);
      expect(m.indexInTheGroup, 1);
      expect(m.position, [1.0, 2.0, 3.0]);
      expect(m.orientation, [0.1, 0.2, 0.3]);
      expect(m.frequencyResponse, [
        [20.0, 20000.0]
      ]);
      expect(m.channelMapping, [
        [1, 2, 3]
      ]);
      expect(m.sensitivity, -38.5);
      expect(m.maxSpl, 110.0);
      expect(m.minSpl, -10.0);
      expect(m.directionality, AndroidMicrophoneDirectionality.cardioid);
    });
  });

  group('AndroidMicrophoneLocation', () {
    test(
        'should expose exactly four members in declared order when enumerated',
        () {
      expect(AndroidMicrophoneLocation.values.length, 4);
      expect(AndroidMicrophoneLocation.values, [
        AndroidMicrophoneLocation.unknown,
        AndroidMicrophoneLocation.mainBody,
        AndroidMicrophoneLocation.mainBodyMovable,
        AndroidMicrophoneLocation.peripheral,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AndroidMicrophoneLocation.unknown.index, 0);
      expect(AndroidMicrophoneLocation.mainBody.index, 1);
      expect(AndroidMicrophoneLocation.mainBodyMovable.index, 2);
      expect(AndroidMicrophoneLocation.peripheral.index, 3);
    });
  });

  group('AndroidMicrophoneDirectionality', () {
    test(
        'should expose exactly six members in declared order when enumerated',
        () {
      expect(AndroidMicrophoneDirectionality.values.length, 6);
      expect(AndroidMicrophoneDirectionality.values, [
        AndroidMicrophoneDirectionality.unknown,
        AndroidMicrophoneDirectionality.omni,
        AndroidMicrophoneDirectionality.bidirectional,
        AndroidMicrophoneDirectionality.cardioid,
        AndroidMicrophoneDirectionality.hyperCardioid,
        AndroidMicrophoneDirectionality.superCardioid,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AndroidMicrophoneDirectionality.unknown.index, 0);
      expect(AndroidMicrophoneDirectionality.omni.index, 1);
      expect(AndroidMicrophoneDirectionality.superCardioid.index, 5);
    });
  });

  group('AndroidGetAudioDevicesFlags', () {
    test('should expose value 0 for none', () {
      expect(AndroidGetAudioDevicesFlags.none.value, 0);
    });

    test('should expose value 1 for inputs', () {
      expect(AndroidGetAudioDevicesFlags.inputs.value, 1);
    });

    test('should expose value 2 for outputs', () {
      expect(AndroidGetAudioDevicesFlags.outputs.value, 2);
    });

    test(
        'should expose value 3 for all (inputs | outputs)', () {
      expect(AndroidGetAudioDevicesFlags.all.value, 3);
    });

    test('should store the provided value when constructed', () {
      const flags = AndroidGetAudioDevicesFlags(5);
      expect(flags.value, 5);
    });

    test('should return the union value when operator | is applied', () {
      final result =
          AndroidGetAudioDevicesFlags.inputs | AndroidGetAudioDevicesFlags.outputs;
      expect(result.value, 3);
      expect(result, AndroidGetAudioDevicesFlags.all);
    });

    test('should return the intersection value when operator & is applied', () {
      const combined = AndroidGetAudioDevicesFlags(3);
      final result = combined & AndroidGetAudioDevicesFlags.inputs;
      expect(result.value, 1);
    });

    test(
        'should return true when all contains inputs and outputs', () {
      expect(AndroidGetAudioDevicesFlags.all.contains(AndroidGetAudioDevicesFlags.inputs),
          isTrue);
      expect(AndroidGetAudioDevicesFlags.all.contains(AndroidGetAudioDevicesFlags.outputs),
          isTrue);
    });

    test(
        'should return false when inputs contains outputs', () {
      expect(
          AndroidGetAudioDevicesFlags.inputs
              .contains(AndroidGetAudioDevicesFlags.outputs),
          isFalse);
    });

    test('should be equal when two instances have the same value', () {
      const a = AndroidGetAudioDevicesFlags(3);
      const b = AndroidGetAudioDevicesFlags(3);
      expect(a == b, isTrue);
    });

    test('should not be equal when values differ', () {
      const a = AndroidGetAudioDevicesFlags(1);
      const b = AndroidGetAudioDevicesFlags(2);
      expect(a == b, isFalse);
    });

    test('should not be equal to a non-AndroidGetAudioDevicesFlags object', () {
      const a = AndroidGetAudioDevicesFlags(1);
      expect(a == 1, isFalse);
      expect(a == Object(), isFalse);
    });

    test('should share hashCode when values are equal', () {
      const a = AndroidGetAudioDevicesFlags(3);
      const b = AndroidGetAudioDevicesFlags(3);
      expect(a.hashCode, b.hashCode);
      expect(a.hashCode, 3.hashCode);
    });
  });

  group('AndroidKeyEvent', () {
    test('should store every required field when constructed with displayId', () {
      final e = AndroidKeyEvent(
        deviceId: 1,
        source: 2,
        // ignore: deprecated_member_use_from_same_package
        displayId: 5,
        metaState: 3,
        action: 4,
        keyCode: 5,
        scanCode: 6,
        repeatCount: 7,
        flags: 8,
        downTime: 9,
        eventTime: 10,
      );
      expect(e.deviceId, 1);
      expect(e.source, 2);
      // ignore: deprecated_member_use_from_same_package
      expect(e.displayId, 5);
      expect(e.metaState, 3);
      expect(e.action, 4);
      expect(e.keyCode, 5);
      expect(e.scanCode, 6);
      expect(e.repeatCount, 7);
      expect(e.flags, 8);
      expect(e.downTime, 9);
      expect(e.eventTime, 10);
    });

    test('should default displayId to -1 when omitted', () {
      final e = AndroidKeyEvent(
        deviceId: 1,
        source: 2,
        metaState: 3,
        action: 4,
        keyCode: 5,
        scanCode: 6,
        repeatCount: 7,
        flags: 8,
        downTime: 9,
        eventTime: 10,
      );
      // ignore: deprecated_member_use_from_same_package
      expect(e.displayId, -1);
    });
  });

  group('AndroidScoAudioState', () {
    test('should expose the expected index for every named constant', () {
      expect(AndroidScoAudioState.error.index, -1);
      expect(AndroidScoAudioState.disconnected.index, 0);
      expect(AndroidScoAudioState.connected.index, 1);
      expect(AndroidScoAudioState.connecting.index, 2);
    });

    test('should contain exactly four entries in the values map', () {
      expect(AndroidScoAudioState.values.length, 4);
      expect(AndroidScoAudioState.values[-1], same(AndroidScoAudioState.error));
      expect(
          AndroidScoAudioState.values[0], same(AndroidScoAudioState.disconnected));
      expect(
          AndroidScoAudioState.values[1], same(AndroidScoAudioState.connected));
      expect(
          AndroidScoAudioState.values[2], same(AndroidScoAudioState.connecting));
    });

    test('should render a readable string for each member via toString', () {
      expect(AndroidScoAudioState.disconnected.toString(),
          'AndroidScoAudioState{disconnected}');
      expect(AndroidScoAudioState.connected.toString(),
          'AndroidScoAudioState{connected}');
      expect(AndroidScoAudioState.connecting.toString(),
          'AndroidScoAudioState{connecting}');
      // error falls through the switch and keeps the default 'error' label.
      expect(
          AndroidScoAudioState.error.toString(), 'AndroidScoAudioState{error}');
    });
  });

  group('AndroidScoAudioEvent', () {
    test('should store currentState and previousState when constructed', () {
      final e = AndroidScoAudioEvent(
          AndroidScoAudioState.connected, AndroidScoAudioState.disconnected);
      expect(e.currentState, AndroidScoAudioState.connected);
      expect(e.previousState, AndroidScoAudioState.disconnected);
    });

    test('should render both states in toString', () {
      final e = AndroidScoAudioEvent(
          AndroidScoAudioState.connecting, AndroidScoAudioState.error);
      expect(e.toString(),
          'AndroidScoAudioEvent{currentState: ${AndroidScoAudioState.connecting}, previousState: ${AndroidScoAudioState.error}}');
    });
  });

  group('AndroidOnAudioFocusChanged / AndroidOnAudioDevicesChanged typedefs', () {
    test(
        'should be usable as callback variable types and remain invocable', () {
      AndroidAudioFocus? focusSeen;
      List<AndroidAudioDeviceInfo>? devicesSeen;

      AndroidOnAudioFocusChanged focusCb = (focus) {
        focusSeen = focus;
      };
      AndroidOnAudioDevicesChanged devicesCb = (devices) {
        devicesSeen = devices;
      };

      focusCb(AndroidAudioFocus.lossTransient);
      devicesCb(<AndroidAudioDeviceInfo>[_deviceInfo(id: 2)]);

      expect(focusSeen, AndroidAudioFocus.lossTransient);
      expect(devicesSeen, isNotNull);
      expect(devicesSeen!.length, 1);
      expect(devicesSeen!.first.id, 2);

      expect(focusCb, isNotNull);
      expect(devicesCb, isNotNull);
    });
  });
}
