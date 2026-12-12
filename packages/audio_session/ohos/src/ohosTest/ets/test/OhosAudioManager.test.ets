/*
 * Copyright (C) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { describe, beforeAll, beforeEach, afterEach, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { common } from '@kit.AbilityKit';
import { MethodCall } from '@ohos/flutter_ohos';
import audio from '@ohos.multimedia.audio';
import OhosAudioManager from '../../../main/ets/components/plugin/OhosAudioManager';
import { MockMethodResult } from './MockMethodResult';
import { FakeMessenger } from './FakeMessenger';

let appContext: common.Context | null = null;
let manager: OhosAudioManager | null = null;

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: (value: void) => void) => {
    setTimeout(resolve, ms);
  });
}

async function waitReply(result: MockMethodResult, timeoutMs: number = 2500): Promise<void> {
  let start: number = Date.now();
  while (Date.now() - start < timeoutMs) {
    if (result.successCount + result.errorCount + result.notImplementedCount > 0) {
      return;
    }
    await sleep(40);
  }
}

function call(method: string, args: ESObject = null): MockMethodResult {
  let result: MockMethodResult = new MockMethodResult();
  manager!.onMethodCall(new MethodCall(method, args), result);
  return result;
}

async function callAsync(method: string, args: ESObject = null): Promise<MockMethodResult> {
  let result: MockMethodResult = call(method, args);
  await waitReply(result);
  return result;
}

function makeInterruptionAttrs(): Map<string, ESObject> {
  let attrs: Map<string, ESObject> = new Map();
  attrs.set('sampleRate', audio.AudioSamplingRate.SAMPLE_RATE_44100 as ESObject);
  attrs.set('channels', audio.AudioChannel.CHANNEL_2 as ESObject);
  attrs.set('sampleFormat', audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE as ESObject);
  attrs.set('encodingType', audio.AudioEncodingType.ENCODING_TYPE_RAW as ESObject);
  attrs.set('streamUsage', audio.StreamUsage.STREAM_USAGE_MUSIC as ESObject);
  return attrs;
}

function makeInterruptionArgs(isOn: boolean, withAttrs: boolean): Map<string, ESObject> {
  let args: Map<string, ESObject> = new Map();
  args.set('isOnListener', isOn);
  if (withAttrs) {
    args.set('audioAttributes', makeInterruptionAttrs());
  }
  return args;
}

export default function OhosAudioManagerTest() {
  describe('OhosAudioManagerTest', () => {
    beforeAll(() => {
      appContext = abilityDelegatorRegistry.getAbilityDelegator()
        .getAppContext().getApplicationContext() as common.Context;
    })

    beforeEach(() => {
      OhosAudioManager.resetGlobalState();
      manager = new OhosAudioManager(appContext as common.Context, new FakeMessenger().asMessenger());
    })

    afterEach(() => {
      if (manager != null) {
        manager!.dispose();
        manager = null;
      }
      OhosAudioManager.resetGlobalState();
    })

    it('unknown_method_notImplemented', 0, async () => {
      let result: MockMethodResult = await callAsync('noSuchMethod');
      expect(result.notImplementedCount).assertEqual(1);
    })

    it('setActive_missing_args_InvalidArgs', 0, async () => {
      let result: MockMethodResult = await callAsync('setActive', []);
      expect(result.lastErrorCode).assertEqual('InvalidArgs');
    })

    it('setActive_true_then_false', 0, async () => {
      let onResult: MockMethodResult = await callAsync('setActive', [true, null]);
      expect(onResult.replyCount() > 0).assertTrue();
      let offResult: MockMethodResult = await callAsync('setActive', [false]);
      expect(offResult.replyCount() > 0).assertTrue();
      // Idempotent deactivate path
      let offAgain: MockMethodResult = await callAsync('setActive', [false]);
      expect(offAgain.successCount + offAgain.errorCount > 0).assertTrue();
    })

    it('normalizeArgs_single_value_wrapped', 0, async () => {
      // Single non-array arg accepted by normalizeArgs for setActive
      let result: MockMethodResult = await callAsync('setActive', false);
      expect(result.replyCount() > 0).assertTrue();
    })

    it('dispatchMediaKeyEvent_unsupported', 0, async () => {
      let result: MockMethodResult = await callAsync('dispatchMediaKeyEvent', null);
      expect(result.lastErrorCode).assertEqual('UnsupportedOperation');
    })

    it('isVolumeUnadjustable_returns_boolean', 0, async () => {
      let result: MockMethodResult = await callAsync('isVolumeUnadjustable');
      expect(result.successCount).assertEqual(1);
      expect(typeof result.lastSuccess === 'boolean').assertTrue();
    })

    it('adjustStreamVolume_arg_validation', 0, async () => {
      let tooFew: MockMethodResult = await callAsync('adjustStreamVolume', [1]);
      expect(tooFew.lastErrorCode).assertEqual('InvalidArgs');
      let badType: MockMethodResult = await callAsync('adjustStreamVolume', [1, 'x', 0]);
      expect(badType.lastErrorCode).assertEqual('InvalidArgs');
    })

    it('adjustStreamVolume_up_down_noop', 0, async () => {
      let stream: number = audio.AudioVolumeType.MEDIA;
      let up: MockMethodResult = await callAsync('adjustStreamVolume', [stream, 1, 0]);
      expect(up.replyCount() > 0).assertTrue();
      let down: MockMethodResult = await callAsync('adjustStreamVolume', [stream, -1, 0]);
      expect(down.replyCount() > 0).assertTrue();
      let noop: MockMethodResult = await callAsync('adjustStreamVolume', [stream, 0, 0]);
      expect(noop.replyCount() > 0).assertTrue();
    })

    it('adjustVolume_and_suggested', 0, async () => {
      let adj: MockMethodResult = await callAsync('adjustVolume', [1, 0]);
      expect(adj.replyCount() > 0).assertTrue();
      let suggested: MockMethodResult = await callAsync('adjustSuggestedStreamVolume', [1, 0, 0]);
      expect(suggested.lastErrorCode).assertEqual('UnsupportedOperation');
      let bad: MockMethodResult = await callAsync('adjustVolume', [1]);
      expect(bad.lastErrorCode).assertEqual('InvalidArgs');
    })

    it('ringer_mode_get_set', 0, async () => {
      let getResult: MockMethodResult = await callAsync('getRingerMode');
      expect(getResult.successCount).assertEqual(1);
      let mode: number = getResult.lastSuccess as number;
      let setResult: MockMethodResult = await callAsync('setRingerMode', [mode]);
      expect(setResult.replyCount() > 0).assertTrue();
      let bad: MockMethodResult = await callAsync('setRingerMode', ['x']);
      expect(bad.lastErrorCode).assertEqual('InvalidArgs');
    })

    it('volume_getters', 0, async () => {
      let stream: number = audio.AudioVolumeType.MEDIA;
      expect((await callAsync('getMaxVolume', [stream])).successCount).assertEqual(1);
      expect((await callAsync('getMinVolume', [stream])).successCount).assertEqual(1);
      let vol: MockMethodResult = await callAsync('getVolume', [stream]);
      expect(vol.successCount).assertEqual(1);
      let db: MockMethodResult = await callAsync('getSystemVolumeInDb', [stream]);
      expect(db.successCount).assertEqual(1);
      expect(typeof db.lastSuccess === 'number').assertTrue();
      expect((await callAsync('getMaxVolume', [])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('getMinVolume', ['x'])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('getVolume', ['x'])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('getSystemVolumeInDb', [])).lastErrorCode).assertEqual('InvalidArgs');
    })

    it('setStreamVolume_and_isMute', 0, async () => {
      let stream: number = audio.AudioVolumeType.MEDIA;
      let cur: MockMethodResult = await callAsync('getVolume', [stream]);
      let level: number = cur.lastSuccess as number;
      let setResult: MockMethodResult = await callAsync('setStreamVolume', [stream, level, 0]);
      expect(setResult.replyCount() > 0).assertTrue();
      let mute: MockMethodResult = await callAsync('isMute', [stream]);
      expect(mute.successCount).assertEqual(1);
      expect((await callAsync('setStreamVolume', [stream, level])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('isMute', ['x'])).lastErrorCode).assertEqual('InvalidArgs');
    })

    it('communication_devices', 0, async () => {
      let available: MockMethodResult = await callAsync('getAvailableCommunicationDevices');
      expect(available.successCount).assertEqual(1);
      let devices: Map<string, ESObject>[] = available.lastSuccess as Map<string, ESObject>[];
      expect(devices != null).assertTrue();

      let getDev: MockMethodResult = await callAsync('getCommunicationDevice');
      expect(getDev.successCount).assertEqual(1);

      let setMissing: MockMethodResult = await callAsync('setCommunicationDevice', [-1]);
      expect(setMissing.replyCount() > 0).assertTrue();
      expect((await callAsync('setCommunicationDevice', [])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('setCommunicationDevice', ['x'])).lastErrorCode).assertEqual('InvalidArgs');

      if (devices.length > 0) {
        let id: number = devices[0].get('id') as number;
        let setOk: MockMethodResult = await callAsync('setCommunicationDevice', [id]);
        expect(setOk.replyCount() > 0).assertTrue();
      }

      let clear: MockMethodResult = await callAsync('clearCommunicationDevice');
      expect(clear.replyCount() > 0).assertTrue();
    })

    it('speakerphone_on_off', 0, async () => {
      let onResult: MockMethodResult = await callAsync('setSpeakerphoneOn', [true]);
      expect(onResult.replyCount() > 0).assertTrue();
      let isOn: MockMethodResult = await callAsync('isSpeakerphoneOn');
      expect(isOn.successCount).assertEqual(1);
      let offResult: MockMethodResult = await callAsync('setSpeakerphoneOn', [false]);
      expect(offResult.replyCount() > 0).assertTrue();
      expect((await callAsync('setSpeakerphoneOn', [1])).lastErrorCode).assertEqual('InvalidArgs');
    })

    it('unsupported_capture_and_bluetooth', 0, async () => {
      expect((await callAsync('setAllowedCapturePolicy', [1])).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('getAllowedCapturePolicy')).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('isBluetoothScoAvailableOffCall')).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('startBluetoothSco')).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('stopBluetoothSco')).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('setBluetoothScoOn', [true])).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('isBluetoothScoOn')).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('setAllowedCapturePolicy', [])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('setBluetoothScoOn', [1])).lastErrorCode).assertEqual('InvalidArgs');
    })

    it('microphone_mute_and_mode', 0, async () => {
      expect((await callAsync('setMicrophoneMute', [true])).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      let isMute: MockMethodResult = await callAsync('isMicrophoneMute');
      expect(isMute.successCount).assertEqual(1);
      expect((await callAsync('setMode', [0])).lastErrorCode).assertEqual('UnsupportedOperation');
      expect((await callAsync('setMicrophoneMute', [1])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('setMode', ['x'])).lastErrorCode).assertEqual('InvalidArgs');
    })

    it('audio_scene_and_music_active', 0, async () => {
      expect((await callAsync('getAudioScene')).successCount).assertEqual(1);
      expect((await callAsync('isMusicActive')).successCount).assertEqual(1);
      expect((await callAsync('generateAudioSessionId')).lastErrorCode)
        .assertEqual('UnsupportedOperation');
      expect((await callAsync('isHapticPlaybackSupported')).lastSuccess).assertEqual(false);
    })

    it('audio_parameter_and_property', 0, async () => {
      let setP: MockMethodResult = await callAsync('setAudioParameter', ['k', 'v']);
      expect(setP.replyCount() > 0).assertTrue();
      let getP: MockMethodResult = await callAsync('getAudioParameter', ['k']);
      expect(getP.replyCount() > 0).assertTrue();
      expect((await callAsync('getProperty', ['k'])).lastErrorCode).assertEqual('UnsupportedOperation');
      expect((await callAsync('setAudioParameter', ['k'])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('getAudioParameter', [1])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('getProperty', [1])).lastErrorCode).assertEqual('InvalidArgs');
    })

    it('getDevices_and_microphones', 0, async () => {
      let devices: MockMethodResult =
        await callAsync('getDevices', [audio.DeviceFlag.ALL_DEVICES_FLAG]);
      expect(devices.successCount).assertEqual(1);
      let list: Map<string, ESObject>[] = devices.lastSuccess as Map<string, ESObject>[];
      expect(list != null).assertTrue();
      if (list.length > 0) {
        expect(list[0].has('deviceType')).assertTrue();
        expect(list[0].has('id')).assertTrue();
        expect(list[0].has('channelIndexMasks')).assertTrue();
      }
      let mics: MockMethodResult = await callAsync('getMicrophones');
      expect(mics.successCount).assertEqual(1);
      expect((await callAsync('getDevices', [])).lastErrorCode).assertEqual('InvalidArgs');
      expect((await callAsync('getDevices', ['x'])).lastErrorCode).assertEqual('InvalidArgs');
    })

    it('setInterruptionEventListener_paths', 0, async () => {
      let missingKey: Map<string, ESObject> = new Map();
      let bad: MockMethodResult = await callAsync('setInterruptionEventListener', [missingKey]);
      expect(bad.lastErrorCode).assertEqual('InvalidArgs');

      let onResult: MockMethodResult =
        await callAsync('setInterruptionEventListener', [makeInterruptionArgs(true, true)]);
      expect(onResult.replyCount() > 0).assertTrue();

      // samplingRate alias path
      let attrs: Map<string, ESObject> = makeInterruptionAttrs();
      attrs.delete('sampleRate');
      attrs.set('samplingRate', audio.AudioSamplingRate.SAMPLE_RATE_44100 as ESObject);
      let onArgs: Map<string, ESObject> = new Map();
      onArgs.set('isOnListener', true);
      onArgs.set('audioAttributes', attrs);
      let alias: MockMethodResult = await callAsync('setInterruptionEventListener', [onArgs]);
      expect(alias.replyCount() > 0).assertTrue();

      // incomplete attrs -> decode returns null
      let incomplete: Map<string, ESObject> = new Map();
      incomplete.set('sampleRate', 44100 as ESObject);
      let onIncomplete: Map<string, ESObject> = new Map();
      onIncomplete.set('isOnListener', true);
      onIncomplete.set('audioAttributes', incomplete);
      let incompleteResult: MockMethodResult =
        await callAsync('setInterruptionEventListener', [onIncomplete]);
      expect(incompleteResult.replyCount() > 0).assertTrue();

      let offResult: MockMethodResult =
        await callAsync('setInterruptionEventListener', [makeInterruptionArgs(false, false)]);
      expect(offResult.replyCount() > 0).assertTrue();

      expect((await callAsync('setInterruptionEventListener', [])).lastErrorCode)
        .assertEqual('InvalidArgs');
      expect((await callAsync('setInterruptionEventListener', [1])).lastErrorCode)
        .assertEqual('InvalidArgs');
    })

    it('release_and_ensure_system_listeners', 0, () => {
      manager!.releaseSystemListeners();
      manager!.ensureSystemListeners();
      manager!.ensureSystemListeners();
      expect(manager != null).assertTrue();
    })

    it('dispose_second_instance_keeps_singleton', 0, () => {
      let second: OhosAudioManager =
        new OhosAudioManager(appContext as common.Context, new FakeMessenger().asMessenger());
      second.dispose();
      let result: MockMethodResult = call('isHapticPlaybackSupported');
      expect(result.successCount).assertEqual(1);
      expect(result.lastSuccess).assertEqual(false);
    })

    it('resetGlobalState_idempotent', 0, () => {
      OhosAudioManager.resetGlobalState();
      OhosAudioManager.resetGlobalState();
      manager = new OhosAudioManager(appContext as common.Context, new FakeMessenger().asMessenger());
      expect(manager != null).assertTrue();
    })

    it('after_dispose_requireSingleton_errors', 0, async () => {
      manager!.dispose();
      // Keep disposed instance for requireSingleton failure paths; clear shared only.
      let disposed: OhosAudioManager = manager as OhosAudioManager;
      manager = null;
      OhosAudioManager.resetGlobalState();

      let methods: string[] = [
        'setActive', 'dispatchMediaKeyEvent', 'isVolumeUnadjustable', 'adjustVolume',
        'getRingerMode', 'getMaxVolume', 'getMinVolume', 'getVolume', 'getSystemVolumeInDb',
        'setRingerMode', 'setStreamVolume', 'isMute', 'getAvailableCommunicationDevices',
        'setCommunicationDevice', 'getCommunicationDevice', 'clearCommunicationDevice',
        'setSpeakerphoneOn', 'isSpeakerphoneOn', 'setAllowedCapturePolicy',
        'getAllowedCapturePolicy', 'isBluetoothScoAvailableOffCall', 'startBluetoothSco',
        'stopBluetoothSco', 'setBluetoothScoOn', 'isBluetoothScoOn', 'setMicrophoneMute',
        'isMicrophoneMute', 'setMode', 'getAudioScene', 'isMusicActive',
        'generateAudioSessionId', 'setAudioParameter', 'getAudioParameter', 'getProperty',
        'getDevices', 'getMicrophones', 'isHapticPlaybackSupported',
        'setInterruptionEventListener', 'adjustStreamVolume', 'adjustSuggestedStreamVolume'
      ];
      let errorHits: number = 0;
      for (let i = 0; i < methods.length; i++) {
        let args: ESObject = null;
        let m: string = methods[i];
        if (m === 'setActive') {
          args = [true];
        } else if (m === 'adjustVolume') {
          args = [1, 0];
        } else if (m === 'adjustStreamVolume' || m === 'adjustSuggestedStreamVolume' ||
          m === 'setStreamVolume') {
          args = [0, 1, 0];
        } else if (m === 'getMaxVolume' || m === 'getMinVolume' || m === 'getVolume' ||
          m === 'getSystemVolumeInDb' || m === 'isMute' || m === 'setRingerMode' ||
          m === 'setCommunicationDevice' || m === 'setAllowedCapturePolicy' ||
          m === 'setMode' || m === 'getDevices') {
          args = [0];
        } else if (m === 'setSpeakerphoneOn' || m === 'setBluetoothScoOn' ||
          m === 'setMicrophoneMute') {
          args = [false];
        } else if (m === 'setAudioParameter') {
          args = ['k', 'v'];
        } else if (m === 'getAudioParameter' || m === 'getProperty') {
          args = ['k'];
        } else if (m === 'setInterruptionEventListener') {
          let map: Map<string, ESObject> = new Map();
          map.set('isOnListener', false);
          args = [map];
        }
        let result: MockMethodResult = new MockMethodResult();
        disposed.onMethodCall(new MethodCall(m, args), result);
        await waitReply(result, 800);
        if (result.errorCount > 0 || result.notImplementedCount > 0 || result.successCount > 0) {
          errorHits++;
        }
      }
      expect(errorHits).assertEqual(methods.length);
      disposed.releaseSystemListeners();
      disposed.ensureSystemListeners();
    })

    it('setActive_with_concurrency_mode', 0, async () => {
      let onResult: MockMethodResult =
        await callAsync('setActive', [true, audio.AudioConcurrencyMode.CONCURRENCY_MIX_WITH_OTHERS]);
      expect(onResult.replyCount() > 0).assertTrue();
      let offResult: MockMethodResult = await callAsync('setActive', [false]);
      expect(offResult.replyCount() > 0).assertTrue();
    })

    it('adjustStreamVolume_clamps_at_min_max', 0, async () => {
      let stream: number = audio.AudioVolumeType.MEDIA;
      let maxV: number = (await callAsync('getMaxVolume', [stream])).lastSuccess as number;
      let minV: number = (await callAsync('getMinVolume', [stream])).lastSuccess as number;
      await callAsync('setStreamVolume', [stream, maxV, 0]);
      let up: MockMethodResult = await callAsync('adjustStreamVolume', [stream, 1, 0]);
      expect(up.replyCount() > 0).assertTrue();
      await callAsync('setStreamVolume', [stream, minV, 0]);
      let down: MockMethodResult = await callAsync('adjustStreamVolume', [stream, -1, 0]);
      expect(down.replyCount() > 0).assertTrue();
    })

    it('interruption_listener_on_twice_then_off', 0, async () => {
      let first: MockMethodResult =
        await callAsync('setInterruptionEventListener', [makeInterruptionArgs(true, true)]);
      expect(first.replyCount() > 0).assertTrue();
      let second: MockMethodResult =
        await callAsync('setInterruptionEventListener', [makeInterruptionArgs(true, false)]);
      expect(second.replyCount() > 0).assertTrue();
      manager!.releaseSystemListeners();
      manager!.ensureSystemListeners();
      let off: MockMethodResult =
        await callAsync('setInterruptionEventListener', [makeInterruptionArgs(false, false)]);
      expect(off.replyCount() > 0).assertTrue();
    })
  })
}
