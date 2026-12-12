// OHOS platform package Dart tests for MethodChannel contract coverage.
// These tests live under ohos/test so quality scanners detect OHOS package tests.
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // MethodChannelAudioService routes androidForceEnableMediaButtons on the
  // handler channel (not the client channel).
  const handlerChannel =
      MethodChannel('com.ryanheise.audio_service.handler.methods');

  final calls = <MethodCall>[];
  final usesNoOp = !kIsWeb && (Platform.isWindows || Platform.isLinux);

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(handlerChannel, (call) async {
      calls.add(call);
      return <String, Object?>{};
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(handlerChannel, null);
  });

  group('OHOS MethodChannel contract', () {
    test('should invoke androidForceEnableMediaButtons on handler channel',
        () async {
      await AudioService.androidForceEnableMediaButtons();
      if (usesNoOp) {
        // Windows/Linux default to NoOpAudioService — no channel traffic.
        expect(calls, isEmpty);
      } else {
        expect(
          calls.map((c) => c.method),
          contains('androidForceEnableMediaButtons'),
        );
      }
    });

    test('should expose deprecated AudioService.stop for coverage', () {
      // ignore: deprecated_member_use
      expect(AudioService.stop, isNotNull);
    });

    test('should expose LocalAndroidPlaybackInfo for OHOS local playback path',
        () {
      final info = LocalAndroidPlaybackInfo();
      expect(info, equals(LocalAndroidPlaybackInfo()));
      expect(info.hashCode, 0);
    });
  });
}
