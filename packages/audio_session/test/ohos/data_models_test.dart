import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OhosInterruptEvent', () {
    group('constructor', () {
      test('should store all three required fields when constructed', () {
        final event = OhosInterruptEvent(
          eventType: OhosInterruptType.interruptTypeBegin,
          forceType: OhosInterruptForceType.interruptForce,
          hintType: OhosInterruptHint.interruptHintPause,
        );

        expect(event.eventType, OhosInterruptType.interruptTypeBegin);
        expect(event.forceType, OhosInterruptForceType.interruptForce);
        expect(event.hintType, OhosInterruptHint.interruptHintPause);
      });

      test('should accept every OhosInterruptForceType member', () {
        for (final force in OhosInterruptForceType.values) {
          final event = OhosInterruptEvent(
            eventType: OhosInterruptType.interruptTypeEnd,
            forceType: force,
            hintType: OhosInterruptHint.interruptHintNone,
          );
          expect(event.forceType, force);
        }
      });

      test('should accept every OhosInterruptHint member', () {
        for (final hint in OhosInterruptHint.values) {
          final event = OhosInterruptEvent(
            eventType: OhosInterruptType.interruptTypeBegin,
            forceType: OhosInterruptForceType.interruptShare,
            hintType: hint,
          );
          expect(event.hintType, hint);
        }
      });

      test(
          'should rely on identity equality when two instances have identical fields',
          () {
        final a = OhosInterruptEvent(
          eventType: OhosInterruptType.interruptTypeBegin,
          forceType: OhosInterruptForceType.interruptForce,
          hintType: OhosInterruptHint.interruptHintNone,
        );
        final b = OhosInterruptEvent(
          eventType: OhosInterruptType.interruptTypeBegin,
          forceType: OhosInterruptForceType.interruptForce,
          hintType: OhosInterruptHint.interruptHintNone,
        );

        // OhosInterruptEvent does not override ==, so distinct instances are
        // not considered equal even with identical field values.
        expect(identical(a, a), isTrue);
        expect(a == b, isFalse);
        expect(a == Object(), isFalse);
      });
    });
  });

  group('OhosInterruptType', () {
    group('constants and index', () {
      test('should expose index 1 for interruptTypeBegin', () {
        expect(OhosInterruptType.interruptTypeBegin.index, 1);
      });

      test('should expose index 2 for interruptTypeEnd', () {
        expect(OhosInterruptType.interruptTypeEnd.index, 2);
      });
    });

    group('values map', () {
      test('should contain exactly two entries keyed by 1 and 2', () {
        expect(OhosInterruptType.values.length, 2);
        expect(OhosInterruptType.values.containsKey(1), isTrue);
        expect(OhosInterruptType.values.containsKey(2), isTrue);
      });

      test('should map key 1 to interruptTypeBegin (same instance)', () {
        expect(OhosInterruptType.values[1],
            same(OhosInterruptType.interruptTypeBegin));
      });

      test('should map key 2 to interruptTypeEnd (same instance)', () {
        expect(OhosInterruptType.values[2],
            same(OhosInterruptType.interruptTypeEnd));
      });

      test('should return null for an out-of-range / missing key', () {
        expect(OhosInterruptType.values[0], isNull);
        expect(OhosInterruptType.values[3], isNull);
        expect(OhosInterruptType.values[-1], isNull);
      });
    });

    group('value getter', () {
      // The extension getter is `int get value => index;` — the index already
      // holds the platform value (1 = begin, 2 = end).
      test('should return 1 for interruptTypeBegin', () {
        expect(OhosInterruptType.interruptTypeBegin.value, 1);
      });

      test('should return 2 for interruptTypeEnd', () {
        expect(OhosInterruptType.interruptTypeEnd.value, 2);
      });
    });
  });

  group('OhosInterruptForceType', () {
    test('should expose two members in declaration order', () {
      expect(OhosInterruptForceType.values.length, 2);
      expect(OhosInterruptForceType.values[0],
          OhosInterruptForceType.interruptForce);
      expect(OhosInterruptForceType.values[1],
          OhosInterruptForceType.interruptShare);
    });
  });

  group('OhosInterruptHint', () {
    test('should expose six members with the declared first and last', () {
      expect(OhosInterruptHint.values.length, 6);
      expect(OhosInterruptHint.values.first,
          OhosInterruptHint.interruptHintNone);
      expect(OhosInterruptHint.values.last,
          OhosInterruptHint.interruptHintUnduck);
    });
  });

  group('OhosInterruptListernerRequest', () {
    group('constructor and fields', () {
      test('should store audioAttributes and isOnListener when constructed',
          () {
        const attrs = OhosAudioAttributes();
        void callback(AudioSessionDeactivatedReason focus) {}

        final request = OhosInterruptListernerRequest(
          audioAttributes: attrs,
          onAudioFocusChanged: callback,
          isOnListener: true,
        );

        expect(request.audioAttributes, attrs);
        expect(request.isOnListener, isTrue);
        expect(request.onAudioFocusChanged, same(callback));
      });

      test('should default audioAttributes to null when omitted', () {
        final request = OhosInterruptListernerRequest(
          onAudioFocusChanged: (_) {},
          isOnListener: false,
        );

        expect(request.audioAttributes, isNull);
        expect(request.isOnListener, isFalse);
      });

      test('should store a callable onAudioFocusChanged callback', () {
        AudioSessionDeactivatedReason? seen;
        void callback(AudioSessionDeactivatedReason focus) {
          seen = focus;
        }

        final request = OhosInterruptListernerRequest(
          onAudioFocusChanged: callback,
          isOnListener: true,
        );

        request
            .onAudioFocusChanged(AudioSessionDeactivatedReason.deactivatedTimeout);

        expect(seen, AudioSessionDeactivatedReason.deactivatedTimeout);
      });
    });

    group('toJson', () {
      test(
          'should serialize null audioAttributes and the isOnListener flag when no attributes are set',
          () {
        final request = OhosInterruptListernerRequest(
          onAudioFocusChanged: (_) {},
          isOnListener: false,
        );

        final json = request.toJson();

        expect(json['audioAttributes'], isNull);
        expect(json['isOnListener'], false);
        expect(json.keys.toSet(), {'audioAttributes', 'isOnListener'});
      });

      test(
          'should serialize audioAttributes via its own toJson when provided',
          () {
        const attrs = OhosAudioAttributes(); // all defaults
        final request = OhosInterruptListernerRequest(
          audioAttributes: attrs,
          onAudioFocusChanged: (_) {},
          isOnListener: true,
        );

        final json = request.toJson();

        expect(json['isOnListener'], true);
        final attrsJson = json['audioAttributes'] as Map<String, dynamic>;
        // Default OhosAudioAttributes.toJson():
        // streamUsage=0, samplingRate=48000, channels=2, sampleFormat=1,
        // encodingType=0.
        expect(attrsJson['streamUsage'], 0);
        expect(attrsJson['samplingRate'], 48000);
        expect(attrsJson['channels'], 2);
        expect(attrsJson['sampleFormat'], 1);
        expect(attrsJson['encodingType'], 0);
      });
    });
  });

  group('OhosAudioDeviceDescriptor', () {
    OhosAudioDeviceDescriptor build({
      DeviceRole role = DeviceRole.outputDevice,
      DeviceType type = DeviceType.speaker,
      int id = 5,
      String name = 'speaker',
      String address = 'addr-1',
      List<int> sampleRates = const [44100, 48000],
      List<int> channelCounts = const [1, 2],
      List<int> channelMasks = const [1, 3],
      String displayName = 'Speaker',
      AudioEncodingType? encodingTypes,
    }) =>
        OhosAudioDeviceDescriptor(
          deviceRole: role,
          deviceType: type,
          id: id,
          name: name,
          address: address,
          sampleRates: sampleRates,
          channelCounts: channelCounts,
          channelMasks: channelMasks,
          displayName: displayName,
          encodingTypes: encodingTypes,
        );

    group('constructor and field access', () {
      test('should store every required field when constructed', () {
        final descriptor = build();

        expect(descriptor.deviceRole, DeviceRole.outputDevice);
        expect(descriptor.deviceType, DeviceType.speaker);
        expect(descriptor.id, 5);
        expect(descriptor.name, 'speaker');
        expect(descriptor.address, 'addr-1');
        expect(descriptor.sampleRates, [44100, 48000]);
        expect(descriptor.channelCounts, [1, 2]);
        expect(descriptor.channelMasks, [1, 3]);
        expect(descriptor.displayName, 'Speaker');
      });

      test('should default encodingTypes to null when omitted', () {
        final descriptor = build();

        expect(descriptor.encodingTypes, isNull);
      });

      test('should store encodingTypes when provided', () {
        final descriptor =
            build(encodingTypes: AudioEncodingType.encodingTypeRaw);

        expect(descriptor.encodingTypes,
            AudioEncodingType.encodingTypeRaw);
      });
    });

    group('boundary values', () {
      test(
          'should accept id 0 and empty lists with empty strings (lower boundary)',
          () {
        final descriptor = build(
          role: DeviceRole.inputDevice,
          type: DeviceType.invalid,
          id: 0,
          name: '',
          address: '',
          sampleRates: const [],
          channelCounts: const [],
          channelMasks: const [],
          displayName: '',
        );

        expect(descriptor.id, 0);
        expect(descriptor.deviceType, DeviceType.invalid);
        expect(descriptor.sampleRates, isEmpty);
        expect(descriptor.channelCounts, isEmpty);
        expect(descriptor.channelMasks, isEmpty);
        expect(descriptor.name, '');
        expect(descriptor.address, '');
        expect(descriptor.displayName, '');
      });

      test('should accept a negative id', () {
        final descriptor = build(id: -1);

        expect(descriptor.id, -1);
      });

      test('should preserve a single-element sampleRates list', () {
        final descriptor = build(sampleRates: const [48000]);

        expect(descriptor.sampleRates, [48000]);
        expect(descriptor.sampleRates.length, 1);
      });

      test('should preserve the provided list identity for sampleRates', () {
        const rates = [44100, 48000, 96000];
        final descriptor = build(sampleRates: rates);

        expect(descriptor.sampleRates, same(rates));
      });
    });
  });

  group('AudioEncodingType (encodingTypes equality)', () {
    test('should expose value -1 for encodingTypeInvalid', () {
      expect(AudioEncodingType.encodingTypeInvalid.value, -1);
    });

    test('should expose value 0 for encodingTypeRaw', () {
      expect(AudioEncodingType.encodingTypeRaw.value, 0);
    });

    test('should contain two entries in values map', () {
      expect(AudioEncodingType.values.length, 2);
      expect(AudioEncodingType.values[-1],
          same(AudioEncodingType.encodingTypeInvalid));
      expect(AudioEncodingType.values[0],
          same(AudioEncodingType.encodingTypeRaw));
    });

    test('should be equal when two instances share the same value', () {
      const a = AudioEncodingType.encodingTypeRaw;
      const b = AudioEncodingType.encodingTypeRaw;

      expect(a == b, isTrue);
    });

    test('should not be equal when values differ', () {
      expect(
          AudioEncodingType.encodingTypeRaw ==
              AudioEncodingType.encodingTypeInvalid,
          isFalse);
    });

    test('should not be equal to a non-AudioEncodingType object', () {
      expect(AudioEncodingType.encodingTypeRaw == 0, isFalse);
      expect(AudioEncodingType.encodingTypeRaw == Object(), isFalse);
    });

    test('should share hashCode for equal values', () {
      expect(AudioEncodingType.encodingTypeRaw.hashCode,
          AudioEncodingType.encodingTypeRaw.hashCode);
      expect(AudioEncodingType.encodingTypeRaw.hashCode, 0.hashCode);
      expect(AudioEncodingType.encodingTypeInvalid.hashCode, (-1).hashCode);
    });
  });
}
