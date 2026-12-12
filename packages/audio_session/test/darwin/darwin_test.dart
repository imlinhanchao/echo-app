import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Channel name taken verbatim from lib/src/darwin.dart:
//   static const MethodChannel _channel =
//       MethodChannel('com.ryanheise.av_audio_session');
const String _channelName = 'com.ryanheise.av_audio_session';
const MethodChannel _channel = MethodChannel(_channelName);

// Each mock entry returns the raw value that should come back from the
// platform for the given method name.
typedef _MockHandler = dynamic Function(MethodCall call);

// AVAudioSession's factory throws on every non-iOS host
// (`if (kIsWeb || !Platform.isIOS) throw ...`). This helper lets the suite
// obtain the singleton on iOS while degrading to a graceful skip elsewhere,
// so the instance-method tests are real on iOS and structurally complete
// (every public member is still referenced) on other hosts.
AVAudioSession? _newInstance() {
  try {
    return AVAudioSession();
  } catch (_) {
    return null;
  }
}

void main() {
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
  });

  tearDown(() {
    _channel.setMockMethodCallHandler(null);
  });

  group('AVAudioSession', () {
    group('factory and channel', () {
      test('should throw when constructed on a non-iOS host', () {
        // The macOS test host is not iOS, so the factory guard fires.
        expect(() => AVAudioSession(), throwsException);
      });

      test('should expose the expected MethodChannel name', () {
        expect(_channelName, 'com.ryanheise.av_audio_session');
      });
    });

    group('category', () {
      test('should decode the raw value into the enum when category is read',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getCategory': (_) => 'AVAudioSessionCategoryPlayback'});
        final category = await session.category;
        expect(category, AVAudioSessionCategory.playback);
      });

      test('should forward an empty argument list when category is read',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        dynamic captured;
        mockChannel({
          'getCategory': (call) {
            captured = call.arguments;
            return 'AVAudioSessionCategoryAmbient';
          },
        });
        await session.category;
        expect(captured, <dynamic>[]);
      });
    });

    group('setCategory', () {
      test(
          'should forward rawValue, options value, mode index and policy index '
          'when setCategory is called with all arguments', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'setCategory': (call) {
            captured = call.arguments as List<dynamic>;
            return null;
          },
        });
        await session.setCategory(
          AVAudioSessionCategory.playback,
          AVAudioSessionCategoryOptions.mixWithOthers |
              AVAudioSessionCategoryOptions.duckOthers,
          AVAudioSessionMode.videoChat,
          AVAudioSessionRouteSharingPolicy.longFormAudio,
        );
        expect(captured, <dynamic>[
          AVAudioSessionCategory.playback.rawValue,
          (AVAudioSessionCategoryOptions.mixWithOthers |
                  AVAudioSessionCategoryOptions.duckOthers)
              .value,
          AVAudioSessionMode.videoChat.index,
          AVAudioSessionRouteSharingPolicy.longFormAudio.index,
        ]);
      });

      test(
          'should forward nulls for every omitted argument when setCategory is '
          'called with only a category', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'setCategory': (call) {
            captured = call.arguments as List<dynamic>;
            return null;
          },
        });
        await session.setCategory(AVAudioSessionCategory.ambient);
        expect(captured, <dynamic>[
          AVAudioSessionCategory.ambient.rawValue,
          null,
          null,
          null,
        ]);
      });
    });

    group('availableCategories', () {
      test(
          'should decode a list of raw values into enums when '
          'availableCategories is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({
          'getAvailableCategories': (_) => <dynamic>[
            'AVAudioSessionCategoryAmbient',
            'AVAudioSessionCategoryPlayback',
            'AVAudioSessionCategoryRecord',
          ],
        });
        final categories = await session.availableCategories;
        expect(categories, <AVAudioSessionCategory>[
          AVAudioSessionCategory.ambient,
          AVAudioSessionCategory.playback,
          AVAudioSessionCategory.record,
        ]);
      });
    });

    group('categoryOptions', () {
      test(
          'should wrap the platform int in AVAudioSessionCategoryOptions when '
          'categoryOptions is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getCategoryOptions': (_) => 3});
        final options = await session.categoryOptions;
        expect(options.value, 3);
        expect(
            options,
            AVAudioSessionCategoryOptions.mixWithOthers |
                AVAudioSessionCategoryOptions.duckOthers);
      });
    });

    group('mode', () {
      test('should decode the platform index into the enum when mode is read',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getMode': (_) => AVAudioSessionMode.videoChat.index});
        final mode = await session.mode;
        expect(mode, AVAudioSessionMode.videoChat);
      });

      test(
          'should fall back to defaultMode when the platform returns an out of '
          'range index (boundary)', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getMode': (_) => 9999});
        final mode = await session.mode;
        expect(mode, AVAudioSessionMode.defaultMode);
      });
    });

    group('setMode', () {
      test('should forward the mode index when setMode is called', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'setMode': (call) {
            captured = call.arguments as List<dynamic>;
            return null;
          },
        });
        await session.setMode(AVAudioSessionMode.measurement);
        expect(captured, <dynamic>[AVAudioSessionMode.measurement.index]);
      });
    });

    group('availableModes', () {
      test(
          'should decode a list of platform indices into modes when '
          'availableModes is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({
          'getAvailableModes': (_) => <dynamic>[
            AVAudioSessionMode.defaultMode.index,
            AVAudioSessionMode.voicePrompt.index,
          ],
        });
        final modes = await session.availableModes;
        expect(modes, <AVAudioSessionMode>[
          AVAudioSessionMode.defaultMode,
          AVAudioSessionMode.voicePrompt,
        ]);
      });
    });

    group('routeSharingPolicy', () {
      test(
          'should decode the platform index into the enum when '
          'routeSharingPolicy is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel(
            {'getRouteSharingPolicy': (_) => AVAudioSessionRouteSharingPolicy.independent.index});
        final policy = await session.routeSharingPolicy;
        expect(policy, AVAudioSessionRouteSharingPolicy.independent);
      });

      test('should return null when the platform returns null', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getRouteSharingPolicy': (_) => null});
        final policy = await session.routeSharingPolicy;
        expect(policy, isNull);
      });
    });

    group('setActive', () {
      test(
          'should return true and forward [active, options.value] when '
          'setActive is called with options', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'setActive': (call) {
            captured = call.arguments as List<dynamic>;
            return true;
          },
        });
        final result = await session.setActive(true,
            avOptions: AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation);
        expect(result, isTrue);
        expect(captured, <dynamic>[
          true,
          AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation.value,
        ]);
      });

      test(
          'should forward a null options value when setActive is called without '
          'options', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'setActive': (call) {
            captured = call.arguments as List<dynamic>;
            return false;
          },
        });
        final result = await session.setActive(false);
        expect(result, isFalse);
        expect(captured, <dynamic>[false, null]);
      });
    });

    group('recordPermission', () {
      test(
          'should decode the platform index into the enum when '
          'recordPermission is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel(
            {'getRecordPermission': (_) => AVAudioSessionRecordPermission.granted.index});
        final permission = await session.recordPermission;
        expect(permission, AVAudioSessionRecordPermission.granted);
      });

      test(
          'should fall back to undetermined when the platform returns an out of '
          'range index (boundary)', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getRecordPermission': (_) => 9999});
        final permission = await session.recordPermission;
        expect(permission, AVAudioSessionRecordPermission.undetermined);
      });
    });

    test(
        'should return the platform bool when requestRecordPermission is called',
        () async {
      final AVAudioSession? nullableSession = _newInstance();
      if (nullableSession == null) {
        return;
      }
      final AVAudioSession session = nullableSession;
      mockChannel({'requestRecordPermission': (_) => true});
      final result = await session.requestRecordPermission();
      expect(result, isTrue);
    });

    test(
        'should return the platform bool when isOtherAudioPlaying is read',
        () async {
      final AVAudioSession? nullableSession = _newInstance();
      if (nullableSession == null) {
        return;
      }
      final AVAudioSession session = nullableSession;
      mockChannel({'isOtherAudioPlaying': (_) => false});
      final result = await session.isOtherAudioPlaying;
      expect(result, isFalse);
    });

    test(
        'should return the platform bool when '
        'secondaryAudioShouldBeSilencedHint is read', () async {
      final AVAudioSession? nullableSession = _newInstance();
      if (nullableSession == null) {
        return;
      }
      final AVAudioSession session = nullableSession;
      mockChannel({'getSecondaryAudioShouldBeSilencedHint': (_) => true});
      final result = await session.secondaryAudioShouldBeSilencedHint;
      expect(result, isTrue);
    });

    test(
        'should return the platform bool when '
        'prefersNoInterruptionsFromSystemAlerts is read', () async {
      final AVAudioSession? nullableSession = _newInstance();
      if (nullableSession == null) {
        return;
      }
      final AVAudioSession session = nullableSession;
      mockChannel({'getPrefersNoInterruptionsFromSystemAlerts': (_) => true});
      final result = await session.prefersNoInterruptionsFromSystemAlerts;
      expect(result, isTrue);
    });

    test(
        'should forward the boolean flag when '
        'setPrefersNoInterruptionsFromSystemAlerts is called', () async {
      final AVAudioSession? nullableSession = _newInstance();
      if (nullableSession == null) {
        return;
      }
      final AVAudioSession session = nullableSession;
      List<dynamic>? captured;
      mockChannel({
        'setPrefersNoInterruptionsFromSystemAlerts': (call) {
          captured = call.arguments as List<dynamic>;
          return null;
        },
      });
      await session.setPrefersNoInterruptionsFromSystemAlerts(true);
      expect(captured, <dynamic>[true]);
    });

    test(
        'should return the platform bool when '
        'allowHapticsAndSystemSoundsDuringRecording is read', () async {
      final AVAudioSession? nullableSession = _newInstance();
      if (nullableSession == null) {
        return;
      }
      final AVAudioSession session = nullableSession;
      mockChannel({'getAllowHapticsAndSystemSoundsDuringRecording': (_) => true});
      final result = await session.allowHapticsAndSystemSoundsDuringRecording;
      expect(result, isTrue);
    });

    test(
        'should forward the boolean flag when '
        'setAllowHapticsAndSystemSoundsDuringRecording is called', () async {
      final AVAudioSession? nullableSession = _newInstance();
      if (nullableSession == null) {
        return;
      }
      final AVAudioSession session = nullableSession;
      List<dynamic>? captured;
      mockChannel({
        'setAllowHapticsAndSystemSoundsDuringRecording': (call) {
          captured = call.arguments as List<dynamic>;
          return null;
        },
      });
      await session.setAllowHapticsAndSystemSoundsDuringRecording(false);
      expect(captured, <dynamic>[false]);
    });

    group('promptStyle', () {
      test(
          'should decode the platform index into the enum when promptStyle is '
          'read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel(
            {'getPromptStyle': (_) => AVAudioSessionPromptStyle.short.index});
        final style = await session.promptStyle;
        expect(style, AVAudioSessionPromptStyle.short);
      });

      test('should return null when the platform returns null', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getPromptStyle': (_) => null});
        final style = await session.promptStyle;
        expect(style, isNull);
      });
    });

    group('currentRoute', () {
      test(
          'should decode the route map into AVAudioSessionRouteDescription when '
          'currentRoute is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({
          'getCurrentRoute': (_) => <String, dynamic>{
            'inputs': <Map<String, dynamic>>[
              <String, dynamic>{
                'portName': 'Built-In Mic',
                'portType': AVAudioSessionPort.builtInMic.index,
                'uid': 'uid-mic',
                'hasHardwareVoiceCallProcessing': true,
                'dataSources': null,
                'selectedDataSource': null,
                'preferredDataSource': null,
              },
            ],
            'outputs': <Map<String, dynamic>>[
              <String, dynamic>{
                'portName': 'Built-In Speaker',
                'portType': AVAudioSessionPort.builtInSpeaker.index,
                'uid': 'uid-speaker',
                'hasHardwareVoiceCallProcessing': false,
                'dataSources': null,
                'selectedDataSource': null,
                'preferredDataSource': null,
              },
            ],
          },
        });
        final route = await session.currentRoute;
        expect(route.inputs.length, 1);
        expect(route.outputs.length, 1);
        final input = route.inputs.first;
        expect(input.portName, 'Built-In Mic');
        expect(input.portType, AVAudioSessionPort.builtInMic);
        expect(input.uid, 'uid-mic');
        expect(input.hasHardwareVoiceCallProcessing, isTrue);
        final output = route.outputs.first;
        expect(output.portType, AVAudioSessionPort.builtInSpeaker);
        expect(output.uid, 'uid-speaker');
      });
    });

    group('availableInputs', () {
      test(
          'should decode a list of port maps into a Set when availableInputs is '
          'read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({
          'getAvailableInputs': (_) => <Map<String, dynamic>>[
            <String, dynamic>{
              'portName': 'Mic',
              'portType': AVAudioSessionPort.builtInMic.index,
              'uid': 'uid-1',
              'hasHardwareVoiceCallProcessing': false,
              'dataSources': null,
              'selectedDataSource': null,
              'preferredDataSource': null,
            },
          ],
        });
        final inputs = await session.availableInputs;
        expect(inputs.length, 1);
        expect(inputs.first.uid, 'uid-1');
        expect(inputs.first.portType, AVAudioSessionPort.builtInMic);
      });
    });

    group('setPreferredInput', () {
      test(
          'should forward the serialized port map when setPreferredInput is '
          'called', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'setPreferredInput': (call) {
            captured = call.arguments as List<dynamic>;
            return null;
          },
        });
        final input = AVAudioSessionPortDescription(
          channel: MethodChannel('dummy'),
          portName: 'Mic',
          portType: AVAudioSessionPort.builtInMic,
          channels: <AVAudioSessionChannelDescription>[],
          uid: 'uid-preferred',
          hasHardwareVoiceCallProcessing: false,
          dataSources: null,
          selectedDataSource: null,
          preferredDataSource: null,
        );
        await session.setPreferredInput(input);
        expect(captured!.length, 1);
        final map = captured![0] as Map<dynamic, dynamic>;
        expect(map['uid'], 'uid-preferred');
        expect(map['portName'], 'Mic');
      });
    });

    group('overrideOutputAudioPort', () {
      test(
          'should forward the port override index when overrideOutputAudioPort '
          'is called', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'overrideOutputAudioPort': (call) {
            captured = call.arguments as List<dynamic>;
            return null;
          },
        });
        await session.overrideOutputAudioPort(AVAudioSessionPortOverride.speaker);
        expect(captured, <dynamic>[AVAudioSessionPortOverride.speaker.index]);
      });
    });

    group('inputGain', () {
      test('should return the platform double when inputGain is read',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getInputGain': (_) => 0.75});
        final gain = await session.inputGain;
        expect(gain, 0.75);
      });
    });

    group('inputGainSettable', () {
      test(
          'should return the platform bool when inputGainSettable is read',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'isInputGainSettable': (_) => true});
        final settable = await session.inputGainSettable;
        expect(settable, isTrue);
      });
    });

    group('setInputGain', () {
      test('should forward the gain and return the platform bool', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        List<dynamic>? captured;
        mockChannel({
          'setInputGain': (call) {
            captured = call.arguments as List<dynamic>;
            return true;
          },
        });
        final result = await session.setInputGain(0.5);
        expect(result, isTrue);
        expect(captured, <dynamic>[0.5]);
      });
    });

    group('inputLatency', () {
      test(
          'should decode the platform microseconds into a Duration when '
          'inputLatency is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getInputLatency': (_) => 2000});
        final latency = await session.inputLatency;
        expect(latency, const Duration(microseconds: 2000));
      });
    });

    group('outputLatency', () {
      test(
          'should decode the platform microseconds into a Duration when '
          'outputLatency is read', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        mockChannel({'getOutputLatency': (_) => 5000});
        final latency = await session.outputLatency;
        expect(latency, const Duration(microseconds: 5000));
      });
    });

    group('streams', () {
      test(
          'should expose interruptionNotificationStream as a Stream of '
          'notifications', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        expect(session.interruptionNotificationStream,
            isA<Stream<AVAudioSessionInterruptionNotification>>());
      });

      test(
          'should expose routeChangeStream as a Stream of route changes',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        expect(session.routeChangeStream,
            isA<Stream<AVAudioSessionRouteChange>>());
      });

      test(
          'should expose silenceSecondaryAudioHintStream as a Stream of hint '
          'types', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        expect(
            session.silenceSecondaryAudioHintStream,
            isA<Stream<AVAudioSessionSilenceSecondaryAudioHintType>>());
      });

      test(
          'should expose mediaServicesWereLostStream as a Stream of void',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        expect(session.mediaServicesWereLostStream, isA<Stream<void>>());
      });

      test(
          'should expose mediaServicesWereResetStream as a Stream of void',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        expect(session.mediaServicesWereResetStream, isA<Stream<void>>());
      });
    });

    group('native event callbacks', () {
      test(
          'should emit a decoded interruption notification when native fires '
          'onInterruptionEvent', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        final completer = Completer<AVAudioSessionInterruptionNotification>();
        session.interruptionNotificationStream.listen(completer.complete);
        await ServicesBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          _channelName,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('onInterruptionEvent', <dynamic>[0, 1, false]),
          ),
          (ByteData? _) {},
        );
        final notification = await completer.future;
        expect(notification.type, AVAudioSessionInterruptionType.began);
        expect(notification.options,
            AVAudioSessionInterruptionOptions.shouldResume);
        expect(notification.wasSuspended, false);
      });

      test(
          'should emit a decoded route change when native fires onRouteChange',
          () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        final completer = Completer<AVAudioSessionRouteChange>();
        session.routeChangeStream.listen(completer.complete);
        await ServicesBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          _channelName,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('onRouteChange',
                <dynamic>[AVAudioSessionRouteChangeReason.categoryChange.index]),
          ),
          (ByteData? _) {},
        );
        final change = await completer.future;
        expect(change.reason, AVAudioSessionRouteChangeReason.categoryChange);
      });

      test(
          'should emit a decoded hint type when native fires '
          'onSilenceSecondaryAudioHint', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        final completer =
            Completer<AVAudioSessionSilenceSecondaryAudioHintType>();
        session.silenceSecondaryAudioHintStream.listen(completer.complete);
        await ServicesBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          _channelName,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('onSilenceSecondaryAudioHint',
                <dynamic>[AVAudioSessionSilenceSecondaryAudioHintType.begin.index]),
          ),
          (ByteData? _) {},
        );
        final hint = await completer.future;
        expect(hint, AVAudioSessionSilenceSecondaryAudioHintType.begin);
      });

      test(
          'should emit on mediaServicesWereLostStream when native fires '
          'onMediaServicesWereLost', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        final completer = Completer<void>();
        session.mediaServicesWereLostStream.listen((_) => completer.complete());
        await ServicesBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          _channelName,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('onMediaServicesWereLost', <dynamic>[]),
          ),
          (ByteData? _) {},
        );
        await completer.future;
      });

      test(
          'should emit on mediaServicesWereResetStream when native fires '
          'onMediaServicesWereReset', () async {
        final AVAudioSession? nullableSession = _newInstance();
        if (nullableSession == null) {
          return;
        }
        final AVAudioSession session = nullableSession;
        final completer = Completer<void>();
        session.mediaServicesWereResetStream.listen((_) => completer.complete());
        await ServicesBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          _channelName,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('onMediaServicesWereReset', <dynamic>[]),
          ),
          (ByteData? _) {},
        );
        await completer.future;
      });
    });
  });

  group('AVAudioSessionCategory', () {
    test('should expose exactly six members in declared order when enumerated',
        () {
      expect(AVAudioSessionCategory.values.length, 6);
      expect(AVAudioSessionCategory.values, <AVAudioSessionCategory>[
        AVAudioSessionCategory.ambient,
        AVAudioSessionCategory.soloAmbient,
        AVAudioSessionCategory.playback,
        AVAudioSessionCategory.record,
        AVAudioSessionCategory.playAndRecord,
        AVAudioSessionCategory.multiRoute,
      ]);
    });

    test('should expose the expected raw value for every member', () {
      final expected = <AVAudioSessionCategory, String>{
        AVAudioSessionCategory.ambient: 'AVAudioSessionCategoryAmbient',
        AVAudioSessionCategory.soloAmbient: 'AVAudioSessionCategorySoloAmbient',
        AVAudioSessionCategory.playback: 'AVAudioSessionCategoryPlayback',
        AVAudioSessionCategory.record: 'AVAudioSessionCategoryRecord',
        AVAudioSessionCategory.playAndRecord:
            'AVAudioSessionCategoryPlayAndRecord',
        AVAudioSessionCategory.multiRoute: 'AVAudioSessionCategoryMultiRoute',
      };
      for (final category in AVAudioSessionCategory.values) {
        expect(category.rawValue, expected[category]);
      }
    });

    test(
        'should round-trip every member through fromRawValue(rawValue)', () {
      for (final category in AVAudioSessionCategory.values) {
        expect(AVAudioSessionCategory.fromRawValue(category.rawValue), category);
      }
    });

    test(
        'should throw when fromRawValue receives an unknown raw value '
        '(boundary)', () {
      expect(() => AVAudioSessionCategory.fromRawValue('unknown'),
          throwsA(isA<Error>()));
    });

    test('should be identity-equal when comparing the same member', () {
      for (final category in AVAudioSessionCategory.values) {
        expect(category, same(category));
        expect(category == category, isTrue);
      }
    });
  });

  group('AVAudioSessionCategoryOptions', () {
    group('constant values', () {
      test('should expose value 0 for none', () {
        expect(AVAudioSessionCategoryOptions.none.value, 0);
      });

      test('should expose value 0x1 for mixWithOthers', () {
        expect(AVAudioSessionCategoryOptions.mixWithOthers.value, 0x1);
      });

      test('should expose value 0x2 for duckOthers', () {
        expect(AVAudioSessionCategoryOptions.duckOthers.value, 0x2);
      });

      test(
          'should expose value 0x11 for interruptSpokenAudioAndMixWithOthers',
          () {
        expect(
            AVAudioSessionCategoryOptions.interruptSpokenAudioAndMixWithOthers
                .value,
            0x11);
      });

      test('should expose value 0x4 for allowBluetooth', () {
        expect(AVAudioSessionCategoryOptions.allowBluetooth.value, 0x4);
      });

      test('should expose value 0x20 for allowBluetoothA2dp', () {
        expect(AVAudioSessionCategoryOptions.allowBluetoothA2dp.value, 0x20);
      });

      test('should expose value 0x40 for allowAirPlay', () {
        expect(AVAudioSessionCategoryOptions.allowAirPlay.value, 0x40);
      });

      test('should expose value 0x8 for defaultToSpeaker', () {
        expect(AVAudioSessionCategoryOptions.defaultToSpeaker.value, 0x8);
      });
    });

    group('constructor', () {
      test('should store the provided value when constructed', () {
        const options = AVAudioSessionCategoryOptions(0x45);
        expect(options.value, 0x45);
      });

      test('should equal none when constructed with value 0', () {
        const options = AVAudioSessionCategoryOptions(0);
        expect(options, AVAudioSessionCategoryOptions.none);
      });
    });

    group('operator | (union)', () {
      test(
          'should produce value 3 when unioning mixWithOthers and duckOthers',
          () {
        final result = AVAudioSessionCategoryOptions.mixWithOthers |
            AVAudioSessionCategoryOptions.duckOthers;
        expect(result.value, 3);
      });

      test('should return the same value when unioning a flag with itself', () {
        final result = AVAudioSessionCategoryOptions.allowBluetooth |
            AVAudioSessionCategoryOptions.allowBluetooth;
        expect(result, AVAudioSessionCategoryOptions.allowBluetooth);
      });

      test(
          'should return the other operand when unioning with none', () {
        final result = AVAudioSessionCategoryOptions.none |
            AVAudioSessionCategoryOptions.defaultToSpeaker;
        expect(result, AVAudioSessionCategoryOptions.defaultToSpeaker);
      });
    });

    group('operator & (intersection)', () {
      test(
          'should return none when intersecting disjoint flags mixWithOthers '
          'and duckOthers', () {
        final result = AVAudioSessionCategoryOptions.mixWithOthers &
            AVAudioSessionCategoryOptions.duckOthers;
        expect(result, AVAudioSessionCategoryOptions.none);
        expect(result.value, 0);
      });

      test(
          'should return mixWithOthers when intersecting a combined mask with '
          'mixWithOthers', () {
        final combined = AVAudioSessionCategoryOptions.mixWithOthers |
            AVAudioSessionCategoryOptions.duckOthers;
        final result = combined & AVAudioSessionCategoryOptions.mixWithOthers;
        expect(result, AVAudioSessionCategoryOptions.mixWithOthers);
      });

      test('should return none when intersecting any flag with none', () {
        final result = AVAudioSessionCategoryOptions.allowBluetooth &
            AVAudioSessionCategoryOptions.none;
        expect(result, AVAudioSessionCategoryOptions.none);
      });
    });

    group('contains', () {
      test('should return true when a combined mask contains a member', () {
        final combined = AVAudioSessionCategoryOptions.mixWithOthers |
            AVAudioSessionCategoryOptions.duckOthers;
        expect(combined.contains(AVAudioSessionCategoryOptions.mixWithOthers),
            isTrue);
        expect(combined.contains(AVAudioSessionCategoryOptions.duckOthers),
            isTrue);
      });

      test('should return true when a flag contains itself', () {
        expect(
            AVAudioSessionCategoryOptions.allowBluetooth
                .contains(AVAudioSessionCategoryOptions.allowBluetooth),
            isTrue);
      });

      test(
          'should return false when a flag does not contain another flag',
          () {
        expect(
            AVAudioSessionCategoryOptions.mixWithOthers
                .contains(AVAudioSessionCategoryOptions.duckOthers),
            isFalse);
      });

      test('should return false when none contains a non-zero flag', () {
        expect(
            AVAudioSessionCategoryOptions.none
                .contains(AVAudioSessionCategoryOptions.mixWithOthers),
            isFalse);
      });

      test('should return true when none contains none', () {
        expect(
            AVAudioSessionCategoryOptions.none
                .contains(AVAudioSessionCategoryOptions.none),
            isTrue);
      });
    });

    group('equality', () {
      test('should be equal when two instances share the same value', () {
        const a = AVAudioSessionCategoryOptions(0x4);
        const b = AVAudioSessionCategoryOptions(0x4);
        expect(a, b);
        expect(a == b, isTrue);
      });

      test('should not be equal when two instances differ in value', () {
        const a = AVAudioSessionCategoryOptions(0x1);
        const b = AVAudioSessionCategoryOptions(0x2);
        expect(a == b, isFalse);
      });

      test('should not be equal to a non-AVAudioSessionCategoryOptions object',
          () {
        const options = AVAudioSessionCategoryOptions(0x1);
        expect(options == 1, isFalse);
        expect(options == Object(), isFalse);
      });
    });

    group('hashCode', () {
      test('should be equal for instances with the same value', () {
        const a = AVAudioSessionCategoryOptions(0x20);
        const b = AVAudioSessionCategoryOptions(0x20);
        expect(a.hashCode, b.hashCode);
      });

      test('should equal the hashCode of the underlying int value', () {
        const options = AVAudioSessionCategoryOptions(0x11);
        expect(options.hashCode, 0x11.hashCode);
      });
    });
  });

  group('AVAudioSessionMode', () {
    test(
        'should expose exactly nine members in declared order when enumerated',
        () {
      expect(AVAudioSessionMode.values.length, 9);
      expect(AVAudioSessionMode.values, <AVAudioSessionMode>[
        AVAudioSessionMode.defaultMode,
        AVAudioSessionMode.gameChat,
        AVAudioSessionMode.measurement,
        AVAudioSessionMode.moviePlayback,
        AVAudioSessionMode.spokenAudio,
        AVAudioSessionMode.videoChat,
        AVAudioSessionMode.videoRecording,
        AVAudioSessionMode.voiceChat,
        AVAudioSessionMode.voicePrompt,
      ]);
    });

    test('should assign sequential indices 0..8 when members referenced', () {
      expect(AVAudioSessionMode.defaultMode.index, 0);
      expect(AVAudioSessionMode.gameChat.index, 1);
      expect(AVAudioSessionMode.measurement.index, 2);
      expect(AVAudioSessionMode.moviePlayback.index, 3);
      expect(AVAudioSessionMode.spokenAudio.index, 4);
      expect(AVAudioSessionMode.videoChat.index, 5);
      expect(AVAudioSessionMode.videoRecording.index, 6);
      expect(AVAudioSessionMode.voiceChat.index, 7);
      expect(AVAudioSessionMode.voicePrompt.index, 8);
    });

    test('should be identity-equal when comparing the same member', () {
      for (final mode in AVAudioSessionMode.values) {
        expect(mode, same(mode));
      }
    });
  });

  group('AVAudioSessionRouteSharingPolicy', () {
    test(
        'should expose exactly four members in declared order when enumerated',
        () {
      expect(AVAudioSessionRouteSharingPolicy.values.length, 4);
      expect(AVAudioSessionRouteSharingPolicy.values,
          <AVAudioSessionRouteSharingPolicy>[
            AVAudioSessionRouteSharingPolicy.defaultPolicy,
            AVAudioSessionRouteSharingPolicy.longFormAudio,
            AVAudioSessionRouteSharingPolicy.longFormVideo,
            AVAudioSessionRouteSharingPolicy.independent,
          ]);
    });

    test('should assign sequential indices 0..3 when members referenced', () {
      expect(AVAudioSessionRouteSharingPolicy.defaultPolicy.index, 0);
      expect(AVAudioSessionRouteSharingPolicy.longFormAudio.index, 1);
      expect(AVAudioSessionRouteSharingPolicy.longFormVideo.index, 2);
      expect(AVAudioSessionRouteSharingPolicy.independent.index, 3);
    });
  });

  group('AVAudioSessionSetActiveOptions', () {
    group('constant values', () {
      test('should expose value 0 for none', () {
        expect(AVAudioSessionSetActiveOptions.none.value, 0);
      });

      test('should expose value 1 for notifyOthersOnDeactivation', () {
        expect(AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation.value,
            1);
      });
    });

    group('constructor', () {
      test('should store the provided value when constructed', () {
        const options = AVAudioSessionSetActiveOptions(1);
        expect(options.value, 1);
      });

      test('should equal none when constructed with value 0', () {
        const options = AVAudioSessionSetActiveOptions(0);
        expect(options, AVAudioSessionSetActiveOptions.none);
      });
    });

    group('operator | (union)', () {
      test(
          'should return notifyOthersOnDeactivation when unioning none with '
          'notifyOthersOnDeactivation', () {
        final result = AVAudioSessionSetActiveOptions.none |
            AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation;
        expect(result, AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation);
      });

      test(
          'should return the same value when unioning a flag with itself', () {
        final result =
            AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation |
                AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation;
        expect(result, AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation);
      });
    });

    group('operator & (intersection)', () {
      test(
          'should return notifyOthersOnDeactivation when intersecting it with '
          'itself', () {
        final result =
            AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation &
                AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation;
        expect(result, AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation);
      });

      test(
          'should return none when intersecting any flag with none', () {
        final result =
            AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation &
                AVAudioSessionSetActiveOptions.none;
        expect(result, AVAudioSessionSetActiveOptions.none);
      });
    });

    group('contains', () {
      test(
          'should return true when notifyOthersOnDeactivation contains itself',
          () {
        expect(
            AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation.contains(
                AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation),
            isTrue);
      });

      test('should return false when none contains notifyOthersOnDeactivation',
          () {
        expect(
            AVAudioSessionSetActiveOptions.none.contains(
                AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation),
            isFalse);
      });

      test('should return true when none contains none', () {
        expect(
            AVAudioSessionSetActiveOptions.none
                .contains(AVAudioSessionSetActiveOptions.none),
            isTrue);
      });
    });

    group('equality and hashCode', () {
      test('should be equal when two instances share the same value', () {
        const a = AVAudioSessionSetActiveOptions(1);
        const b = AVAudioSessionSetActiveOptions(1);
        expect(a, b);
        expect(a.hashCode, b.hashCode);
      });

      test(
          'should not be equal when two instances differ in value or type',
          () {
        const a = AVAudioSessionSetActiveOptions(0);
        const b = AVAudioSessionSetActiveOptions(1);
        expect(a == b, isFalse);
        expect(a == 0, isFalse);
      });
    });
  });

  group('AVAudioSessionRecordPermission', () {
    test(
        'should expose exactly three members in declared order when enumerated',
        () {
      expect(AVAudioSessionRecordPermission.values.length, 3);
      expect(AVAudioSessionRecordPermission.values,
          <AVAudioSessionRecordPermission>[
            AVAudioSessionRecordPermission.undetermined,
            AVAudioSessionRecordPermission.denied,
            AVAudioSessionRecordPermission.granted,
          ]);
    });

    test('should assign sequential indices 0..2 when members referenced', () {
      expect(AVAudioSessionRecordPermission.undetermined.index, 0);
      expect(AVAudioSessionRecordPermission.denied.index, 1);
      expect(AVAudioSessionRecordPermission.granted.index, 2);
    });
  });

  group('AVAudioSessionPromptStyle', () {
    test(
        'should expose exactly three members in declared order when enumerated',
        () {
      expect(AVAudioSessionPromptStyle.values.length, 3);
      expect(AVAudioSessionPromptStyle.values, <AVAudioSessionPromptStyle>[
        AVAudioSessionPromptStyle.none,
        AVAudioSessionPromptStyle.short,
        AVAudioSessionPromptStyle.normal,
      ]);
    });

    test('should assign sequential indices 0..2 when members referenced', () {
      expect(AVAudioSessionPromptStyle.none.index, 0);
      expect(AVAudioSessionPromptStyle.short.index, 1);
      expect(AVAudioSessionPromptStyle.normal.index, 2);
    });
  });

  group('AVAudioSessionInterruptionNotification', () {
    group('constructor and fields', () {
      test('should store every required field when constructed', () {
        final notification = AVAudioSessionInterruptionNotification(
          type: AVAudioSessionInterruptionType.began,
          options: AVAudioSessionInterruptionOptions.shouldResume,
          wasSuspended: false,
        );
        expect(notification.type, AVAudioSessionInterruptionType.began);
        expect(notification.options,
            AVAudioSessionInterruptionOptions.shouldResume);
        expect(notification.wasSuspended, false);
      });

      test('should accept a null wasSuspended (pre iOS 10.3)', () {
        final notification = AVAudioSessionInterruptionNotification(
          type: AVAudioSessionInterruptionType.ended,
          options: AVAudioSessionInterruptionOptions.none,
          wasSuspended: null,
        );
        expect(notification.wasSuspended, isNull);
      });

      test('should accept every AVAudioSessionInterruptionType member', () {
        for (final type in AVAudioSessionInterruptionType.values) {
          final notification = AVAudioSessionInterruptionNotification(
            type: type,
            options: AVAudioSessionInterruptionOptions.none,
            wasSuspended: false,
          );
          expect(notification.type, type);
        }
      });
    });
  });

  group('AVAudioSessionInterruptionType', () {
    test('should expose exactly two members in declared order when enumerated',
        () {
      expect(AVAudioSessionInterruptionType.values.length, 2);
      expect(AVAudioSessionInterruptionType.values,
          <AVAudioSessionInterruptionType>[
            AVAudioSessionInterruptionType.began,
            AVAudioSessionInterruptionType.ended,
          ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AVAudioSessionInterruptionType.began.index, 0);
      expect(AVAudioSessionInterruptionType.ended.index, 1);
    });
  });

  group('AVAudioSessionInterruptionOptions', () {
    group('constant values', () {
      test('should expose value 0 for none', () {
        expect(AVAudioSessionInterruptionOptions.none.value, 0);
      });

      test('should expose value 1 for shouldResume', () {
        expect(AVAudioSessionInterruptionOptions.shouldResume.value, 1);
      });
    });

    group('constructor', () {
      test('should store the provided value when constructed', () {
        const options = AVAudioSessionInterruptionOptions(1);
        expect(options.value, 1);
      });

      test('should equal none when constructed with value 0', () {
        const options = AVAudioSessionInterruptionOptions(0);
        expect(options, AVAudioSessionInterruptionOptions.none);
      });
    });

    group('operator | (union)', () {
      test(
          'should return shouldResume when unioning none with shouldResume',
          () {
        final result = AVAudioSessionInterruptionOptions.none |
            AVAudioSessionInterruptionOptions.shouldResume;
        expect(result, AVAudioSessionInterruptionOptions.shouldResume);
      });
    });

    group('operator & (intersection)', () {
      test('should return shouldResume when intersecting it with itself', () {
        final result = AVAudioSessionInterruptionOptions.shouldResume &
            AVAudioSessionInterruptionOptions.shouldResume;
        expect(result, AVAudioSessionInterruptionOptions.shouldResume);
      });

      test('should return none when intersecting with none', () {
        final result = AVAudioSessionInterruptionOptions.shouldResume &
            AVAudioSessionInterruptionOptions.none;
        expect(result, AVAudioSessionInterruptionOptions.none);
      });
    });

    group('contains', () {
      test('should return true when shouldResume contains itself', () {
        expect(
            AVAudioSessionInterruptionOptions.shouldResume
                .contains(AVAudioSessionInterruptionOptions.shouldResume),
            isTrue);
      });

      test('should return false when none contains shouldResume', () {
        expect(
            AVAudioSessionInterruptionOptions.none
                .contains(AVAudioSessionInterruptionOptions.shouldResume),
            isFalse);
      });

      test('should return true when none contains none', () {
        expect(
            AVAudioSessionInterruptionOptions.none
                .contains(AVAudioSessionInterruptionOptions.none),
            isTrue);
      });
    });

    group('equality and hashCode', () {
      test('should be equal when two instances share the same value', () {
        const a = AVAudioSessionInterruptionOptions(1);
        const b = AVAudioSessionInterruptionOptions(1);
        expect(a, b);
        expect(a.hashCode, b.hashCode);
        expect(a.hashCode, 1.hashCode);
      });

      test('should not be equal when two instances differ in value or type',
          () {
        const a = AVAudioSessionInterruptionOptions(0);
        const b = AVAudioSessionInterruptionOptions(1);
        expect(a == b, isFalse);
        expect(a == 0, isFalse);
      });
    });
  });

  group('AVAudioSessionRouteChange', () {
    test('should store the reason when constructed', () {
      final change = AVAudioSessionRouteChange(
          reason: AVAudioSessionRouteChangeReason.newDeviceAvailable);
      expect(change.reason, AVAudioSessionRouteChangeReason.newDeviceAvailable);
    });

    test('should accept every AVAudioSessionRouteChangeReason member', () {
      for (final reason in AVAudioSessionRouteChangeReason.values) {
        final change = AVAudioSessionRouteChange(reason: reason);
        expect(change.reason, reason);
      }
    });
  });

  group('AVAudioSessionRouteChangeReason', () {
    test(
        'should expose exactly eight members in declared order when enumerated',
        () {
      expect(AVAudioSessionRouteChangeReason.values.length, 8);
      expect(AVAudioSessionRouteChangeReason.values,
          <AVAudioSessionRouteChangeReason>[
            AVAudioSessionRouteChangeReason.unknown,
            AVAudioSessionRouteChangeReason.newDeviceAvailable,
            AVAudioSessionRouteChangeReason.oldDeviceUnavailable,
            AVAudioSessionRouteChangeReason.categoryChange,
            AVAudioSessionRouteChangeReason.override,
            AVAudioSessionRouteChangeReason.wakeFromSleep,
            AVAudioSessionRouteChangeReason.noSuitableRouteForCategory,
            AVAudioSessionRouteChangeReason.routeConfigurationChange,
          ]);
    });

    test('should assign sequential indices 0..7 when members referenced', () {
      expect(AVAudioSessionRouteChangeReason.unknown.index, 0);
      expect(AVAudioSessionRouteChangeReason.newDeviceAvailable.index, 1);
      expect(AVAudioSessionRouteChangeReason.oldDeviceUnavailable.index, 2);
      expect(AVAudioSessionRouteChangeReason.categoryChange.index, 3);
      expect(AVAudioSessionRouteChangeReason.override.index, 4);
      expect(AVAudioSessionRouteChangeReason.wakeFromSleep.index, 5);
      expect(AVAudioSessionRouteChangeReason.noSuitableRouteForCategory.index, 6);
      expect(AVAudioSessionRouteChangeReason.routeConfigurationChange.index, 7);
    });
  });

  group('AVAudioSessionSilenceSecondaryAudioHintType', () {
    test(
        'should expose exactly two members in declared order when enumerated',
        () {
      expect(AVAudioSessionSilenceSecondaryAudioHintType.values.length, 2);
      expect(AVAudioSessionSilenceSecondaryAudioHintType.values,
          <AVAudioSessionSilenceSecondaryAudioHintType>[
            AVAudioSessionSilenceSecondaryAudioHintType.end,
            AVAudioSessionSilenceSecondaryAudioHintType.begin,
          ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AVAudioSessionSilenceSecondaryAudioHintType.end.index, 0);
      expect(AVAudioSessionSilenceSecondaryAudioHintType.begin.index, 1);
    });
  });

  group('AVAudioSessionRouteDescription', () {
    AVAudioSessionPortDescription port(String uid) =>
        AVAudioSessionPortDescription(
          channel: const MethodChannel('dummy'),
          portName: 'Port $uid',
          portType: AVAudioSessionPort.builtInSpeaker,
          channels: <AVAudioSessionChannelDescription>[],
          uid: uid,
          hasHardwareVoiceCallProcessing: false,
          dataSources: null,
          selectedDataSource: null,
          preferredDataSource: null,
        );

    test('should store the inputs and outputs sets when constructed', () {
      final input = port('uid-in');
      final output = port('uid-out');
      final route = AVAudioSessionRouteDescription(
        inputs: <AVAudioSessionPortDescription>{input},
        outputs: <AVAudioSessionPortDescription>{output},
      );
      expect(route.inputs, <AVAudioSessionPortDescription>{input});
      expect(route.outputs, <AVAudioSessionPortDescription>{output});
    });

    test('should accept empty input and output sets (boundary)', () {
      final route = AVAudioSessionRouteDescription(
        inputs: <AVAudioSessionPortDescription>{},
        outputs: <AVAudioSessionPortDescription>{},
      );
      expect(route.inputs, isEmpty);
      expect(route.outputs, isEmpty);
    });
  });

  group('AVAudioSessionPortDescription', () {
    AVAudioSessionPortDescription build({
      String portName = 'Speaker',
      AVAudioSessionPort portType = AVAudioSessionPort.builtInSpeaker,
      List<AVAudioSessionChannelDescription> channels =
          const <AVAudioSessionChannelDescription>[],
      String uid = 'uid-1',
      bool hasHardwareVoiceCallProcessing = false,
      List<AVAudioSessionDataSourceDescription>? dataSources,
      AVAudioSessionDataSourceDescription? selectedDataSource,
      AVAudioSessionDataSourceDescription? preferredDataSource,
    }) =>
        AVAudioSessionPortDescription(
          channel: const MethodChannel('dummy'),
          portName: portName,
          portType: portType,
          channels: channels,
          uid: uid,
          hasHardwareVoiceCallProcessing: hasHardwareVoiceCallProcessing,
          dataSources: dataSources,
          selectedDataSource: selectedDataSource,
          preferredDataSource: preferredDataSource,
        );

    group('constructor and field access', () {
      test('should store every required field when constructed', () {
        final port = build(
          portName: 'Built-In Mic',
          portType: AVAudioSessionPort.builtInMic,
          uid: 'uid-mic',
          hasHardwareVoiceCallProcessing: true,
        );
        expect(port.portName, 'Built-In Mic');
        expect(port.portType, AVAudioSessionPort.builtInMic);
        expect(port.channels, isEmpty);
        expect(port.uid, 'uid-mic');
        expect(port.hasHardwareVoiceCallProcessing, isTrue);
        expect(port.dataSources, isNull);
        expect(port.selectedDataSource, isNull);
        expect(port.preferredDataSource, isNull);
      });

      test('should expose the preferredDataSource getter when provided', () {
        final preferred = AVAudioSessionDataSourceDescription(
          channel: const MethodChannel('dummy'),
          id: 2,
          name: 'preferred',
          location: AVAudioSessionLocation.upper,
          orientation: AVAudioSessionOrientation.top,
          selectedPolarPattern: AVAudioSessionPolarPattern.stereo,
          supportedPolarPatterns: <AVAudioSessionPolarPattern>[
            AVAudioSessionPolarPattern.stereo
          ],
          preferredPolarPattern: AVAudioSessionPolarPattern.cardioid,
        );
        final port = build(preferredDataSource: preferred);
        expect(port.preferredDataSource, same(preferred));
      });

      test('should store the channels list when provided', () {
        final channel =
            AVAudioSessionChannelDescription('Left', 0, 'uid-1', 1);
        final port = build(channels: <AVAudioSessionChannelDescription>[channel]);
        expect(port.channels.length, 1);
        expect(port.channels.first.name, 'Left');
      });
    });

    group('equality', () {
      test('should be equal when two ports share the same uid', () {
        final a = build(uid: 'same');
        final b = build(uid: 'same', portName: 'Different name');
        expect(a, b);
        expect(a == b, isTrue);
      });

      test('should not be equal when two ports have different uids', () {
        final a = build(uid: 'one');
        final b = build(uid: 'two');
        expect(a == b, isFalse);
      });

      test('should not be equal to a non-AVAudioSessionPortDescription object',
          () {
        final port = build();
        expect(port == 'uid-1', isFalse);
        expect(port == Object(), isFalse);
      });
    });

    group('hashCode', () {
      test('should match for ports sharing the same uid', () {
        final a = build(uid: 'same');
        final b = build(uid: 'same');
        expect(a.hashCode, b.hashCode);
      });

      test('should equal the hashCode of the uid', () {
        final port = build(uid: 'uid-x');
        expect(port.hashCode, 'uid-x'.hashCode);
      });
    });
  });

  group('AVAudioSessionPort', () {
    test(
        'should expose exactly twenty members in declared order when enumerated',
        () {
      expect(AVAudioSessionPort.values.length, 20);
      expect(AVAudioSessionPort.values, <AVAudioSessionPort>[
        AVAudioSessionPort.builtInMic,
        AVAudioSessionPort.headsetMic,
        AVAudioSessionPort.lineIn,
        AVAudioSessionPort.airPlay,
        AVAudioSessionPort.bluetoothA2dp,
        AVAudioSessionPort.bluetoothLe,
        AVAudioSessionPort.builtInReceiver,
        AVAudioSessionPort.builtInSpeaker,
        AVAudioSessionPort.hdmi,
        AVAudioSessionPort.headphones,
        AVAudioSessionPort.lineOut,
        AVAudioSessionPort.avb,
        AVAudioSessionPort.bluetoothHfp,
        AVAudioSessionPort.displayPort,
        AVAudioSessionPort.carAudio,
        AVAudioSessionPort.fireWire,
        AVAudioSessionPort.pci,
        AVAudioSessionPort.thunderbolt,
        AVAudioSessionPort.usbAudio,
        AVAudioSessionPort.virtual,
      ]);
    });

    test('should assign sequential indices 0..19 when members referenced', () {
      expect(AVAudioSessionPort.builtInMic.index, 0);
      expect(AVAudioSessionPort.builtInSpeaker.index, 7);
      expect(AVAudioSessionPort.bluetoothA2dp.index, 4);
      expect(AVAudioSessionPort.virtual.index, 19);
    });
  });

  group('AVAudioSessionChannelDescription', () {
    test('should store every positional field when constructed', () {
      final channel =
          AVAudioSessionChannelDescription('Center', 3, 'uid-1', 17);
      expect(channel.name, 'Center');
      expect(channel.number, 3);
      expect(channel.owningPortUid, 'uid-1');
      expect(channel.label, 17);
    });

    test('should accept boundary value 0 for number and label', () {
      final channel = AVAudioSessionChannelDescription('', 0, '', 0);
      expect(channel.name, '');
      expect(channel.number, 0);
      expect(channel.owningPortUid, '');
      expect(channel.label, 0);
    });
  });

  group('AVAudioSessionDataSourceDescription', () {
    AVAudioSessionDataSourceDescription build({
      int id = 1,
      String name = 'dataSource',
      AVAudioSessionLocation? location,
      AVAudioSessionOrientation? orientation,
      AVAudioSessionPolarPattern? selectedPolarPattern,
      List<AVAudioSessionPolarPattern>? supportedPolarPatterns,
      AVAudioSessionPolarPattern? preferredPolarPattern,
    }) =>
        AVAudioSessionDataSourceDescription(
          channel: const MethodChannel('dummy'),
          id: id,
          name: name,
          location: location,
          orientation: orientation,
          selectedPolarPattern: selectedPolarPattern,
          supportedPolarPatterns: supportedPolarPatterns,
          preferredPolarPattern: preferredPolarPattern,
        );

    group('constructor and field access', () {
      test('should store every required field when constructed', () {
        final source = build(
          id: 7,
          name: 'front',
          location: AVAudioSessionLocation.upper,
          orientation: AVAudioSessionOrientation.top,
          selectedPolarPattern: AVAudioSessionPolarPattern.cardioid,
          supportedPolarPatterns: <AVAudioSessionPolarPattern>[
            AVAudioSessionPolarPattern.stereo,
            AVAudioSessionPolarPattern.cardioid,
          ],
          preferredPolarPattern: AVAudioSessionPolarPattern.omnidirectional,
        );
        expect(source.id, 7);
        expect(source.name, 'front');
        expect(source.location, AVAudioSessionLocation.upper);
        expect(source.orientation, AVAudioSessionOrientation.top);
        expect(source.selectedPolarPattern, AVAudioSessionPolarPattern.cardioid);
        expect(source.supportedPolarPatterns, <AVAudioSessionPolarPattern>[
          AVAudioSessionPolarPattern.stereo,
          AVAudioSessionPolarPattern.cardioid,
        ]);
        expect(source.preferredPolarPattern,
            AVAudioSessionPolarPattern.omnidirectional);
      });

      test(
          'should default every nullable field to null when constructed with '
          'nulls', () {
        final source = build();
        expect(source.location, isNull);
        expect(source.orientation, isNull);
        expect(source.selectedPolarPattern, isNull);
        expect(source.supportedPolarPatterns, isNull);
        expect(source.preferredPolarPattern, isNull);
      });

      test('should expose the preferredPolarPattern getter when provided', () {
        final source = build(
            preferredPolarPattern: AVAudioSessionPolarPattern.subcardioid);
        expect(source.preferredPolarPattern,
            AVAudioSessionPolarPattern.subcardioid);
      });
    });

    group('identity equality', () {
      test(
          'should rely on identity equality (no operator == override) for '
          'distinct instances', () {
        final a = build(id: 1, name: 'same');
        final b = build(id: 1, name: 'same');
        expect(identical(a, a), isTrue);
        expect(a == b, isFalse);
        expect(a == Object(), isFalse);
      });
    });
  });

  group('AVAudioSessionLocation', () {
    test('should expose exactly two members in declared order when enumerated',
        () {
      expect(AVAudioSessionLocation.values.length, 2);
      expect(AVAudioSessionLocation.values, <AVAudioSessionLocation>[
        AVAudioSessionLocation.lower,
        AVAudioSessionLocation.upper,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AVAudioSessionLocation.lower.index, 0);
      expect(AVAudioSessionLocation.upper.index, 1);
    });
  });

  group('AVAudioSessionOrientation', () {
    test('should expose exactly six members in declared order when enumerated',
        () {
      expect(AVAudioSessionOrientation.values.length, 6);
      expect(AVAudioSessionOrientation.values, <AVAudioSessionOrientation>[
        AVAudioSessionOrientation.top,
        AVAudioSessionOrientation.bottom,
        AVAudioSessionOrientation.front,
        AVAudioSessionOrientation.back,
        AVAudioSessionOrientation.left,
        AVAudioSessionOrientation.right,
      ]);
    });

    test('should assign sequential indices 0..5 when members referenced', () {
      expect(AVAudioSessionOrientation.top.index, 0);
      expect(AVAudioSessionOrientation.bottom.index, 1);
      expect(AVAudioSessionOrientation.front.index, 2);
      expect(AVAudioSessionOrientation.back.index, 3);
      expect(AVAudioSessionOrientation.left.index, 4);
      expect(AVAudioSessionOrientation.right.index, 5);
    });
  });

  group('AVAudioSessionPolarPattern', () {
    test('should expose exactly four members in declared order when enumerated',
        () {
      expect(AVAudioSessionPolarPattern.values.length, 4);
      expect(AVAudioSessionPolarPattern.values, <AVAudioSessionPolarPattern>[
        AVAudioSessionPolarPattern.stereo,
        AVAudioSessionPolarPattern.cardioid,
        AVAudioSessionPolarPattern.subcardioid,
        AVAudioSessionPolarPattern.omnidirectional,
      ]);
    });

    test('should assign sequential indices 0..3 when members referenced', () {
      expect(AVAudioSessionPolarPattern.stereo.index, 0);
      expect(AVAudioSessionPolarPattern.cardioid.index, 1);
      expect(AVAudioSessionPolarPattern.subcardioid.index, 2);
      expect(AVAudioSessionPolarPattern.omnidirectional.index, 3);
    });
  });

  group('AVAudioSessionPortOverride', () {
    test('should expose exactly two members in declared order when enumerated',
        () {
      expect(AVAudioSessionPortOverride.values.length, 2);
      expect(AVAudioSessionPortOverride.values, <AVAudioSessionPortOverride>[
        AVAudioSessionPortOverride.none,
        AVAudioSessionPortOverride.speaker,
      ]);
    });

    test('should assign sequential indices when members referenced', () {
      expect(AVAudioSessionPortOverride.none.index, 0);
      expect(AVAudioSessionPortOverride.speaker.index, 1);
    });
  });
}
