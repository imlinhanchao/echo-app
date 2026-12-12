// Main entry suite for audio_session, organized by module. The per-platform
// details live in the sub-directories next to this file:
//
// - test/android/  AndroidAudioManager and Android data classes
// - test/core/     AudioSession, AudioSessionConfiguration and shared models
// - test/darwin/   AVAudioSession and darwin data classes
// - test/ohos/     OhosAudioManager and OHOS data classes
// - test/web/      AudioSessionWeb
//
// This file asserts the library entry point exports the full public surface
// so accidental removals of an export break a test.
import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('audio_session library entry', () {
    group('exports', () {
      test('should export the core session API', () {
        expect(AudioSession, isNotNull);
        expect(AudioSessionConfiguration, isNotNull);
        expect(AudioInterruptionEvent, isNotNull);
        expect(AudioDevicesChangedEvent, isNotNull);
        expect(AudioDevice, isNotNull);
      });

      test('should export the platform manager API', () {
        expect(AndroidAudioManager, isNotNull);
        expect(AVAudioSession, isNotNull);
        expect(OhosAudioManager, isNotNull);
      });
    });
  });
}
