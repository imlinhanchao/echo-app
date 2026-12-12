import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DevicesFlags', () {
    group('constant values', () {
      test('should expose value 0 for noneDevicesFlag', () {
        expect(DevicesFlags.noneDevicesFlag.value, 0);
      });

      test('should expose value 1 for outputDevicesFlag', () {
        expect(DevicesFlags.outputDevicesFlag.value, 1);
      });

      test('should expose value 2 for inputDevicesFlag', () {
        expect(DevicesFlags.inputDevicesFlag.value, 2);
      });

      test('should expose value 3 for allDevicesFlag', () {
        expect(DevicesFlags.allDevicesFlag.value, 3);
      });

      test('should expose value 4 for distributedOutputDevicesFlag', () {
        expect(DevicesFlags.distributedOutputDevicesFlag.value, 4);
      });

      test('should expose value 8 for distributedInputDevicesFlag', () {
        expect(DevicesFlags.distributedInputDevicesFlag.value, 8);
      });

      test('should expose value 12 for addDistributedDevicesFlag', () {
        expect(DevicesFlags.addDistributedDevicesFlag.value, 12);
      });
    });

    group('constructor', () {
      test('should store the provided value when constructed', () {
        const flags = DevicesFlags(7);
        expect(flags.value, 7);
      });

      test('should store boundary value 0 when constructed', () {
        const flags = DevicesFlags(0);
        expect(flags.value, 0);
      });

      test('should store negative value when constructed', () {
        const flags = DevicesFlags(-1);
        expect(flags.value, -1);
      });

      test(
          'should equal noneDevicesFlag when constructed with const DevicesFlags(0)',
          () {
        const zero = DevicesFlags(0);
        expect(zero, DevicesFlags.noneDevicesFlag);
        expect(zero.value, DevicesFlags.noneDevicesFlag.value);
      });
    });

    group('operator | (union)', () {
      test(
          'should return allDevicesFlag when unioning outputDevicesFlag and inputDevicesFlag',
          () {
        final result = DevicesFlags.outputDevicesFlag |
            DevicesFlags.inputDevicesFlag;
        expect(result, DevicesFlags.allDevicesFlag);
        expect(result.value, 3);
      });

      test(
          'should return addDistributedDevicesFlag when unioning distributed output and input flags',
          () {
        final result = DevicesFlags.distributedOutputDevicesFlag |
            DevicesFlags.distributedInputDevicesFlag;
        expect(result, DevicesFlags.addDistributedDevicesFlag);
        expect(result.value, 12);
      });

      test('should return same value when unioning a flag with itself', () {
        final result =
            DevicesFlags.outputDevicesFlag | DevicesFlags.outputDevicesFlag;
        expect(result, DevicesFlags.outputDevicesFlag);
        expect(result.value, 1);
      });

      test('should return the other operand when unioning with noneDevicesFlag',
          () {
        final result =
            DevicesFlags.noneDevicesFlag | DevicesFlags.inputDevicesFlag;
        expect(result, DevicesFlags.inputDevicesFlag);
        expect(result.value, 2);
      });

      test('should be commutative for union', () {
        final left = DevicesFlags.outputDevicesFlag |
            DevicesFlags.distributedInputDevicesFlag;
        final right = DevicesFlags.distributedInputDevicesFlag |
            DevicesFlags.outputDevicesFlag;
        expect(left, right);
        expect(left.value, 9);
      });
    });

    group('operator & (intersection)', () {
      test(
          'should return noneDevicesFlag when intersecting outputDevicesFlag and inputDevicesFlag',
          () {
        final result =
            DevicesFlags.outputDevicesFlag & DevicesFlags.inputDevicesFlag;
        expect(result, DevicesFlags.noneDevicesFlag);
        expect(result.value, 0);
      });

      test(
          'should return noneDevicesFlag when intersecting disjoint distributed flags',
          () {
        final result = DevicesFlags.distributedOutputDevicesFlag &
            DevicesFlags.distributedInputDevicesFlag;
        expect(result, DevicesFlags.noneDevicesFlag);
        expect(result.value, 0);
      });

      test(
          'should return distributedOutputDevicesFlag when intersecting addDistributedDevicesFlag with distributedOutputDevicesFlag',
          () {
        final result = DevicesFlags.addDistributedDevicesFlag &
            DevicesFlags.distributedOutputDevicesFlag;
        expect(result, DevicesFlags.distributedOutputDevicesFlag);
        expect(result.value, 4);
      });

      test(
          'should return distributedInputDevicesFlag when intersecting addDistributedDevicesFlag with distributedInputDevicesFlag',
          () {
        final result = DevicesFlags.addDistributedDevicesFlag &
            DevicesFlags.distributedInputDevicesFlag;
        expect(result, DevicesFlags.distributedInputDevicesFlag);
        expect(result.value, 8);
      });

      test('should return same value when intersecting a flag with itself', () {
        final result =
            DevicesFlags.outputDevicesFlag & DevicesFlags.outputDevicesFlag;
        expect(result, DevicesFlags.outputDevicesFlag);
        expect(result.value, 1);
      });

      test(
          'should return noneDevicesFlag when intersecting any flag with noneDevicesFlag',
          () {
        final result =
            DevicesFlags.allDevicesFlag & DevicesFlags.noneDevicesFlag;
        expect(result, DevicesFlags.noneDevicesFlag);
        expect(result.value, 0);
      });
    });

    group('contains', () {
      test(
          'should return true when allDevicesFlag contains outputDevicesFlag',
          () {
        expect(
            DevicesFlags.allDevicesFlag.contains(DevicesFlags.outputDevicesFlag),
            isTrue);
      });

      test(
          'should return true when allDevicesFlag contains inputDevicesFlag',
          () {
        expect(
            DevicesFlags.allDevicesFlag.contains(DevicesFlags.inputDevicesFlag),
            isTrue);
      });

      test(
          'should return true when a flag contains itself',
          () {
        expect(DevicesFlags.outputDevicesFlag
            .contains(DevicesFlags.outputDevicesFlag), isTrue);
      });

      test(
          'should return true when addDistributedDevicesFlag contains distributedOutputDevicesFlag',
          () {
        expect(
            DevicesFlags.addDistributedDevicesFlag
                .contains(DevicesFlags.distributedOutputDevicesFlag),
            isTrue);
      });

      test(
          'should return true when addDistributedDevicesFlag contains distributedInputDevicesFlag',
          () {
        expect(
            DevicesFlags.addDistributedDevicesFlag
                .contains(DevicesFlags.distributedInputDevicesFlag),
            isTrue);
      });

      test(
          'should return false when outputDevicesFlag contains inputDevicesFlag',
          () {
        expect(
            DevicesFlags.outputDevicesFlag
                .contains(DevicesFlags.inputDevicesFlag),
            isFalse);
      });

      test(
          'should return false when noneDevicesFlag contains outputDevicesFlag',
          () {
        expect(
            DevicesFlags.noneDevicesFlag
                .contains(DevicesFlags.outputDevicesFlag),
            isFalse);
      });

      test(
          'should return false when outputDevicesFlag contains allDevicesFlag',
          () {
        expect(
            DevicesFlags.outputDevicesFlag.contains(DevicesFlags.allDevicesFlag),
            isFalse);
      });

      test(
          'should return true when noneDevicesFlag contains noneDevicesFlag',
          () {
        expect(
            DevicesFlags.noneDevicesFlag.contains(DevicesFlags.noneDevicesFlag),
            isTrue);
      });
    });

    group('equality', () {
      test('should be equal when two instances have the same value', () {
        const a = DevicesFlags(3);
        const b = DevicesFlags(3);
        expect(a, b);
        expect(a == b, isTrue);
      });

      test('should not be equal when two instances have different values', () {
        const a = DevicesFlags(1);
        const b = DevicesFlags(2);
        expect(a == b, isFalse);
      });

      test('should equal allDevicesFlag when constructed with value 3', () {
        const flags = DevicesFlags(3);
        expect(flags, DevicesFlags.allDevicesFlag);
      });

      test('should not be equal to a non-DevicesFlags object', () {
        const flags = DevicesFlags(1);
        expect(flags == '1', isFalse);
        expect(flags == 1, isFalse);
        expect(flags == Object(), isFalse);
      });
    });

    group('hashCode', () {
      test('should be equal for instances with the same value', () {
        const a = DevicesFlags(4);
        const b = DevicesFlags(4);
        expect(a.hashCode, b.hashCode);
      });

      test(
          'should equal hashCode of the underlying int value',
          () {
        const flags = DevicesFlags(12);
        expect(flags.hashCode, 12.hashCode);
      });

      test(
          'should match hashCode of noneDevicesFlag for const DevicesFlags(0)',
          () {
        const zero = DevicesFlags(0);
        expect(zero.hashCode, DevicesFlags.noneDevicesFlag.hashCode);
      });
    });
  });
}
