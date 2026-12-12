## 0.2.4-ohos-1.0.0 - 2026.10

### Added
* Add Hypium unit tests for `AudioSessionPlugin` and `OhosAudioManager`, and wire the plugin `ohosTest` module. ([#54](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/54))
* Adapt to Flutter OHOS 3.41 and 3.44. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Export `OhosAudioManager` from the OHOS HAR `index.ets` so hosts can import the native manager. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Add MethodChannel argument type checks (`requireArgTypes`) for OHOS `OhosAudioManager` entry points. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Add `OhosAudioManager.resetGlobalState()` to dispose the shared singleton and system listeners. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))

### Changed
* Bump the plugin to upstream `audio_session` 0.2.4 and migrate the Android Gradle build to AGP 9 / Kotlin DSL (`.kts`). ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))

### Fixed
* Wrap OHOS `onConfigurationChanged` MethodChannel payload in a List so Dart unpacks `args[0]` correctly, matching Android/iOS/Web. ([#54](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/54))
* Serialize `AndroidAudioFocusRequest` as `audioAttributes` so Android `requestAudioFocus` no longer ignores attributes. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Accept null MethodCall arguments in `AVAudioSession` and `OhosAudioManager` handlers to avoid throws. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Query live `availableCommunicationDevices` in Android `setCommunicationDevice` instead of a stale cache. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Return `OhosInterruptType.index` from `.value` so `interruptTypeEnd` no longer throws and begin/end map to 1/2. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Isolate `AudioSessionPlugin` configuration per engine instance and broadcast `onConfigurationChanged` only on the current channel. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Restore the `audioSessionDeactivated` listener in `ensureListeners` after Ability recreate. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Fail OHOS MethodChannel calls with `requireSingleton` when the shared manager is null instead of returning undefined. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))
* Route `deviceChange` / `audioSessionDeactivated` callbacks through a static `Singleton.current` reference to break cycles, and track `deviceChange` with `isDeviceChangeListenerActive`. ([#51](https://gitcode.com/CPF-Flutter/flutter_audio_session/pulls/51))

## 0.2.2-ohos-1.0.1 - 2026.8

### Added
* Implement `AbilityAware` on `AudioSessionPlugin` with `ensureSystemListeners` / `releaseSystemListeners` to restore or release `deviceChange` and `audioSessionDeactivated` listeners across Ability recreate. (PR ID)
* Add MethodChannel argument validation (`requireArgs`) for OHOS `OhosAudioManager` and `AudioSessionPlugin` entry points. (PR ID)
* Add unit tests for core `AudioSession` / `AudioSessionConfiguration`, OHOS models and manager proxies, and Android / Darwin API surfaces; add `mocktail` and `coverage` as dev dependencies. (PR ID)

### Changed
* Return `UnsupportedOperation` for OHOS public-SDK / system-only APIs instead of silently returning null: `setMicrophoneMute` (requires `MANAGE_AUDIO_CONFIG`), Bluetooth SCO APIs, `setMode` / `setAudioScene`, `dispatchMediaKeyEvent`, `setAllowedCapturePolicy` / `getAllowedCapturePolicy`, `generateAudioSessionId`, `getProperty`, and `adjustSuggestedStreamVolume`. (PR ID)
* Split the OHOS example API coverage page into separate AudioSession / OhosAudioManager routes so the two pages are not mounted together. (PR ID)

### Fixed
* Complete async OHOS MethodChannel void calls via `MethodResult.success` / `MethodResult.error` (for example `setSpeakerphoneOn`, volume adjust / set, `setAudioParameter`) so Dart Futures no longer hang or miss failures. (PR ID)
* Release `deviceChange` and `audioSessionDeactivated` callbacks with matching `off` and break callback circular references to avoid listener leaks. (PR ID)
* Clear shared static `AudioSessionPlugin` configuration when the last plugin instance detaches from the engine. (PR ID)
* Normalize configuration numeric fields to integers in OHOS `setConfiguration` before echoing `onConfigurationChanged`, so Dart `fromJson` does not fail on MethodChannel doubles. (PR ID)
* Fix `setInterruptionEventListener` to treat `isOnListener` as bool, store pending `audioAttributes`, and avoid stacking anonymous interruption callbacks. (PR ID)
* Show `devicesChangedEventStream` logs in the example: drop competing `OhosAudioManager` device listeners from the demo page, and subscribe via `AudioSession.devicesChangedEventStream` on the OHOS API page. (PR ID)
* Treat OHOS `setActive(false)` as success when the session is already inactive or `deactivateAudioSession` returns 6800301, so repeated deactivate no longer fails. (PR ID)

## 0.2.2-ohos.1.0.0

* TAG 0.2.2-ohos.1.0.0
