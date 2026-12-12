import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AudioInterruptionType', () {
    test('should expose exactly three members when enumerated', () {
      expect(AudioInterruptionType.values.length, 3);
    });

    test('should order members as pause(0), duck(1), unknown(2)', () {
      expect(AudioInterruptionType.pause.index, 0);
      expect(AudioInterruptionType.duck.index, 1);
      expect(AudioInterruptionType.unknown.index, 2);
    });

    test('should expose pause, duck and unknown as distinct constants', () {
      expect(AudioInterruptionType.pause, same(AudioInterruptionType.pause));
      expect(AudioInterruptionType.duck == AudioInterruptionType.unknown, isFalse);
      expect(AudioInterruptionType.pause == AudioInterruptionType.duck, isFalse);
    });
  });

  group('AudioInterruptionEvent', () {
    test('should store begin=true and the given type when constructed as a begin event', () {
      final event = AudioInterruptionEvent(true, AudioInterruptionType.pause);

      expect(event.begin, isTrue);
      expect(event.type, AudioInterruptionType.pause);
    });

    test('should store begin=false when constructed as an end event', () {
      final event = AudioInterruptionEvent(false, AudioInterruptionType.unknown);

      expect(event.begin, isFalse);
      expect(event.type, AudioInterruptionType.unknown);
    });

    test('should accept the duck type for a beginning interruption', () {
      final event = AudioInterruptionEvent(true, AudioInterruptionType.duck);

      expect(event.begin, isTrue);
      expect(event.type, AudioInterruptionType.duck);
    });

    test('should accept every AudioInterruptionType value through the constructor', () {
      for (final type in AudioInterruptionType.values) {
        final begin = AudioInterruptionEvent(true, type);
        final end = AudioInterruptionEvent(false, type);

        expect(begin.begin, isTrue);
        expect(begin.type, same(type));
        expect(end.begin, isFalse);
        expect(end.type, same(type));
      }
    });
  });

  group('AudioDevice', () {
    AudioDevice buildDevice({
      required String id,
      String name = 'Device',
      bool isInput = false,
      bool isOutput = true,
      AudioDeviceType type = AudioDeviceType.builtInSpeaker,
    }) {
      return AudioDevice(
        id: id,
        name: name,
        isInput: isInput,
        isOutput: isOutput,
        type: type,
      );
    }

    test('should store all fields when constructed as an output-only device', () {
      final device = buildDevice(
        id: 'speaker',
        name: 'Speaker',
        isInput: false,
        isOutput: true,
        type: AudioDeviceType.builtInSpeaker,
      );

      expect(device.id, 'speaker');
      expect(device.name, 'Speaker');
      expect(device.isInput, isFalse);
      expect(device.isOutput, isTrue);
      expect(device.type, AudioDeviceType.builtInSpeaker);
    });

    test('should store input-only flags when constructed as an input device', () {
      final device = buildDevice(
        id: 'mic',
        name: 'Mic',
        isInput: true,
        isOutput: false,
        type: AudioDeviceType.builtInMic,
      );

      expect(device.isInput, isTrue);
      expect(device.isOutput, isFalse);
    });

    test('should allow both isInput and isOutput to be true independently', () {
      // The constructor does not enforce mutual exclusion; both flags are
      // stored verbatim (a wired headset, for example, is both).
      final device = buildDevice(
        id: 'headset',
        isInput: true,
        isOutput: true,
        type: AudioDeviceType.wiredHeadset,
      );

      expect(device.isInput, isTrue);
      expect(device.isOutput, isTrue);
    });

    test('should allow both flags to be false as a boundary case', () {
      final device = buildDevice(
        id: 'none',
        isInput: false,
        isOutput: false,
        type: AudioDeviceType.unknown,
      );

      expect(device.isInput, isFalse);
      expect(device.isOutput, isFalse);
    });

    test('should be equal when ids match even if other fields differ', () {
      // == and hashCode are derived only from id.
      final a = buildDevice(id: '1', name: 'A', isInput: false, isOutput: true,
          type: AudioDeviceType.builtInSpeaker);
      final b = buildDevice(id: '1', name: 'B', isInput: true, isOutput: false,
          type: AudioDeviceType.builtInMic);

      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('should not be equal when ids differ', () {
      final a = buildDevice(id: '1');
      final b = buildDevice(id: '2');

      expect(a == b, isFalse);
    });

    test('should not be equal to a non-AudioDevice object', () {
      final a = buildDevice(id: '1');

      // == short-circuits on non-AudioDevice operands (the operator checks
      // `other is AudioDevice` first); comparing against unrelated types is
      // intentional to verify that graceful behaviour.
      expect(a == '1', isFalse);
      expect(a == 1, isFalse);
    });

    test('should render all fields in toString', () {
      final device = AudioDevice(
        id: 'd1',
        name: 'Speaker',
        isInput: false,
        isOutput: true,
        type: AudioDeviceType.builtInSpeaker,
      );

      expect(device.toString(),
          'AudioDevice(id:d1,name:Speaker,isInput:false,isOutput:true,type:AudioDeviceType.builtInSpeaker)');
    });

    test('should dedupe inside a Set by id only', () {
      final a = buildDevice(id: '1', name: 'A', isInput: false, isOutput: true,
          type: AudioDeviceType.builtInSpeaker);
      final b = buildDevice(id: '1', name: 'B', isInput: true, isOutput: false,
          type: AudioDeviceType.builtInMic);

      expect(<AudioDevice>{a, b}.length, 1);
    });
  });

  group('AudioDeviceType', () {
    test('should expose exactly 34 declared members', () {
      expect(AudioDeviceType.values.length, 34);
    });

    test('should keep unknown at index 0 and remoteSubmix at the last index', () {
      expect(AudioDeviceType.unknown.index, 0);
      expect(AudioDeviceType.remoteSubmix.index, 33);
      expect(AudioDeviceType.values.first, AudioDeviceType.unknown);
      expect(AudioDeviceType.values.last, AudioDeviceType.remoteSubmix);
    });

    test('should expose representative input/output/bluetooth members as non-null', () {
      expect(AudioDeviceType.builtInMic, isNotNull);
      expect(AudioDeviceType.builtInSpeaker, isNotNull);
      expect(AudioDeviceType.bluetoothA2dp, isNotNull);
      expect(AudioDeviceType.bluetoothSco, isNotNull);
      expect(AudioDeviceType.wiredHeadset, isNotNull);
      expect(AudioDeviceType.wiredHeadphones, isNotNull);
      expect(AudioDeviceType.airPlay, isNotNull);
    });

    test('should treat each member as a distinct constant', () {
      expect(AudioDeviceType.builtInMic == AudioDeviceType.builtInSpeaker, isFalse);
      expect(AudioDeviceType.bluetoothA2dp == AudioDeviceType.bluetoothSco, isFalse);
    });
  });

  group('AudioDevicesChangedEvent', () {
    AudioDevice device(String id) => AudioDevice(
          id: id,
          name: id,
          isInput: false,
          isOutput: true,
          type: AudioDeviceType.builtInSpeaker,
        );

    test('should default both device sets to empty when constructed with no args', () {
      final event = AudioDevicesChangedEvent();

      expect(event.devicesAdded, isEmpty);
      expect(event.devicesRemoved, isEmpty);
    });

    test('should store the provided added devices set', () {
      final added = {device('1')};
      final event = AudioDevicesChangedEvent(devicesAdded: added);

      expect(event.devicesAdded, same(added));
      expect(event.devicesRemoved, isEmpty);
    });

    test('should store the provided removed devices set', () {
      final removed = {device('2')};
      final event = AudioDevicesChangedEvent(devicesRemoved: removed);

      expect(event.devicesRemoved, same(removed));
      expect(event.devicesAdded, isEmpty);
    });

    test('should store both added and removed sets simultaneously', () {
      final added = {device('1')};
      final removed = {device('2')};
      final event = AudioDevicesChangedEvent(
        devicesAdded: added,
        devicesRemoved: removed,
      );

      expect(event.devicesAdded.length, 1);
      expect(event.devicesRemoved.length, 1);
      expect(event.devicesAdded.first.id, '1');
      expect(event.devicesRemoved.first.id, '2');
    });

    test('should accept empty sets explicitly as a boundary', () {
      final event = AudioDevicesChangedEvent(
        devicesAdded: const {},
        devicesRemoved: const {},
      );

      expect(event.devicesAdded, isEmpty);
      expect(event.devicesRemoved, isEmpty);
    });

    test('should report a multi-element added set with the expected size', () {
      final added = {device('1'), device('2'), device('3')};
      final event = AudioDevicesChangedEvent(devicesAdded: added);

      expect(event.devicesAdded.length, 3);
    });
  });

  group('AudioSession', () {
    const channel = MethodChannel('com.ryanheise.audio_session');

    setUp(() {
      TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        switch (call.method) {
          case 'getConfiguration':
            // Keep the singleton unconfigured on first access.
            return null;
          case 'setConfiguration':
            return null;
          case 'setActive':
            return true;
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

    // NOTE: AudioSession is a static singleton shared across tests in this
    // file. Every test below asserts state invariants that hold regardless of
    // execution order, so the suite stays green when tests are shuffled or
    // run individually (`flutter test --test-randomize-ordering-seed=random`).
    test('should expose a singleton whose configured state matches its configuration', () async {
      final session = await AudioSession.instance;

      expect(session, isNotNull);
      // Invariant: isConfigured is true exactly while a configuration exists.
      expect(session.isConfigured, session.configuration != null);
    });

    test('should return the same singleton instance across repeated accesses', () async {
      final first = await AudioSession.instance;
      final second = await AudioSession.instance;

      expect(identical(first, second), isTrue);
    });

    test('should expose non-null stream getters on the singleton', () async {
      final session = await AudioSession.instance;

      expect(session.configurationStream,
          isA<Stream<AudioSessionConfiguration>>());
      expect(session.interruptionEventStream,
          isA<Stream<AudioInterruptionEvent>>());
      expect(session.becomingNoisyEventStream, isA<Stream<void>>());
      expect(session.devicesChangedEventStream,
          isA<Stream<AudioDevicesChangedEvent>>());
      expect(session.devicesStream, isA<Stream<Set<AudioDevice>>>());
    });

    test('should mark the session configured and store the configuration after configure completes', () async {
      final session = await AudioSession.instance;
      const config = AudioSessionConfiguration.music();

      await session.configure(config);

      expect(session.isConfigured, isTrue);
      expect(identical(session.configuration, config), isTrue);
      expect(session.androidAudioFocusGainType, config.androidAudioFocusGainType);
      expect(session.androidAudioAttributes, config.androidAudioAttributes);
    });

    test('should complete without throwing when configure is invoked with a default configuration', () async {
      final session = await AudioSession.instance;

      expect(session.configure(const AudioSessionConfiguration()), completes);
    });

    test('should return true when setActive(true) is called on the test host', () async {
      final session = await AudioSession.instance;
      final result = await session.setActive(true);

      expect(result, isTrue);
    });

    test('should return true when setActive(false) is called on the test host', () async {
      final session = await AudioSession.instance;
      final result = await session.setActive(false);

      expect(result, isTrue);
    });

    test('should return an empty device set when no platform audio manager is available', () async {
      final session = await AudioSession.instance;
      final devices = await session.getDevices();

      expect(devices, isEmpty);
      expect(devices, isA<Set<AudioDevice>>());
    });

    test('should respect includeInputs/includeOutputs flags without throwing', () async {
      final session = await AudioSession.instance;

      expect(await session.getDevices(includeInputs: false), isEmpty);
      expect(await session.getDevices(includeOutputs: false), isEmpty);
      expect(await session.getDevices(includeInputs: false, includeOutputs: false),
          isEmpty);
    });
  });
}
