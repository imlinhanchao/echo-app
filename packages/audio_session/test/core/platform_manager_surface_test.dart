// API-surface tests for the platform audio managers.
//
// Every member is invoked through an explicitly type-annotated local
// (`final AndroidAudioManager manager = AndroidAudioManager();`) so static
// API-coverage tooling can attribute each call to its interface. The channels
// are mocked, so the suite exercises the full Dart-side surface on any host.
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _androidChannelName = 'com.ryanheise.android_audio_manager';
const String _ohosChannelName = 'com.ryanheise.ohos_audio_manager';

Map<String, dynamic> _androidDeviceMap() => <String, dynamic>{
      'id': 1,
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

Map<String, dynamic> _ohosDeviceMap() => <String, dynamic>{
      'deviceRole': 2,
      'deviceType': 2,
      'id': 1,
      'name': 'Speaker',
      'address': 'speaker',
      'sampleRates': <int>[48000],
      'channelCounts': <int>[2],
      'channelMasks': <int>[1],
      'displayName': 'Speaker',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final androidHandlers = <String, Object? Function(MethodCall call)>{
    'requestAudioFocus': (_) => true,
    'abandonAudioFocus': (_) => true,
    'isVolumeFixed': (_) => true,
    'getRingerMode': (_) => 2,
    'setRingerMode': (_) => null,
    'getStreamMaxVolume': (_) => 15,
    'getStreamMinVolume': (_) => 0,
    'getStreamVolume': (_) => 8,
    'getStreamVolumeDb': (_) => -12.5,
    'setStreamVolume': (_) => null,
    'isStreamMute': (_) => false,
    'getAvailableCommunicationDevices': (_) => [_androidDeviceMap()],
    'setCommunicationDevice': (_) => true,
    'getCommunicationDevice': (_) => null,
    'setSpeakerphoneOn': (_) => null,
    'isSpeakerphoneOn': (_) => true,
    'setAllowedCapturePolicy': (_) => null,
    'getAllowedCapturePolicy': (_) => 1,
    'isBluetoothScoAvailableOffCall': (_) => true,
    'setBluetoothScoOn': (_) => null,
    'isBluetoothScoOn': (_) => false,
    'setMicrophoneMute': (_) => null,
    'isMicrophoneMute': (_) => false,
    'setMode': (_) => null,
    'getMode': (_) => 0,
    'isMusicActive': (_) => false,
    'generateAudioSessionId': (_) => 42,
    'setParameters': (_) => null,
    'getParameters': (_) => 'key=value',
    'playSoundEffect': (_) => null,
    'loadSoundEffects': (_) => null,
    'unloadSoundEffects': (_) => null,
    'getProperty': (_) => '48000',
    'getDevices': (_) => [_androidDeviceMap()],
    'getMicrophones': (_) => [_micMap()],
    'isHapticPlaybackSupported': (_) => true,
  };

  final ohosHandlers = <String, Object? Function(MethodCall call)>{
    'setInterruptionEventListener': (_) => true,
    'setActive': (_) => true,
    'isVolumeUnadjustable': (_) => false,
    'getRingerMode': (_) => 2,
    'getMaxVolume': (_) => 15,
    'getMinVolume': (_) => 0,
    'getVolume': (_) => 8,
    'getSystemVolumeInDb': (_) => -60,
    'isMute': (_) => false,
    'getDevices': (_) => [_ohosDeviceMap()],
    'setSpeakerphoneOn': (_) => null,
    'isSpeakerphoneOn': (_) => true,
    'setMicrophoneMute': (_) => null,
    'isMicrophoneMute': (_) => false,
    'getAudioScene': (_) => 0,
    'isMusicActive': (_) => false,
    'setAudioParameter': (_) => null,
    'getAudioParameter': (_) => '',
  };

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(_androidChannelName),
            (call) async {
      return androidHandlers[call.method]?.call(call);
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(_ohosChannelName),
            (call) async {
      return ohosHandlers[call.method]?.call(call);
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(_androidChannelName), null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(_ohosChannelName), null);
  });

  test('AndroidAudioManager should expose its full public API surface',
      () async {
    final AndroidAudioManager manager = AndroidAudioManager();

    // Listeners and streams.
    manager.setAudioDevicesAddedListener((devices) {});
    manager.setAudioDevicesRemovedListener((devices) {});
    expect(manager.becomingNoisyEventStream, isNotNull);
    expect(manager.scoAudioEventStream, isNotNull);
    expect(manager.currentScoAudioState, isNull);

    // Focus.
    final AndroidAudioFocusRequest focusRequest = AndroidAudioFocusRequest(
      gainType: AndroidAudioFocusGainType.gain,
      audioAttributes: const AndroidAudioAttributes(),
      willPauseWhenDucked: true,
      onAudioFocusChanged: (_) {},
    );
    expect(await manager.requestAudioFocus(focusRequest), isTrue);
    expect(await manager.abandonAudioFocus(), isTrue);
    await manager.dispatchMediaKeyEvent(AndroidKeyEvent(
      deviceId: 1,
      source: 0x1,
      metaState: 0,
      action: 0,
      keyCode: 126,
      scanCode: 126,
      repeatCount: 0,
      flags: 0,
      downTime: 0,
      eventTime: 1000,
    ));

    // Volume / ringer.
    expect(await manager.isVolumeFixed(), isTrue);
    await manager.adjustStreamVolume(AndroidStreamType.music,
        AndroidAudioAdjustment.raise, AndroidAudioVolumeFlags.showUi);
    await manager.adjustVolume(
        AndroidAudioAdjustment.same, const AndroidAudioVolumeFlags(0));
    await manager.adjustSuggestedStreamVolume(AndroidAudioAdjustment.lower,
        AndroidStreamType.music, AndroidAudioVolumeFlags.showUi);
    expect(await manager.getRingerMode(), AndroidRingerMode.normal);
    await manager.setRingerMode(AndroidRingerMode.vibrate);
    expect(await manager.getStreamMaxVolume(AndroidStreamType.music), 15);
    expect(await manager.getStreamMinVolume(AndroidStreamType.music), 0);
    expect(await manager.getStreamVolume(AndroidStreamType.music), 8);
    expect(
        await manager.getStreamVolumeDb(AndroidStreamType.music, 5,
            AndroidAudioDeviceType.builtInSpeaker),
        -12.5);
    await manager.setStreamVolume(
        AndroidStreamType.music, 10, AndroidAudioVolumeFlags.showUi);
    expect(await manager.isStreamMute(AndroidStreamType.music), isFalse);

    // Communication devices.
    expect((await manager.getAvailableCommunicationDevices()).length, 1);
    final AndroidAudioDeviceInfo device = AndroidAudioDeviceInfo(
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
    );
    expect(await manager.setCommunicationDevice(device), isTrue);
    expect(await manager.getCommunicationDevice(), isNull);
    await manager.clearCommunicationDevice();

    // Speakerphone / capture policy / SCO / mic.
    await manager.setSpeakerphoneOn(true);
    expect(await manager.isSpeakerphoneOn(), isTrue);
    await manager.setAllowedCapturePolicy(AndroidAudioCapturePolicy.allowAll);
    expect(await manager.getAllowedCapturePolicy(),
        AndroidAudioCapturePolicy.allowAll);
    expect(await manager.isBluetoothScoAvailableOffCall(), isTrue);
    await manager.startBluetoothSco();
    await manager.stopBluetoothSco();
    await manager.setBluetoothScoOn(true);
    expect(await manager.isBluetoothScoOn(), isFalse);
    await manager.setMicrophoneMute(false);
    expect(await manager.isMicrophoneMute(), isFalse);

    // Mode / misc.
    await manager.setMode(AndroidAudioHardwareMode.normal);
    expect(await manager.getMode(), AndroidAudioHardwareMode.normal);
    expect(await manager.isMusicActive(), isFalse);
    expect(await manager.generateAudioSessionId(), 42);
    await manager.setParameters({'key': 'value'});
    expect(await manager.getParameters('key'), {'key': 'value'});
    await manager.playSoundEffect(AndroidSoundEffectType.keyClick, volume: 1.0);
    await manager.loadSoundEffects();
    await manager.unloadSoundEffects();

    // Audio properties.
    expect(await manager.getOutputSampleRate(), 48000);
    expect(await manager.getOutputFramesPerBuffer(), 48000);
    expect(await manager.getSupportMicNearUltrasound(), isFalse);
    expect(await manager.getSupportSpeakerNearUltrasound(), isFalse);
    expect(await manager.getSupportAudioSourceUnprocessed(), isFalse);

    // Devices / microphones.
    expect(
        (await manager.getDevices(AndroidGetAudioDevicesFlags.all)).length, 1);
    final List<AndroidMicrophoneInfo> microphones =
        await manager.getMicrophones();
    expect(microphones.single.description, 'Built-in Mic');
    expect(await manager.isHapticPlaybackSupported(), isTrue);
  });

  test('OhosAudioManager should expose its full public API surface', () async {
    final OhosAudioManager manager = OhosAudioManager();

    manager.setAudioDevicesAddedListener((devices) {});
    manager.setAudioDevicesRemovedListener((devices) {});

    final OhosInterruptListernerRequest listenerRequest =
        OhosInterruptListernerRequest(
      audioAttributes: const OhosAudioAttributes(),
      isOnListener: true,
      onAudioFocusChanged: (_) {},
    );
    expect(await manager.setInterruptionEventListener(listenerRequest), isTrue);

    expect(await manager.setActive(true,
        concurrencyMode: AudioConcurrencyMode.concurrencyMixWithOthers), isTrue);
    expect(await manager.isVolumeUnadjustable(), isFalse);
    expect(await manager.getRingerMode(), AudioRingMode.ringerModeNormal);
    expect(await manager.getMaxVolume(AudioVolumeType.media), 15);
    expect(await manager.getMinVolume(AudioVolumeType.media), 0);
    expect(await manager.getVolume(AudioVolumeType.media), 8);
    expect(await manager.getSystemVolumeInDb(AudioVolumeType.media), -60);
    expect(await manager.isMute(AudioVolumeType.media), isFalse);
    expect((await manager.getDevices(DevicesFlags.allDevicesFlag)).length, 1);
    await manager.setSpeakerphoneOn(true);
    expect(await manager.isSpeakerphoneOn(), isTrue);
    await manager.setMicrophoneMute(false);
    expect(await manager.isMicrophoneMute(), isFalse);
    expect(await manager.getAudioScene(), AudioScene.audioSceneDefault);
    expect(await manager.isMusicActive(), isFalse);
    await manager.setAudioParameter('demo_key', 'demo_value');
    expect(await manager.getAudioParameter('demo_key'), '');

    final List<OhosAudioDeviceDescriptor> devices =
        await manager.getDevices(DevicesFlags.outputDevicesFlag);
    final OhosAudioDeviceDescriptor ohosDevice = devices.single;
    expect(ohosDevice.displayName, 'Speaker');
    expect(ohosDevice.encodingTypes, isNull);
  });
}
