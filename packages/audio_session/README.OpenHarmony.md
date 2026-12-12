> Template version: v0.0.1

<p align="center">
  <h1 align="center"> <code>audio_session</code> </h1>
</p>

This project is based on [audio_session](https://pub.dev/packages/audio_session).

## 1. Installation and Usage

### 1.1 Installation

Go to the project directory and add the following dependencies in pubspec.yaml

<!-- tabs:start -->

#### pubspec.yaml

```yaml
---
dependencies:
  audio_session:
    git:
      url: https://gitcode.com/CPF-Flutter/flutter_audio_session.git
      # ref: Select the TAG version that matches your Flutter framework version from the table below
      ref: TAG  # Select a TAG from the TAG version mapping table below
```

Execute Command

```bash
flutter pub get
```

> TAG naming rule: `original version-ohos-version number-betax`, changes between different TAGs can be found in CHANGELOG.OpenHarmony.md.

| Flutter Framework Version | TAG Name               | Branch Name |
| ------------------------- | ----------------------- | ----------- |
| 3.7              | 0.1.18-ohos-1.0.0-beta.1 | master |
| 3.22             | 0.1.21-ohos-1.0.0-beta.1 | br_v0.1.21_ohos |
| 3.27             | 0.2.2-ohos-1.0.1 | br_v0.2.2_ohos |
| 3.35             | 0.2.2-ohos-1.0.1 | br_v0.2.2_ohos |
| 3.41             | 0.2.4-ohos-1.0.0 | br_3.41 |
| 3.44             | 0.2.4-ohos-1.0.0 | br_3.41 |

> Upgrade / migration notes:
> - When upgrading across Flutter framework versions (e.g. 3.7 → 3.27 / 3.35), update the `ref` in `pubspec.yaml` to the matching TAG and run `flutter pub get`. Each TAG is bound to a specific OHOS Flutter SDK; using an unmatched combination may cause build failures.
> - The OHOS implementation is API-compatible across TAGs; existing Dart call sites (`AudioSession.instance`, `OhosAudioManager()`, etc.) do not need code changes when upgrading.
> - If you fork from an older branch, prefer rebasing onto the target branch (`br_v0.2.2_ohos`) rather than cherry-picking, to keep the `ohos/` native layer and the Dart proxy layer in sync.

<!-- tabs:end -->

### 1.2 Usage

The full runnable demo is at [example/lib/main.dart](./example/lib/main.dart). The recommended call chain is: **import → obtain the session → configure → activate**.

```dart
import 'package:audio_session/audio_session.dart';

// 1. Obtain the singleton audio session.
final session = await AudioSession.instance;

// 2. Configure it (the same API works on iOS/Android/OHOS).
await session.configure(const AudioSessionConfiguration.speech());

// 3. Activate the session. On OHOS the underlying AudioManager activates an
//    AudioSessionStrategy with the requested concurrency mode.
await session.setActive(true);
```

For OHOS-specific capabilities exposed through the platform proxy `OhosAudioManager`, import the OHOS module and use the typed API directly:

```dart
import 'package:audio_session/src/ohos.dart';

// OHOS-only: query audio devices using the DevicesFlags bitmask.
final manager = OhosAudioManager();
final devices = await manager.getDevices(
  DevicesFlags.outputDevicesFlag | DevicesFlags.inputDevicesFlag,
);

// OHOS-only: listen for device add/remove events.
manager.setAudioDevicesAddedListener((added) {
  // added: List<OhosAudioDeviceDescriptor>
});
manager.setAudioDevicesRemovedListener((removed) {
  // removed: List<OhosAudioDeviceDescriptor>
});

// OHOS-only: receive audio interruption (deactivation) events.
await manager.setInterruptionEventListener(OhosInterruptListernerRequest(
  audioAttributes: OhosAudioAttributes(
    streamUsage: StreamUsage.music,
    samplingRate: AudioSamplingRate.sampleRate44100,
    channels: AudioChannel.channel2,
    sampleFormat: AudioSampleFormat.sampleFormatS16LE,
    encodingType: AudioEncodingType.encodingTypePcm,
  ),
  isOnListener: true,
  onAudioFocusChanged: (reason) {
    // reason: AudioSessionDeactivatedReason
  },
));
```

## 2. Constraints

### 2.1 OHOS environment setup

To build and run this plugin on OpenHarmony / HarmonyOS, prepare the toolchain below. Version combinations verified by this project are listed in [2.2 Compatibility](#22-compatibility).

1. **DevEco Studio**: install DevEco Studio and launch it once so its bundled SDKs (`ohpm`, `hvigor`, HarmonyOS SDK) are downloaded.
2. **OHOS command-line tools**: make sure `ohpm` and `hvigorw` are on your `PATH` (typically under `<DevEcoStudio>/tools/ohpm/bin` and `<DevEcoStudio>/tools/hvigor/bin`). Verify with `ohpm -v`.
3. **Flutter (OHOS branch)**: install the OHOS-enabled Flutter SDK (`flutter --version` should report an `-ohos` suffix, e.g. `3.27.5-ohos`). `Platform.isOhos` is used for platform detection.
4. **Build the example HAP**: from the `example/` directory, run:

   ```bash
   flutter pub get
   flutter build hap --debug
   # To disable the hvigor daemon for reproducible builds, set
   # execution.daemon=false in example/ohos/hvigor/hvigor-config.json5
   ```

5. **Install to device**: `hdc install <path-to-hap>`, or deploy through DevEco Studio.

### 2.2 Compatibility

This document is verified based on the following versions:

1. Flutter: 3.41.10-ohos-0.0.1; SDK: 6.1.0(21); IDE: DevEco Studio: 6.1.0.830; ROM: 6.23.0.100 SP6;
2. Flutter: 3.44.9+ohos-0.0.1-canary1; SDK: 6.1.0(21); IDE: DevEco Studio 26.0.0 Beta2; ROM: 7.0.0.102 SP8;

### 2.3 Platform limitations

The OHOS public SDK does not provide exact equivalents for every Android/iOS audio API. The main limitations are summarized below; see the [Appendix](#appendix-ohos-vs-androidios-platform-differences) for the full comparison.

- `setMicrophoneMute`: requires `ohos.permission.MANAGE_AUDIO_CONFIG` (system apps only). Third-party apps receive `UnsupportedOperation`. Read-only `isMicrophoneMute` remains available.
- `setAllowedCapturePolicy` / `setMode` / Bluetooth SCO helpers (`startBluetoothSco`, `stopBluetoothSco`, `setBluetoothScoOn`, `isBluetoothScoOn`, `isBluetoothScoAvailableOffCall`): **no public OHOS API**; these resolve to no-op/null results.
- `dispatchMediaKeyEvent` / `getProperty` / `adjustSuggestedStreamVolume`: not available on the OHOS public SDK; `UnsupportedOperation` is reported.
- Communication device APIs (`setCommunicationDevice`, `getCommunicationDevice`, `clearCommunicationDevice`, `getAvailableCommunicationDevices`): approximated with the public `CommunicationDeviceType.SPEAKER` only.
- `adjustStreamVolume` / `setStreamVolume` / `setRingerMode`: implemented via `AudioManager.setVolume` / `setRingerMode`; volume flags are accepted but ignored (OHOS has no `FLAG_*` equivalents).
- `getSystemVolumeInDb`: only `AudioVolumeType` is passed from Dart; native code fills in the current volume level and `SPEAKER` device, returning a rounded `int`.
- `channelIndexMasks` on device descriptors: not present on OHOS; encoded as an empty array.

## 3. API

> [!TIP] If the value of **Android Support/iOS Support/ohos Support** is **yes**, it means that the platform supports this property; **no** means the opposite; **partially** means some capabilities of this property are supported. The usage method is the same on different platforms and the ohos effect is the same as that of iOS or Android.

### OhosAudioManager API

| Name                           | Description                                              | Type     | Input                                                    | Output                                    | Android Support | iOS Support | ohos Support |
| ------------------------------ | -------------------------------------------------------- | -------- | -------------------------------------------------------- | ----------------------------------------- | ------------ | ----------------- | ------------- |
| setAudioDevicesAddedListener   | Sets a listener for audio devices added                  | function | `OhosOnAudioDevicesChanged` listener                     | /                                         | no           | no          | yes          |
| setAudioDevicesRemovedListener | Sets a listener for audio devices removed                | function | `OhosOnAudioDevicesChanged` listener                     | /                                         | no           | no          | yes          |
| setInterruptionEventListener   | Sets a listener for interruption events                  | function | `OhosInterruptListernerRequest` listernerRequest         | /                                         | no           | no          | yes          |
| setActive                      | Sets whether the audio session is active                 | function | `bool` active, {`AudioConcurrencyMode?` concurrencyMode} | `Future<bool>`                            | no           | no          | yes          |
| isVolumeUnadjustable           | Checks if the volume is unadjustable                     | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| getRingerMode                  | Gets the ringer mode                                     | function | /                                                        | `Future<AudioRingMode>`                   | no           | no          | yes          |
| getMaxVolume                   | Gets the maximum system volume for specified stream type | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| getMinVolume                   | Gets the minimum system volume for specified stream type | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| getVolume                      | Gets current system volume for specified stream type     | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| getSystemVolumeInDb            | Gets system volume in decibels for stream type           | function | `AudioVolumeType` streamType                             | `Future<int>`                             | no           | no          | yes          |
| isMute                         | Checks if specified stream type is muted                 | function | `AudioVolumeType` streamType                             | `Future<bool>`                            | no           | no          | yes          |
| getDevices                     | Gets all audio devices                                   | function | `DevicesFlags` flags                                     | `Future<List<OhosAudioDeviceDescriptor>>` | no           | no          | yes          |
| setSpeakerphoneOn              | Sets whether speakerphone is on                          | function | `bool` enabled                                           | `Future<void>`                            | no           | no          | yes          |
| isSpeakerphoneOn               | Checks if speakerphone is on                             | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| setMicrophoneMute              | Sets whether microphone is muted                         | function | `bool` enabled                                           | `Future<void>`                            | no           | no          | no (requires system permission `MANAGE_AUDIO_CONFIG`; third-party apps get UnsupportedOperation) |
| isMicrophoneMute               | Checks if microphone is muted                            | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| getAudioScene                  | Gets current audio scene                                 | function | /                                                        | `Future<AudioScene>`                      | no           | no          | yes          |
| isMusicActive                  | Checks if music is currently playing                     | function | /                                                        | `Future<bool>`                            | no           | no          | yes          |
| setAudioParameter              | Sets audio parameters                                    | function | `String` parameters, `String` value                      | `Future<void>`                            | no           | no          | yes          |
| getAudioParameter              | Gets audio parameters                                    | function | `String` key                                             | `Future<String>`                          | no           | no          | yes          |

#### Common query examples

```dart
import 'package:audio_session/src/ohos.dart';

final manager = OhosAudioManager();

// Ringer mode (silent / vibrate / normal).
final AudioRingMode mode = await manager.getRingerMode();

// Volume queries for the media stream.
final int current = await manager.getVolume(AudioVolumeType.media);
final int max = await manager.getMaxVolume(AudioVolumeType.media);
final int min = await manager.getMinVolume(AudioVolumeType.media);
final int db = await manager.getSystemVolumeInDb(AudioVolumeType.media);
final bool muted = await manager.isMute(AudioVolumeType.media);

// Whether system volume is fixed (cannot be adjusted).
final bool unadjustable = await manager.isVolumeUnadjustable();

// Current audio scene and playback state.
final AudioScene scene = await manager.getAudioScene();
final bool musicActive = await manager.isMusicActive();
```

### OhosInterruptEvent API

| Name      | Description             | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------- | ----------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| eventType | Type of interrupt event | enum | /     | /      | no           | no          | yes          |
| forceType | Type of interrupt force | enum | /     | /      | no           | no          | yes          |
| hintType  | Type of interrupt hint  | enum | /     | /      | no           | no          | yes          |

### OhosInterruptType API

| Name               | Description          | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------ | -------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| interruptTypeBegin | Begins the interrupt | enum | /     | /      | no           | no          | yes          |
| interruptTypeEnd   | Ends the interrupt   | enum | /     | /      | no           | no          | yes          |

### OhosInterruptTypeExtension API

Extension on `OhosInterruptType` for converting between the enum and its underlying integer value.

| Name  | Description                                                    | Type     | Input | Output  | Android Support | iOS Support | ohos Support |
| ----- | -------------------------------------------------------------- | -------- | ----- | ------- | ------------ | ----------------- | ------------- |
| value | Gets the platform integer value (`1` = begin, `2` = end)       | getter   | /     | `int`   | no           | no          | yes          |

### OhosInterruptForceType API

| Name           | Description        | Type | Input | Output | Android Support | iOS Support | ohos Support |
| -------------- | ------------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| interruptForce | Forceful interrupt | enum | /     | /      | no           | no          | yes          |
| interruptShare | Shared interrupt   | enum | /     | /      | no           | no          | yes          |

### OhosInterruptHint API

| Name                | Description | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | ----------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| interruptHintNone   | No hint     | enum | /     | /      | no           | no          | yes          |
| interruptHintResume | Resume hint | enum | /     | /      | no           | no          | yes          |
| interruptHintPause  | Pause hint  | enum | /     | /      | no           | no          | yes          |
| interruptHintStop   | Stop hint   | enum | /     | /      | no           | no          | yes          |
| interruptHintDuck   | Duck hint   | enum | /     | /      | no           | no          | yes          |
| interruptHintUnduck | Unduck hint | enum | /     | /      | no           | no          | yes          |

### AudioRingMode API

| Name              | Description         | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ----------------- | ------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| ringerModeSilent  | Silent ringer mode  | enum | /     | /      | no           | no          | yes          |
| ringerModeVibrate | Vibrate ringer mode | enum | /     | /      | no           | no          | yes          |
| ringerModeNormal  | Normal ringer mode  | enum | /     | /      | no           | no          | yes          |

### AudioScene API

| Name                | Description            | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | ---------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| audioSceneDefault   | Default audio scene    | enum | /     | /      | no           | no          | yes          |
| audioSceneRinging   | Ringing audio scene    | enum | /     | /      | no           | no          | yes          |
| audioScenePhoneCall | Phone call audio scene | enum | /     | /      | no           | no          | yes          |
| audioSceneVoiceChat | Voice chat audio scene | enum | /     | /      | no           | no          | yes          |

### AudioSessionDeactivatedReason API

| Name                     | Description                       | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------------ | --------------------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| deactivatedLowerPriority | Deactivated due to lower priority | enum | /     | /      | no           | no          | yes          |
| deactivatedTimeout       | Deactivated due to timeout        | enum | /     | /      | no           | no          | yes          |

### OhosAudioDeviceDescriptor API

| Name          | Description                      | Type              | Input | Output | Android Support | iOS Support | ohos Support |
| ------------- | -------------------------------- | ----------------- | ----- | ------ | ------------ | ----------------- | ------------- |
| deviceRole    | Device role                      | DeviceRole        | /     | /      | no           | no          | yes          |
| deviceType    | Device type                      | DeviceType        | /     | /      | no           | no          | yes          |
| id            | Device ID                        | int               | /     | /      | no           | no          | yes          |
| name          | Device name                      | String            | /     | /      | no           | no          | yes          |
| address       | Device address                   | String            | /     | /      | no           | no          | yes          |
| sampleRates   | List of supported sample rates   | List<int>         | /     | /      | no           | no          | yes          |
| channelCounts | List of supported channel counts | List<int>         | /     | /      | no           | no          | yes          |
| channelMasks  | List of supported channel masks  | List<int>         | /     | /      | no           | no          | yes          |
| displayName   | Display name                     | String            | /     | /      | no           | no          | yes          |
| encodingTypes | Supported encoding types         | AudioEncodingType | /     | /      | no           | no          | yes          |

### AudioEncodingType API

| Name                | Description           | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | --------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| encodingTypeInvalid | Invalid encoding type | enum | /     | /      | no           | no          | yes          |
| encodingTypeRaw     | Raw encoding type     | enum | /     | /      | no           | no          | yes          |

### DeviceRole API

| Name         | Description   | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------ | ------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| inputDevice  | Input device  | enum | /     | /      | no           | no          | yes          |
| outputDevice | Output device | enum | /     | /      | no           | no          | yes          |

### DeviceRoleExtension API

Extension on `DeviceRole` for converting a platform integer value back to the enum (used when decoding device descriptors).

| Name    | Description                                          | Type     | Input | Output      | Android Support | iOS Support | ohos Support |
| ------- | ---------------------------------------------------- | -------- | ----- | ----------- | ------------ | ----------------- | ------------- |
| getEnum | Converts `1`/`2` to `inputDevice`/`outputDevice`     | function | `int` | `DeviceRole` | no           | no          | yes          |

### DeviceType API

| Name            | Description                      | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------------- | -------------------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| invalid         | Invalid device                   | enum | /     | /      | no           | no          | yes          |
| earpiece        | Earpiece                         | enum | /     | /      | no           | no          | yes          |
| speaker         | Speaker                          | enum | /     | /      | no           | no          | yes          |
| wiredHeadset    | Wired headset                    | enum | /     | /      | no           | no          | yes          |
| wiredHeadphones | Wired headphones with microphone | enum | /     | /      | no           | no          | yes          |
| bluetoothSco    | Bluetooth SCO connection         | enum | /     | /      | no           | no          | yes          |
| bluetoothA2dp   | Bluetooth A2DP connection        | enum | /     | /      | no           | no          | yes          |
| mic             | Microphone                       | enum | /     | /      | no           | no          | yes          |
| usbHeadset      | USB headset                      | enum | /     | /      | no           | no          | yes          |
| defaultDevice   | Default device                   | enum | /     | /      | no           | no          | yes          |

### DeviceTypeExtension API

Extension on `DeviceType` providing two-way conversion between the enum and its platform integer value (e.g. `speaker` = `2`, `mic` = `15`, `defaultDevice` = `1000`).

| Name    | Description                                                    | type     | Input | Output      | Android Support | iOS Support | ohos Support |
| ------- | -------------------------------------------------------------- | -------- | ----- | ----------- | ------------ | ----------------- | ------------- |
| value   | Gets the platform integer value of the enum                    | getter   | /     | `int`       | no           | no          | yes          |
| getEnum | Converts a platform integer value back to the enum (unknown values map to `defaultDevice`) | function | `int` | `DeviceType` | no           | no          | yes          |

### AudioVolumeType API

| Name           | Description     | Type | Input | Output | Android Support | iOS Support | ohos Support |
| -------------- | --------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| voiceCall      | Voice call      | enum | /     | /      | no           | no          | yes          |
| ringTone       | Ringtone        | enum | /     | /      | no           | no          | yes          |
| media          | Media           | enum | /     | /      | no           | no          | yes          |
| alarm          | Alarm           | enum | /     | /      | no           | no          | yes          |
| accessibility  | Accessibility   | enum | /     | /      | no           | no          | yes          |
| voiceAssistant | Voice assistant | enum | /     | /      | no           | no          | yes          |
| ultraSonic     | Ultrasound      | enum | /     | /      | no           | no          | yes          |
| all            | All             | enum | /     | /      | no           | no          | yes          |

### AudioVolumeTypeExtension API

Extension on `AudioVolumeType` for converting the enum to its platform integer value (e.g. `media` = `3`, `all` = `100`).

| Name  | Description                                  | Type   | Input | Output | Android Support | iOS Support | ohos Support |
| ----- | -------------------------------------------- | ------ | ----- | ------ | ------------ | ----------------- | ------------- |
| value | Gets the platform integer value of the enum  | getter | /     | `int`  | no           | no          | yes          |

### OhosAudioAttributes API

| Name         | Description   | Type              | Input | Output | Android Support | iOS Support | ohos Support |
| ------------ | ------------- | ----------------- | ----- | ------ | ------------ | ----------------- | ------------- |
| streamUsage  | Stream usage  | StreamUsage       | /     | /      | no           | no          | yes          |
| samplingRate | Sampling rate | AudioSamplingRate | /     | /      | no           | no          | yes          |
| channels     | Channels      | AudioChannel      | /     | /      | no           | no          | yes          |
| sampleFormat | Sample format | AudioSampleFormat | /     | /      | no           | no          | yes          |
| encodingType | Encoding type | AudioEncodingType | /     | /      | no           | no          | yes          |

### StreamUsage API

| Name               | Description         | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------ | ------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| unknown            | Unknown usage       | enum | /     | /      | no           | no          | yes          |
| music              | Music               | enum | /     | /      | no           | no          | yes          |
| voiceCommunication | Voice communication | enum | /     | /      | no           | no          | yes          |
| voiceAssistant     | Voice assistant     | enum | /     | /      | no           | no          | yes          |
| alarm              | Alarm               | enum | /     | /      | no           | no          | yes          |
| voiceMessage       | Voice message       | enum | /     | /      | no           | no          | yes          |
| ringTone           | Ringtone            | enum | /     | /      | no           | no          | yes          |
| notification       | Notification        | enum | /     | /      | no           | no          | yes          |
| accessibility      | Accessibility       | enum | /     | /      | no           | no          | yes          |
| movie              | Movie               | enum | /     | /      | no           | no          | yes          |
| game               | Game                | enum | /     | /      | no           | no          | yes          |
| audioBook          | Audiobook           | enum | /     | /      | no           | no          | yes          |
| navigation         | Navigation          | enum | /     | /      | no           | no          | yes          |

### OhosInterruptListernerRequest API

| Name                | Description                      | Type                | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | -------------------------------- | ------------------- | ----- | ------ | ------------ | ----------------- | ------------- |
| audioAttributes     | Audio attributes                 | OhosAudioAttributes | /     | /      | no           | no          | yes          |
| onAudioFocusChanged | Callback for audio focus changes | function            | /     | /      | no           | no          | yes          |
| isOnListener        | Whether the listener is on       | bool                | /     | /      | no           | no          | yes          |

### AudioSamplingRate API

| Name            | Description           | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------------- | --------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| sampleRate8000  | 8000Hz sampling rate  | enum | /     | /      | no           | no          | yes          |
| sampleRate11025 | 11025Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate12000 | 12000Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate16000 | 16000Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate22050 | 22050Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate24000 | 24000Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate32000 | 32000Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate44100 | 44100Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate48000 | 48000Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate64000 | 64000Hz sampling rate | enum | /     | /      | no           | no          | yes          |
| sampleRate96000 | 96000Hz sampling rate | enum | /     | /      | no           | no          | yes          |

### AudioChannel API

| Name      | Description    | Type | Input | Output | Android Support | iOS Support | ohos Support |
| --------- | -------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| channel1  | Mono channel   | enum | /     | /      | no           | no          | yes          |
| channel2  | Stereo channel | enum | /     | /      | no           | no          | yes          |
| channel3  | 3-channel      | enum | /     | /      | no           | no          | yes          |
| channel4  | 4-channel      | enum | /     | /      | no           | no          | yes          |
| channel5  | 5-channel      | enum | /     | /      | no           | no          | yes          |
| channel6  | 6-channel      | enum | /     | /      | no           | no          | yes          |
| channel7  | 7-channel      | enum | /     | /      | no           | no          | yes          |
| channel8  | 8-channel      | enum | /     | /      | no           | no          | yes          |
| channel9  | 9-channel      | enum | /     | /      | no           | no          | yes          |
| channel10 | 10-channel     | enum | /     | /      | no           | no          | yes          |
| channel11 | 11-channel     | enum | /     | /      | no           | no          | yes          |
| channel12 | 12-channel     | enum | /     | /      | no           | no          | yes          |
| channel13 | 13-channel     | enum | /     | /      | no           | no          | yes          |
| channel14 | 14-channel     | enum | /     | /      | no           | no          | yes          |
| channel15 | 15-channel     | enum | /     | /      | no           | no          | yes          |
| channel16 | 16-channel     | enum | /     | /      | no           | no          | yes          |

### AudioSampleFormat API

| Name                | Description                         | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------- | ----------------------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| sampleFormatInvalid | Invalid format                      | enum | /     | /      | no           | no          | yes          |
| sampleFormatU8      | 8-bit unsigned integer              | enum | /     | /      | no           | no          | yes          |
| sampleFormatS16LE   | 16-bit signed integer little endian | enum | /     | /      | no           | no          | yes          |
| sampleFormatS24LE   | 24-bit signed integer little endian | enum | /     | /      | no           | no          | yes          |
| sampleFormatS32LE   | 32-bit signed integer little endian | enum | /     | /      | no           | no          | yes          |
| sampleFormatF32LE   | 32-bit floating point little endian | enum | /     | /      | no           | no          | yes          |

### AudioConcurrencyMode API

| Name                     | Description              | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------------------ | ------------------------ | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| concurrencyDefault       | Default concurrency mode | enum | /     | /      | no           | no          | yes          |
| concurrencyMixWithOthers | Mix with others          | enum | /     | /      | no           | no          | yes          |
| concurrencyDuckOthers    | Duck others              | enum | /     | /      | no           | no          | yes          |
| concurrencyPauseOthers   | Pause others             | enum | /     | /      | no           | no          | yes          |

### DevicesFlags API

Bitmask used by `OhosAudioManager.getDevices(flags)` to filter the returned audio devices. Flags can be combined with the bitwise operators below.

| Name                       | Description                                   | Type   | Input | Output | Android Support | iOS Support | ohos Support |
| -------------------------- | --------------------------------------------- | ------ | ----- | ------ | ------------ | ----------------- | ------------- |
| noneDevicesFlag            | No device flag (value `0`)                    | const  | /     | /      | no           | no          | yes          |
| outputDevicesFlag          | Output devices (value `1`)                    | const  | /     | /      | no           | no          | yes          |
| inputDevicesFlag           | Input devices (value `2`)                     | const  | /     | /      | no           | no          | yes          |
| allDevicesFlag             | All local devices (value `3`)                 | const  | /     | /      | no           | no          | yes          |
| distributedOutputDevicesFlag | Distributed output devices (value `4`)      | const  | /     | /      | no           | no          | yes          |
| distributedInputDevicesFlag  | Distributed input devices (value `8`)       | const  | /     | /      | no           | no          | yes          |
| addDistributedDevicesFlag  | All distributed devices (value `12`)          | const  | /     | /      | no           | no          | yes          |
| operator \|                | Returns the union of two flags                | method | `DevicesFlags` | `DevicesFlags` | no           | no          | yes          |
| operator &                 | Returns the intersection of two flags         | method | `DevicesFlags` | `DevicesFlags` | no           | no          | yes          |
| contains                   | Whether this flag set fully contains another  | method | `DevicesFlags` | `bool` | no           | no          | yes          |

### InterruptMode API

Audio interruption sharing mode for OHOS.

| Name          | Description                                 | Type | Input | Output | Android Support | iOS Support | ohos Support |
| ------------- | ------------------------------------------- | ---- | ----- | ------ | ------------ | ----------------- | ------------- |
| shareMode     | Multiple apps share the audio focus         | enum | /     | /      | no           | no          | yes          |
| indepentMode  | Exclusive (independent) audio focus         | enum | /     | /      | no           | no          | yes          |

### OhosOnAudioFocusChanged (typedef)

Callback signature invoked when an OHOS audio session is deactivated (an audio focus change occurs).

| Name                  | Description                                    | Type    | Input                            | Output | Android Support | iOS Support | ohos Support |
| --------------------- | ---------------------------------------------- | ------- | -------------------------------- | ------ | ------------ | ----------------- | ------------- |
| OhosOnAudioFocusChanged | Listener for audio focus / interruption events | typedef | `AudioSessionDeactivatedReason`  | `void` | no           | no          | yes          |

### OhosOnAudioDevicesChanged (typedef)

Callback signature invoked when OHOS audio devices are added or removed.

| Name                    | Description                          | Type    | Input                            | Output | Android Support | iOS Support | ohos Support |
| ----------------------- | ------------------------------------ | ------- | -------------------------------- | ------ | ------------ | ----------------- | ------------- |
| OhosOnAudioDevicesChanged | Listener for audio device change   | typedef | `List<OhosAudioDeviceDescriptor>`| `void` | no           | no          | yes          |

## 4. Known Issues

- On OHOS, calling `deactivateAudioSession` on an already-inactive audio session throws system error `6800301`. The plugin treats this case as idempotent success inside `setActive(false)`.
- After an Ability configuration change (e.g. screen rotation) the engine survives while the Ability is recreated; the plugin automatically restores the `deviceChange` listener and any Dart-registered interruption listener, so events continue without re-registration from Dart.
- `getCommunicationDevice` has no synchronous public API on OHOS; it is approximated with `isCommunicationDeviceActiveSync(SPEAKER)`, so only the speaker route is reported.

## 5. Others

- Source code adapted for OpenHarmony is maintained in the `ohos/` directory; the Dart-side OHOS implementation lives in `lib/src/ohos.dart`.
- Contributions and issue reports are welcome at the repository's issue tracker.

## 6. License

This project is licensed under [The MIT License (MIT)](./LICENSE).

## Appendix: OHOS vs Android/iOS platform differences

| Capability | Android / iOS | OHOS behavior |
| --- | --- | --- |
| `getSystemVolumeInDb` | Android needs stream/index/device | Dart OHOS API passes only `AudioVolumeType`; native fills current volume + `SPEAKER`, returns rounded `int` |
| `isVolumeUnadjustable` | Android `isVolumeFixed` | Maps to `VolumeGroupManager.isVolumeUnadjustable()` |
| Focus / interruption | AudioFocus / AVAudioSession | `AudioSessionManager.activateAudioSession` / `audioSessionDeactivated` |
| `channelIndexMasks` | Present on Android descriptors | Not on OHOS `AudioDeviceDescriptor`; encoded as empty array |
| `adjustStreamVolume` / `setStreamVolume` / `setRingerMode` | Implemented | Implemented via deprecated-but-callable `AudioManager.setVolume` / `setRingerMode` |
| Communication device APIs | Implemented | Approximated with public `CommunicationDeviceType.SPEAKER` only |
| `setAllowedCapturePolicy` / `setMode` / Bluetooth SCO helpers | Implemented | **No public OHOS API**; no-op + log / null |

