import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';

// Unit tests for AudioSessionConfiguration in lib/src/core.dart.
//
// These cover the pure-Dart surface of AudioSessionConfiguration: the default
// constructor and its defaults, the music()/speech() presets, toJson, fromJson
// (including round-trip and invalid/empty input boundaries), copyWith, and the
// identity-based == / hashCode behaviour (neither is overridden on this class).

void main() {
  group('AudioSessionConfiguration', () {
    group('default constructor', () {
      test('should default every nullable field to null when constructed with no args', () {
        const config = AudioSessionConfiguration();
        expect(config.avAudioSessionCategory, isNull);
        expect(config.avAudioSessionCategoryOptions, isNull);
        expect(config.avAudioSessionMode, isNull);
        expect(config.avAudioSessionRouteSharingPolicy, isNull);
        expect(config.avAudioSessionSetActiveOptions, isNull);
        expect(config.androidAudioAttributes, isNull);
        expect(config.androidWillPauseWhenDucked, isNull);
        expect(config.ohosAudioAttributes, isNull);
      });

      test('should default androidAudioFocusGainType to gain when not specified', () {
        const config = AudioSessionConfiguration();
        expect(
          config.androidAudioFocusGainType,
          AndroidAudioFocusGainType.gain,
        );
        expect(config.androidAudioFocusGainType.index, 1);
      });
    });

    group('music()', () {
      test('should return a non-null configuration when music preset is used', () {
        const config = AudioSessionConfiguration.music();
        expect(config, isNotNull);
        expect(config, isA<AudioSessionConfiguration>());
      });

      test('should set avAudioSessionCategory to playback when using music preset', () {
        const config = AudioSessionConfiguration.music();
        expect(config.avAudioSessionCategory, AVAudioSessionCategory.playback);
      });

      test('should set avAudioSessionMode to defaultMode when using music preset', () {
        const config = AudioSessionConfiguration.music();
        expect(config.avAudioSessionMode, AVAudioSessionMode.defaultMode);
      });

      test(
        'should configure androidAudioAttributes as media/music when using music preset',
        () {
          const config = AudioSessionConfiguration.music();
          expect(
            config.androidAudioAttributes?.contentType,
            AndroidAudioContentType.music,
          );
          expect(config.androidAudioAttributes?.usage, AndroidAudioUsage.media);
        },
      );

      test('should set ohosAudioAttributes streamUsage to music when using music preset', () {
        const config = AudioSessionConfiguration.music();
        expect(config.ohosAudioAttributes?.streamUsage, StreamUsage.music);
      });

      test('should default androidAudioFocusGainType to gain when using music preset', () {
        const config = AudioSessionConfiguration.music();
        expect(config.androidAudioFocusGainType, AndroidAudioFocusGainType.gain);
      });

      test('should leave androidWillPauseWhenDucked null when using music preset', () {
        const config = AudioSessionConfiguration.music();
        expect(config.androidWillPauseWhenDucked, isNull);
      });
    });

    group('speech()', () {
      test('should return a non-null configuration when speech preset is used', () {
        const config = AudioSessionConfiguration.speech();
        expect(config, isNotNull);
        expect(config, isA<AudioSessionConfiguration>());
      });

      test('should set avAudioSessionCategory to playback when using speech preset', () {
        const config = AudioSessionConfiguration.speech();
        expect(config.avAudioSessionCategory, AVAudioSessionCategory.playback);
      });

      test('should set avAudioSessionMode to spokenAudio when using speech preset', () {
        const config = AudioSessionConfiguration.speech();
        expect(config.avAudioSessionMode, AVAudioSessionMode.spokenAudio);
      });

      test('should configure androidAudioAttributes as media/speech when using speech preset', () {
        const config = AudioSessionConfiguration.speech();
        expect(
          config.androidAudioAttributes?.contentType,
          AndroidAudioContentType.speech,
        );
        expect(config.androidAudioAttributes?.usage, AndroidAudioUsage.media);
      });

      test('should set androidWillPauseWhenDucked true when using speech preset', () {
        const config = AudioSessionConfiguration.speech();
        expect(config.androidWillPauseWhenDucked, isTrue);
      });

      test('should set ohosAudioAttributes streamUsage to audioBook when using speech preset', () {
        const config = AudioSessionConfiguration.speech();
        expect(config.ohosAudioAttributes?.streamUsage, StreamUsage.audioBook);
      });
    });

    group('toJson', () {
      test('should include every platform key when serializing a default configuration', () {
        final json = const AudioSessionConfiguration().toJson();
        expect(
          json.keys,
          containsAll(<String>[
            'avAudioSessionCategory',
            'avAudioSessionCategoryOptions',
            'avAudioSessionMode',
            'avAudioSessionRouteSharingPolicy',
            'avAudioSessionSetActiveOptions',
            'androidAudioAttributes',
            'androidAudioFocusGainType',
            'androidWillPauseWhenDucked',
            'ohosAudioAttributes',
          ]),
        );
      });

      test('should serialize avAudioSessionCategory as its raw string value when set', () {
        final json = const AudioSessionConfiguration.music().toJson();
        expect(json['avAudioSessionCategory'], 'AVAudioSessionCategoryPlayback');
      });

      test('should serialize avAudioSessionMode as its enum index when set', () {
        final json = const AudioSessionConfiguration.music().toJson();
        expect(json['avAudioSessionMode'], AVAudioSessionMode.defaultMode.index);
      });

      test('should serialize androidAudioFocusGainType as its index always', () {
        final json = const AudioSessionConfiguration().toJson();
        expect(json['androidAudioFocusGainType'], 1);
      });

      test('should serialize nested ohosAudioAttributes map when set', () {
        final json = const AudioSessionConfiguration.music().toJson();
        expect(json['ohosAudioAttributes'], isA<Map>());
        expect(
          (json['ohosAudioAttributes'] as Map)['streamUsage'],
          StreamUsage.music.value,
        );
      });

      test('should serialize nested androidAudioAttributes map when set', () {
        final json = const AudioSessionConfiguration.music().toJson();
        expect(json['androidAudioAttributes'], isA<Map>());
        expect((json['androidAudioAttributes'] as Map)['contentType'], 2);
        expect((json['androidAudioAttributes'] as Map)['usage'], 1);
      });

      test('should emit null for every unset nullable field when serializing defaults', () {
        final json = const AudioSessionConfiguration().toJson();
        expect(json['avAudioSessionCategory'], isNull);
        expect(json['avAudioSessionCategoryOptions'], isNull);
        expect(json['avAudioSessionMode'], isNull);
        expect(json['avAudioSessionRouteSharingPolicy'], isNull);
        expect(json['avAudioSessionSetActiveOptions'], isNull);
        expect(json['androidAudioAttributes'], isNull);
        expect(json['androidWillPauseWhenDucked'], isNull);
        expect(json['ohosAudioAttributes'], isNull);
      });
    });

    group('fromJson', () {
      test(
        'should throw a TypeError when given an empty map missing the required focus gain type',
        () {
          expect(() => AudioSessionConfiguration.fromJson({}), throwsA(isA<TypeError>()));
        },
      );

      test('should throw a TypeError when androidAudioFocusGainType value is unknown', () {
        expect(
          () => AudioSessionConfiguration.fromJson(
            const {'androidAudioFocusGainType': 999},
          ),
          throwsA(isA<TypeError>()),
        );
      });

      test(
        'should construct defaults from a minimal map containing only androidAudioFocusGainType',
        () {
          final config = AudioSessionConfiguration.fromJson(
            const {'androidAudioFocusGainType': 1},
          );
          expect(config.androidAudioFocusGainType, AndroidAudioFocusGainType.gain);
          expect(config.avAudioSessionCategory, isNull);
          expect(config.androidAudioAttributes, isNull);
          expect(config.ohosAudioAttributes, isNull);
          expect(config.androidWillPauseWhenDucked, isNull);
        },
      );

      test('should decode avAudioSessionCategory from its raw string value when present', () {
        final config = AudioSessionConfiguration.fromJson(const {
          'androidAudioFocusGainType': 1,
          'avAudioSessionCategory': 'AVAudioSessionCategoryRecord',
        });
        expect(config.avAudioSessionCategory, AVAudioSessionCategory.record);
      });

      test('should round-trip the music preset preserving key fields when fromJson(toJson(...))', () {
        const original = AudioSessionConfiguration.music();
        final reconstructed = AudioSessionConfiguration.fromJson(original.toJson());
        expect(reconstructed.avAudioSessionCategory, original.avAudioSessionCategory);
        expect(reconstructed.avAudioSessionMode, original.avAudioSessionMode);
        expect(
          reconstructed.androidAudioFocusGainType,
          original.androidAudioFocusGainType,
        );
        expect(
          reconstructed.androidAudioAttributes?.contentType,
          AndroidAudioContentType.music,
        );
        expect(reconstructed.ohosAudioAttributes?.streamUsage, StreamUsage.music);
      });

      test('should round-trip the speech preset preserving key fields when fromJson(toJson(...))', () {
        const original = AudioSessionConfiguration.speech();
        final reconstructed = AudioSessionConfiguration.fromJson(original.toJson());
        expect(reconstructed.avAudioSessionMode, AVAudioSessionMode.spokenAudio);
        expect(reconstructed.androidWillPauseWhenDucked, isTrue);
        expect(reconstructed.ohosAudioAttributes?.streamUsage, StreamUsage.audioBook);
      });

      test('should round-trip a fully custom configuration when fromJson(toJson(...))', () {
        final custom = AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.allowBluetooth |
              AVAudioSessionCategoryOptions.defaultToSpeaker,
          avAudioSessionMode: AVAudioSessionMode.voiceChat,
          avAudioSessionRouteSharingPolicy: AVAudioSessionRouteSharingPolicy.longFormAudio,
          avAudioSessionSetActiveOptions:
              AVAudioSessionSetActiveOptions.notifyOthersOnDeactivation,
          androidAudioAttributes: const AndroidAudioAttributes(
            contentType: AndroidAudioContentType.movie,
            usage: AndroidAudioUsage.game,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
          androidWillPauseWhenDucked: false,
          ohosAudioAttributes: const OhosAudioAttributes(streamUsage: StreamUsage.movie),
        );
        final reconstructed = AudioSessionConfiguration.fromJson(custom.toJson());
        expect(reconstructed.toJson(), equals(custom.toJson()));
      });
    });

    group('copyWith', () {
      test(
        'should return a distinct instance with equal fields when called with no args',
        () {
          const original = AudioSessionConfiguration.music();
          final copy = original.copyWith();
          expect(identical(copy, original), isFalse);
          expect(copy.toJson(), equals(original.toJson()));
        },
      );

      test(
        'should replace only the specified field when copyWith is called with a single arg',
        () {
          const original = AudioSessionConfiguration.music();
          final copy = original.copyWith(
            avAudioSessionCategory: AVAudioSessionCategory.ambient,
          );
          expect(copy.avAudioSessionCategory, AVAudioSessionCategory.ambient);
          // Unspecified fields are preserved.
          expect(copy.avAudioSessionMode, original.avAudioSessionMode);
          expect(copy.androidAudioAttributes, equals(original.androidAudioAttributes));
          expect(
            copy.ohosAudioAttributes?.toJson(),
            equals(original.ohosAudioAttributes?.toJson()),
          );
        },
      );

      test(
        'should keep androidAudioFocusGainType unchanged when copyWith omits it',
        () {
          const original = AudioSessionConfiguration();
          final copy = original.copyWith(androidWillPauseWhenDucked: true);
          expect(copy.androidAudioFocusGainType, AndroidAudioFocusGainType.gain);
          expect(copy.androidWillPauseWhenDucked, isTrue);
        },
      );

      test('should replace androidAudioFocusGainType when copyWith provides it', () {
        const original = AudioSessionConfiguration();
        final copy = original.copyWith(
          androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
        );
        expect(
          copy.androidAudioFocusGainType,
          AndroidAudioFocusGainType.gainTransientMayDuck,
        );
        // Other defaults remain.
        expect(copy.avAudioSessionCategory, isNull);
      });
    });

    group('equality', () {
      test(
        'should treat the same instance as equal when operator == is not overridden',
        () {
          final a = AudioSessionConfiguration.music();
          expect(a == a, isTrue);
          expect(a.hashCode, a.hashCode);
        },
      );

      test(
        'should not equate two distinct instances with identical fields when == is not overridden',
        () {
          // Constructed at runtime (non-const) so they are distinct instances.
          final a = AudioSessionConfiguration.music();
          final b = AudioSessionConfiguration.music();
          expect(identical(a, b), isFalse);
          expect(a == b, isFalse);
        },
      );

      test(
        'should produce an int hashCode that is stable for the same instance when hashCode is not overridden',
        () {
          final config = AudioSessionConfiguration();
          expect(config.hashCode, isA<int>());
          expect(config.hashCode, config.hashCode);
        },
      );
    });
  });
}
