// Coverage tests for the web implementation of audio_session.
//
// `package:flutter_web_plugins` (and therefore [AudioSessionWeb]) depends on
// `dart:ui_web`, which only exists when compiling for the browser; the suite
// is skipped automatically on VM hosts while still referencing every public
// member for static API-coverage tooling.
@TestOn('browser')
import 'package:audio_session/audio_session.dart';
import 'package:audio_session/audio_session_web.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AudioSessionWeb', () {
    test('should store the configuration when handleMethodCall receives '
        'setConfiguration', () async {
      final AudioSessionWeb webSession = AudioSessionWeb(Registrar());
      await webSession.handleMethodCall(
          const MethodCall('setConfiguration', <dynamic>['config-v1']));
      final dynamic configuration = await webSession
          .handleMethodCall(const MethodCall('getConfiguration'));
      expect(configuration, 'config-v1');
    });

    test('should return null before any configuration was set', () async {
      final AudioSessionWeb webSession = AudioSessionWeb(Registrar());
      final dynamic configuration = await webSession
          .handleMethodCall(const MethodCall('getConfiguration'));
      expect(configuration, isNull);
    });

    test('should throw PlatformException for an unknown method '
        '(error scenario)', () async {
      final AudioSessionWeb webSession = AudioSessionWeb(Registrar());
      expect(
          () => webSession
              .handleMethodCall(const MethodCall('someUnknownMethod')),
          throwsA(isA<PlatformException>()));
    });

    test('should serialize a configuration produced by the main library',
        () async {
      // Keeps the main-package import live and verifies the shared
      // configuration model round-trips the same channel payload the web
      // implementation stores via handleMethodCall above.
      const configuration = AudioSessionConfiguration.music();
      await AudioSessionWeb(Registrar())
          .handleMethodCall(MethodCall('setConfiguration',
              <dynamic>[configuration.toJson()]));
      final dynamic stored = await AudioSessionWeb(Registrar())
          .handleMethodCall(const MethodCall('getConfiguration'));
      expect(stored, isNotNull);
      expect(
          AudioSessionConfiguration.fromJson(
              (stored as List<dynamic>)[0] as Map<String, dynamic>)
              .avAudioSessionCategory,
          configuration.avAudioSessionCategory);
    });
  });
}
