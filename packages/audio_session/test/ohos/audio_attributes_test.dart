import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OhosAudioAttributes', () {
    test('should set default field values when constructed with no arguments',
        () {
      const attrs = OhosAudioAttributes();

      expect(attrs.streamUsage, StreamUsage.unknown);
      expect(attrs.samplingRate, AudioSamplingRate.sampleRate48000);
      expect(attrs.channels, AudioChannel.channel2);
      expect(attrs.sampleFormat, AudioSampleFormat.sampleFormatS16LE);
      expect(attrs.encodingType, AudioEncodingType.encodingTypeRaw);
    });

    test('should store custom field values when provided in constructor', () {
      const attrs = OhosAudioAttributes(
        streamUsage: StreamUsage.music,
        samplingRate: AudioSamplingRate.sampleRate44100,
        channels: AudioChannel.channel1,
        sampleFormat: AudioSampleFormat.sampleFormatF32LE,
        encodingType: AudioEncodingType.encodingTypeInvalid,
      );

      expect(attrs.streamUsage, StreamUsage.music);
      expect(attrs.samplingRate, AudioSamplingRate.sampleRate44100);
      expect(attrs.channels, AudioChannel.channel1);
      expect(attrs.sampleFormat, AudioSampleFormat.sampleFormatF32LE);
      expect(attrs.encodingType, AudioEncodingType.encodingTypeInvalid);
    });

    test('should expose the underlying value of each field', () {
      const attrs = OhosAudioAttributes();

      expect(attrs.streamUsage.value, 0);
      expect(attrs.samplingRate.value, 48000);
      expect(attrs.channels.value, 2);
      expect(attrs.sampleFormat.value, 1);
      expect(attrs.encodingType.value, 0);
    });

    test('should produce a map containing all five keys when toJson is called',
        () {
      const attrs = OhosAudioAttributes();
      final json = attrs.toJson();

      expect(json.keys, contains('streamUsage'));
      expect(json.keys, contains('samplingRate'));
      expect(json.keys, contains('channels'));
      expect(json.keys, contains('sampleFormat'));
      expect(json.keys, contains('encodingType'));
      expect(json.keys.length, 5);
    });

    test('should serialize field values as their integer values in toJson', () {
      const attrs = OhosAudioAttributes(
        streamUsage: StreamUsage.game,
        samplingRate: AudioSamplingRate.sampleRate96000,
        channels: AudioChannel.channel8,
        sampleFormat: AudioSampleFormat.sampleFormatS24LE,
        encodingType: AudioEncodingType.encodingTypeRaw,
      );

      expect(attrs.toJson(), {
        'streamUsage': 11,
        'samplingRate': 96000,
        'channels': 8,
        'sampleFormat': 2,
        'encodingType': 0,
      });
    });

    test(
        'should round-trip equality when fromJson is given the toJson output',
        () {
      const original = OhosAudioAttributes(
        streamUsage: StreamUsage.audioBook,
        samplingRate: AudioSamplingRate.sampleRate8000,
        channels: AudioChannel.channel16,
        sampleFormat: AudioSampleFormat.sampleFormatU8,
        encodingType: AudioEncodingType.encodingTypeRaw,
      );

      final roundTrip = OhosAudioAttributes.fromJson(original.toJson());

      expect(roundTrip.streamUsage, original.streamUsage);
      expect(roundTrip.samplingRate, original.samplingRate);
      expect(roundTrip.channels, original.channels);
      expect(roundTrip.sampleFormat, original.sampleFormat);
      expect(roundTrip.encodingType, original.encodingType);
    });

    test('should fall back to defaults when fromJson receives an empty map',
        () {
      final attrs = OhosAudioAttributes.fromJson({});

      expect(attrs.streamUsage, StreamUsage.unknown);
      expect(attrs.samplingRate, AudioSamplingRate.sampleRate48000);
      expect(attrs.channels, AudioChannel.channel2);
      expect(attrs.sampleFormat, AudioSampleFormat.sampleFormatS16LE);
      expect(attrs.encodingType, AudioEncodingType.encodingTypeRaw);
    });

    test(
        'should fall back to defaults when fromJson receives null field values',
        () {
      final attrs = OhosAudioAttributes.fromJson({
        'streamUsage': null,
        'samplingRate': null,
        'channels': null,
        'sampleFormat': null,
        'encodingType': null,
      });

      expect(attrs.streamUsage, StreamUsage.unknown);
      expect(attrs.samplingRate, AudioSamplingRate.sampleRate48000);
      expect(attrs.channels, AudioChannel.channel2);
      expect(attrs.sampleFormat, AudioSampleFormat.sampleFormatS16LE);
      expect(attrs.encodingType, AudioEncodingType.encodingTypeRaw);
    });

    test(
        'should fall back to defaults when fromJson receives unknown integer codes',
        () {
      final attrs = OhosAudioAttributes.fromJson({
        'streamUsage': 999,
        'samplingRate': 1,
        'channels': 0,
        'sampleFormat': 99,
        'encodingType': 7,
      });

      expect(attrs.streamUsage, StreamUsage.unknown);
      expect(attrs.samplingRate, AudioSamplingRate.sampleRate48000);
      expect(attrs.channels, AudioChannel.channel2);
      expect(attrs.sampleFormat, AudioSampleFormat.sampleFormatS16LE);
      expect(attrs.encodingType, AudioEncodingType.encodingTypeRaw);
    });

    test('should decode boundary value -1 for sampleFormat and encodingType',
        () {
      final attrs = OhosAudioAttributes.fromJson({
        'streamUsage': 0,
        'samplingRate': 48000,
        'channels': 2,
        'sampleFormat': -1,
        'encodingType': -1,
      });

      expect(attrs.sampleFormat, AudioSampleFormat.sampleFormatInvalid);
      expect(attrs.encodingType, AudioEncodingType.encodingTypeInvalid);
    });

    test('should decode the minimum valid channel code 1', () {
      final attrs = OhosAudioAttributes.fromJson({'channels': 1});

      expect(attrs.channels, AudioChannel.channel1);
    });

    test('should decode the maximum valid channel code 16', () {
      final attrs = OhosAudioAttributes.fromJson({'channels': 16});

      expect(attrs.channels, AudioChannel.channel16);
    });
  });

  group('OhosAudioAttributes equality', () {
    test('should be equal when all fields are identical', () {
      const a = OhosAudioAttributes(
        streamUsage: StreamUsage.music,
        samplingRate: AudioSamplingRate.sampleRate44100,
        channels: AudioChannel.channel2,
        sampleFormat: AudioSampleFormat.sampleFormatS16LE,
        encodingType: AudioEncodingType.encodingTypeRaw,
      );
      const b = OhosAudioAttributes(
        streamUsage: StreamUsage.music,
        samplingRate: AudioSamplingRate.sampleRate44100,
        channels: AudioChannel.channel2,
        sampleFormat: AudioSampleFormat.sampleFormatS16LE,
        encodingType: AudioEncodingType.encodingTypeRaw,
      );

      expect(a, b);
    });

    test('should differ when streamUsage differs', () {
      const a = OhosAudioAttributes(streamUsage: StreamUsage.music);
      const b = OhosAudioAttributes(streamUsage: StreamUsage.unknown);

      expect(a == b, isFalse);
    });

    test('should differ when samplingRate differs', () {
      const a = OhosAudioAttributes(
          samplingRate: AudioSamplingRate.sampleRate48000);
      const b = OhosAudioAttributes(
          samplingRate: AudioSamplingRate.sampleRate44100);

      expect(a == b, isFalse);
    });

    test('should differ when channels differs', () {
      const a = OhosAudioAttributes(channels: AudioChannel.channel1);
      const b = OhosAudioAttributes(channels: AudioChannel.channel2);

      expect(a == b, isFalse);
    });

    test('should differ when sampleFormat differs', () {
      const a =
          OhosAudioAttributes(sampleFormat: AudioSampleFormat.sampleFormatU8);
      const b = OhosAudioAttributes(
          sampleFormat: AudioSampleFormat.sampleFormatS16LE);

      expect(a == b, isFalse);
    });

    test('should differ when encodingType differs', () {
      const a =
          OhosAudioAttributes(encodingType: AudioEncodingType.encodingTypeRaw);
      const b = OhosAudioAttributes(
          encodingType: AudioEncodingType.encodingTypeInvalid);

      expect(a == b, isFalse);
    });
  });

  group('StreamUsage', () {
    test('should expose every declared static constant as non-null', () {
      final constants = <StreamUsage>[
        StreamUsage.unknown,
        StreamUsage.music,
        StreamUsage.voiceCommunication,
        StreamUsage.voiceAssistant,
        StreamUsage.alarm,
        StreamUsage.voiceMessage,
        StreamUsage.ringTone,
        StreamUsage.notification,
        StreamUsage.accessibility,
        StreamUsage.movie,
        StreamUsage.game,
        StreamUsage.audioBook,
        StreamUsage.navigation,
      ];

      for (final c in constants) {
        expect(c, isNotNull);
      }
      expect(constants.length, 13);
    });

    test('should map each constant to its documented integer value', () {
      expect(StreamUsage.unknown.value, 0);
      expect(StreamUsage.music.value, 1);
      expect(StreamUsage.voiceCommunication.value, 2);
      expect(StreamUsage.voiceAssistant.value, 3);
      expect(StreamUsage.alarm.value, 4);
      expect(StreamUsage.voiceMessage.value, 5);
      expect(StreamUsage.ringTone.value, 6);
      expect(StreamUsage.notification.value, 7);
      expect(StreamUsage.accessibility.value, 8);
      expect(StreamUsage.movie.value, 10);
      expect(StreamUsage.game.value, 11);
      expect(StreamUsage.audioBook.value, 12);
      expect(StreamUsage.navigation.value, 13);
    });

    test('should provide a values map covering all 13 constants', () {
      expect(StreamUsage.values.length, 13);
      for (final entry in StreamUsage.values.entries) {
        expect(entry.value.value, entry.key);
      }
    });

    test('should be equal to itself and have matching hashCode', () {
      const a = StreamUsage.music;
      const b = StreamUsage.music;

      expect(a == b, isTrue);
      expect(a.hashCode, b.hashCode);
    });

    test('should not be equal to a different constant', () {
      expect(StreamUsage.music == StreamUsage.navigation, isFalse);
      expect(StreamUsage.unknown == StreamUsage.movie, isFalse);
    });

    test('should return false when compared to a non-StreamUsage object', () {
      const Object otherInt = 1;
      const Object otherString = 'music';
      const Object? otherNull = null;
      expect(StreamUsage.music == otherInt, isFalse);
      expect(StreamUsage.music == otherString, isFalse);
      expect(StreamUsage.music == otherNull, isFalse);
    });
  });

  group('AudioSamplingRate', () {
    test('should expose every declared static constant as non-null', () {
      final constants = <AudioSamplingRate>[
        AudioSamplingRate.sampleRate8000,
        AudioSamplingRate.sampleRate11025,
        AudioSamplingRate.sampleRate12000,
        AudioSamplingRate.sampleRate16000,
        AudioSamplingRate.sampleRate22050,
        AudioSamplingRate.sampleRate24000,
        AudioSamplingRate.sampleRate32000,
        AudioSamplingRate.sampleRate44100,
        AudioSamplingRate.sampleRate48000,
        AudioSamplingRate.sampleRate64000,
        AudioSamplingRate.sampleRate96000,
      ];

      for (final c in constants) {
        expect(c, isNotNull);
      }
      expect(constants.length, 11);
    });

    test('should map each constant to its underlying integer value', () {
      expect(AudioSamplingRate.sampleRate8000.value, 8000);
      expect(AudioSamplingRate.sampleRate11025.value, 11024);
      expect(AudioSamplingRate.sampleRate12000.value, 12000);
      expect(AudioSamplingRate.sampleRate16000.value, 16000);
      expect(AudioSamplingRate.sampleRate22050.value, 22050);
      expect(AudioSamplingRate.sampleRate24000.value, 24000);
      expect(AudioSamplingRate.sampleRate32000.value, 32000);
      expect(AudioSamplingRate.sampleRate44100.value, 44100);
      expect(AudioSamplingRate.sampleRate48000.value, 48000);
      expect(AudioSamplingRate.sampleRate64000.value, 64000);
      expect(AudioSamplingRate.sampleRate96000.value, 96000);
    });

    test('should provide a values map keyed by the underlying integer value',
        () {
      expect(AudioSamplingRate.values.length, 11);
      for (final entry in AudioSamplingRate.values.entries) {
        expect(entry.value.value, entry.key);
      }
      // Boundary: the 11025 constant is stored under the 11024 key.
      expect(AudioSamplingRate.values[11024],
          AudioSamplingRate.sampleRate11025);
      expect(AudioSamplingRate.values.containsKey(11025), isFalse);
    });

    test('should be equal to itself and have matching hashCode', () {
      const a = AudioSamplingRate.sampleRate48000;
      const b = AudioSamplingRate.sampleRate48000;

      expect(a == b, isTrue);
      expect(a.hashCode, b.hashCode);
    });

    test('should not be equal to a different constant', () {
      expect(
          AudioSamplingRate.sampleRate48000 == AudioSamplingRate.sampleRate44100,
          isFalse);
    });

    test('should return false when compared to a non-AudioSamplingRate object',
        () {
      const Object otherInt = 48000;
      const Object? otherNull = null;
      expect(AudioSamplingRate.sampleRate48000 == otherInt, isFalse);
      expect(AudioSamplingRate.sampleRate48000 == otherNull, isFalse);
    });
  });

  group('AudioChannel', () {
    test('should expose all 16 channel constants as non-null', () {
      final constants = <AudioChannel>[
        AudioChannel.channel1,
        AudioChannel.channel2,
        AudioChannel.channel3,
        AudioChannel.channel4,
        AudioChannel.channel5,
        AudioChannel.channel6,
        AudioChannel.channel7,
        AudioChannel.channel8,
        AudioChannel.channel9,
        AudioChannel.channel10,
        AudioChannel.channel11,
        AudioChannel.channel12,
        AudioChannel.channel13,
        AudioChannel.channel14,
        AudioChannel.channel15,
        AudioChannel.channel16,
      ];

      for (final c in constants) {
        expect(c, isNotNull);
      }
      expect(constants.length, 16);
    });

    test('should map each channel constant to its integer value', () {
      expect(AudioChannel.channel1.value, 1);
      expect(AudioChannel.channel2.value, 2);
      expect(AudioChannel.channel8.value, 8);
      expect(AudioChannel.channel15.value, 15);
      expect(AudioChannel.channel16.value, 16);
    });

    test('should provide a values map covering channels 1 through 16', () {
      expect(AudioChannel.values.length, 16);
      for (var i = 1; i <= 16; i++) {
        expect(AudioChannel.values.containsKey(i), isTrue);
        expect(AudioChannel.values[i]!.value, i);
      }
      // Boundary: 0 is not a valid channel.
      expect(AudioChannel.values.containsKey(0), isFalse);
    });

    test('should be equal to itself and have matching hashCode', () {
      const a = AudioChannel.channel2;
      const b = AudioChannel.channel2;

      expect(a == b, isTrue);
      expect(a.hashCode, b.hashCode);
    });

    test('should not be equal to a different channel', () {
      expect(AudioChannel.channel1 == AudioChannel.channel2, isFalse);
      expect(AudioChannel.channel15 == AudioChannel.channel16, isFalse);
    });

    test('should return false when compared to a non-AudioChannel object', () {
      const Object otherInt = 1;
      const Object? otherNull = null;
      expect(AudioChannel.channel1 == otherInt, isFalse);
      expect(AudioChannel.channel1 == otherNull, isFalse);
    });
  });

  group('AudioSampleFormat', () {
    test('should expose every declared static constant as non-null', () {
      final constants = <AudioSampleFormat>[
        AudioSampleFormat.sampleFormatInvalid,
        AudioSampleFormat.sampleFormatU8,
        AudioSampleFormat.sampleFormatS16LE,
        AudioSampleFormat.sampleFormatS24LE,
        AudioSampleFormat.sampleFormatS32LE,
        AudioSampleFormat.sampleFormatF32LE,
      ];

      for (final c in constants) {
        expect(c, isNotNull);
      }
      expect(constants.length, 6);
    });

    test('should map each constant to its integer value including boundary -1',
        () {
      expect(AudioSampleFormat.sampleFormatInvalid.value, -1);
      expect(AudioSampleFormat.sampleFormatU8.value, 0);
      expect(AudioSampleFormat.sampleFormatS16LE.value, 1);
      expect(AudioSampleFormat.sampleFormatS24LE.value, 2);
      expect(AudioSampleFormat.sampleFormatS32LE.value, 3);
      expect(AudioSampleFormat.sampleFormatF32LE.value, 4);
    });

    test('should provide a values map keyed by integer value', () {
      expect(AudioSampleFormat.values.length, 6);
      expect(AudioSampleFormat.values[-1],
          AudioSampleFormat.sampleFormatInvalid);
      expect(
          AudioSampleFormat.values[0], AudioSampleFormat.sampleFormatU8);
      expect(AudioSampleFormat.values[4],
          AudioSampleFormat.sampleFormatF32LE);
    });

    test('should be equal to itself and have matching hashCode', () {
      const a = AudioSampleFormat.sampleFormatS16LE;
      const b = AudioSampleFormat.sampleFormatS16LE;

      expect(a == b, isTrue);
      expect(a.hashCode, b.hashCode);
    });

    test('should not be equal to a different constant', () {
      expect(
          AudioSampleFormat.sampleFormatU8 == AudioSampleFormat.sampleFormatS16LE,
          isFalse);
      expect(
          AudioSampleFormat.sampleFormatInvalid ==
              AudioSampleFormat.sampleFormatU8,
          isFalse);
    });

    test('should return false when compared to a non-AudioSampleFormat object',
        () {
      const Object otherInt = 1;
      const Object? otherNull = null;
      expect(AudioSampleFormat.sampleFormatS16LE == otherInt, isFalse);
      expect(AudioSampleFormat.sampleFormatS16LE == otherNull, isFalse);
    });
  });

  group('AudioEncodingType', () {
    test('should expose every declared static constant as non-null', () {
      expect(AudioEncodingType.encodingTypeInvalid, isNotNull);
      expect(AudioEncodingType.encodingTypeRaw, isNotNull);
    });

    test('should map each constant to its integer value including boundary -1',
        () {
      expect(AudioEncodingType.encodingTypeInvalid.value, -1);
      expect(AudioEncodingType.encodingTypeRaw.value, 0);
    });

    test('should provide a values map keyed by integer value', () {
      expect(AudioEncodingType.values.length, 2);
      expect(AudioEncodingType.values[-1],
          AudioEncodingType.encodingTypeInvalid);
      expect(AudioEncodingType.values[0], AudioEncodingType.encodingTypeRaw);
    });

    test('should be equal to itself and have matching hashCode', () {
      const a = AudioEncodingType.encodingTypeRaw;
      const b = AudioEncodingType.encodingTypeRaw;

      expect(a == b, isTrue);
      expect(a.hashCode, b.hashCode);
    });

    test('should not be equal to a different constant', () {
      expect(
          AudioEncodingType.encodingTypeRaw ==
              AudioEncodingType.encodingTypeInvalid,
          isFalse);
    });

    test('should return false when compared to a non-AudioEncodingType object',
        () {
      const Object otherInt = 0;
      const Object? otherNull = null;
      expect(AudioEncodingType.encodingTypeRaw == otherInt, isFalse);
      expect(AudioEncodingType.encodingTypeRaw == otherNull, isFalse);
    });
  });
}
