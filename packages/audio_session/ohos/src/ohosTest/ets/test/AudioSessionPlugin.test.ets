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

import { describe, beforeAll, afterEach, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { common } from '@kit.AbilityKit';
import {
  AbilityPluginBinding,
  FlutterPluginBinding,
  MethodCall,
} from '@ohos/flutter_ohos';
import AudioSessionPlugin from '../../../main/ets/components/plugin/AudioSessionPlugin';
import OhosAudioManager from '../../../main/ets/components/plugin/OhosAudioManager';
import { MockMethodResult } from './MockMethodResult';
import { FakeMessenger } from './FakeMessenger';

let appContext: common.Context | null = null;

class FakeEngineBinding {
  private messenger: FakeMessenger;
  private ctx: common.Context;

  constructor(messenger: FakeMessenger, ctx: common.Context) {
    this.messenger = messenger;
    this.ctx = ctx;
  }

  getBinaryMessenger() {
    return this.messenger.asMessenger();
  }

  getApplicationContext(): common.Context {
    return this.ctx;
  }

  asBinding(): FlutterPluginBinding {
    let self: FakeEngineBinding = this;
    return self as ESObject as FlutterPluginBinding;
  }
}

class FakeAbilityBinding {
  asBinding(): AbilityPluginBinding {
    let self: FakeAbilityBinding = this;
    return self as ESObject as AbilityPluginBinding;
  }
}

function callMethod(plugin: AudioSessionPlugin, method: string,
  args: ESObject = null): MockMethodResult {
  let result: MockMethodResult = new MockMethodResult();
  plugin.onMethodCall(new MethodCall(method, args), result);
  return result;
}

function attachEngine(plugin: AudioSessionPlugin): FakeEngineBinding {
  let engineBinding: FakeEngineBinding =
    new FakeEngineBinding(new FakeMessenger(), appContext as common.Context);
  plugin.onAttachedToEngine(engineBinding.asBinding());
  return engineBinding;
}

function makeFullConfigMap(): Map<ESObject, ESObject> {
  let androidAttrs: Map<ESObject, ESObject> = new Map();
  androidAttrs.set('contentType', 1.5);
  androidAttrs.set('flags', 2.0);
  androidAttrs.set('usage', 3.0);
  androidAttrs.set('streamUsage', 4.0);
  androidAttrs.set('samplingRate', 44100.0);
  androidAttrs.set('channels', 2.0);
  androidAttrs.set('sampleFormat', 1.0);
  androidAttrs.set('encodingType', 1.0);
  androidAttrs.set('keepString', 'ok');
  androidAttrs.set('skipNonNumber', 'x');

  let ohosAttrs: Map<ESObject, ESObject> = new Map();
  ohosAttrs.set('contentType', 9.0);
  ohosAttrs.set('usage', 8.0);

  let cfg: Map<ESObject, ESObject> = new Map();
  cfg.set('avAudioSessionCategoryOptions', 1.0);
  cfg.set('avAudioSessionMode', 2.0);
  cfg.set('avAudioSessionRouteSharingPolicy', 3.0);
  cfg.set('avAudioSessionSetActiveOptions', 4.0);
  cfg.set('androidAudioFocusGainType', 1.0);
  cfg.set('androidAudioAttributes', androidAttrs);
  cfg.set('ohosAudioAttributes', ohosAttrs);
  cfg.set('avAudioSessionCategory', 'playback');
  return cfg;
}

export default function AudioSessionPluginTest() {
  describe('AudioSessionPluginTest', () => {
    beforeAll(() => {
      appContext = abilityDelegatorRegistry.getAbilityDelegator()
        .getAppContext().getApplicationContext() as common.Context;
    })

    afterEach(() => {
      OhosAudioManager.resetGlobalState();
    })

    it('getUniqueClassName_returns_tag', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      expect(plugin.getUniqueClassName()).assertEqual('AudioSessionPlugin');
    })

    it('getConfiguration_initially_null', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let result: MockMethodResult = callMethod(plugin, 'getConfiguration');
      expect(result.successCount).assertEqual(1);
      expect(result.lastSuccess === null || result.lastSuccess === undefined).assertTrue();
    })

    it('unknown_method_notImplemented', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let result: MockMethodResult = callMethod(plugin, 'noSuchMethod');
      expect(result.notImplementedCount).assertEqual(1);
    })

    it('setConfiguration_null_args_InvalidArgs', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let result: MockMethodResult = callMethod(plugin, 'setConfiguration', null);
      expect(result.errorCount).assertEqual(1);
      expect(result.lastErrorCode).assertEqual('InvalidArgs');
    })

    it('setConfiguration_empty_array_InvalidArgs', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let empty: ESObject[] = [];
      let result: MockMethodResult = callMethod(plugin, 'setConfiguration', empty);
      expect(result.lastErrorCode).assertEqual('InvalidArgs');
    })

    it('setConfiguration_null_element_InvalidArgs', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let args: ESObject[] = [null];
      let result: MockMethodResult = callMethod(plugin, 'setConfiguration', args);
      expect(result.lastErrorCode).assertEqual('InvalidArgs');
    })

    it('setConfiguration_normalizes_ints_and_nested_attrs', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let engine: FakeEngineBinding = attachEngine(plugin);
      let setResult: MockMethodResult =
        callMethod(plugin, 'setConfiguration', [makeFullConfigMap()]);
      expect(setResult.successCount).assertEqual(1);
      expect(setResult.errorCount).assertEqual(0);

      let getResult: MockMethodResult = callMethod(plugin, 'getConfiguration');
      let cfg: Map<ESObject, ESObject> = getResult.lastSuccess as Map<ESObject, ESObject>;
      expect(cfg != null).assertTrue();
      expect(cfg.get('androidAudioFocusGainType')).assertEqual(1);
      expect(cfg.get('avAudioSessionCategoryOptions')).assertEqual(1);
      expect(cfg.get('avAudioSessionMode')).assertEqual(2);
      expect(cfg.get('avAudioSessionRouteSharingPolicy')).assertEqual(3);
      expect(cfg.get('avAudioSessionSetActiveOptions')).assertEqual(4);
      expect(cfg.get('avAudioSessionCategory')).assertEqual('playback');

      let androidAttrs: Map<ESObject, ESObject> =
        cfg.get('androidAudioAttributes') as Map<ESObject, ESObject>;
      expect(androidAttrs.get('contentType')).assertEqual(1);
      expect(androidAttrs.get('flags')).assertEqual(2);
      expect(androidAttrs.get('usage')).assertEqual(3);
      expect(androidAttrs.get('streamUsage')).assertEqual(4);
      expect(androidAttrs.get('samplingRate')).assertEqual(44100);
      expect(androidAttrs.get('channels')).assertEqual(2);
      expect(androidAttrs.get('sampleFormat')).assertEqual(1);
      expect(androidAttrs.get('encodingType')).assertEqual(1);
      expect(androidAttrs.get('keepString')).assertEqual('ok');
      expect(androidAttrs.get('skipNonNumber')).assertEqual('x');

      let ohosAttrs: Map<ESObject, ESObject> =
        cfg.get('ohosAudioAttributes') as Map<ESObject, ESObject>;
      expect(ohosAttrs.get('contentType')).assertEqual(9);
      expect(ohosAttrs.get('usage')).assertEqual(8);

      plugin.onDetachedFromEngine(engine.asBinding());
    })

    it('setConfiguration_without_nested_attrs', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let engine: FakeEngineBinding = attachEngine(plugin);
      let cfg: Map<ESObject, ESObject> = new Map();
      cfg.set('avAudioSessionCategory', 'record');
      let setResult: MockMethodResult = callMethod(plugin, 'setConfiguration', [cfg]);
      expect(setResult.successCount).assertEqual(1);
      let getResult: MockMethodResult = callMethod(plugin, 'getConfiguration');
      let out: Map<ESObject, ESObject> = getResult.lastSuccess as Map<ESObject, ESObject>;
      expect(out.get('avAudioSessionCategory')).assertEqual('record');
      expect(out.has('androidAudioAttributes')).assertFalse();
      plugin.onDetachedFromEngine(engine.asBinding());
    })

    it('ability_lifecycle_then_detach_clears_config', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let engine: FakeEngineBinding = attachEngine(plugin);
      plugin.onAttachedToAbility(new FakeAbilityBinding().asBinding());
      plugin.onDetachedFromAbility();
      callMethod(plugin, 'setConfiguration', [makeFullConfigMap()]);
      expect(callMethod(plugin, 'getConfiguration').lastSuccess != null).assertTrue();
      plugin.onDetachedFromEngine(engine.asBinding());
      let after: MockMethodResult = callMethod(plugin, 'getConfiguration');
      expect(after.lastSuccess === null || after.lastSuccess === undefined).assertTrue();
    })

    it('detach_without_attach_is_safe', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      plugin.onDetachedFromAbility();
      let engine: FakeEngineBinding =
        new FakeEngineBinding(new FakeMessenger(), appContext as common.Context);
      plugin.onDetachedFromEngine(engine.asBinding());
      expect(plugin.getUniqueClassName()).assertEqual('AudioSessionPlugin');
    })

    it('setConfiguration_without_engine_skips_invoke', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let cfg: Map<ESObject, ESObject> = new Map();
      cfg.set('avAudioSessionCategory', 'soloAmbient');
      // Non-number numeric fields exercise toIntOrNull non-number arm.
      cfg.set('androidAudioFocusGainType', 'not-a-number');
      let attrs: Map<ESObject, ESObject> = new Map();
      attrs.set('contentType', 'bad');
      attrs.set('usage', 1.0);
      cfg.set('androidAudioAttributes', attrs);
      let setResult: MockMethodResult = callMethod(plugin, 'setConfiguration', [cfg]);
      expect(setResult.successCount).assertEqual(1);
      let getResult: MockMethodResult = callMethod(plugin, 'getConfiguration');
      let out: Map<ESObject, ESObject> = getResult.lastSuccess as Map<ESObject, ESObject>;
      expect(out.get('avAudioSessionCategory')).assertEqual('soloAmbient');
      // Non-number values are copied but not coerced to int.
      expect(out.get('androidAudioFocusGainType')).assertEqual('not-a-number');
      let outAttrs: Map<ESObject, ESObject> =
        out.get('androidAudioAttributes') as Map<ESObject, ESObject>;
      expect(outAttrs.get('contentType')).assertEqual('bad');
      expect(outAttrs.get('usage')).assertEqual(1);
    })

    it('double_detach_from_engine', 0, () => {
      let plugin: AudioSessionPlugin = new AudioSessionPlugin();
      let engine: FakeEngineBinding = attachEngine(plugin);
      callMethod(plugin, 'setConfiguration', [makeFullConfigMap()]);
      plugin.onDetachedFromEngine(engine.asBinding());
      plugin.onDetachedFromEngine(engine.asBinding());
      expect(callMethod(plugin, 'getConfiguration').lastSuccess === null ||
        callMethod(plugin, 'getConfiguration').lastSuccess === undefined).assertTrue();
    })
  })
}
