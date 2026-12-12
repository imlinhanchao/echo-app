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

import { describe, it, expect } from '@ohos/hypium';
import { Any } from '@ohos/flutter_ohos';
import AudioServicePlugin from '../../../../src/main/ets/AudioServicePlugin';
import {
  CHANNEL_CLIENT_TEST,
  CHANNEL_HANDLER_TEST,
  MockAbilityPluginBinding,
  MockBinaryMessenger,
  MockFlutterPluginBinding,
  StubAbility,
  callPluginMethod,
  getTestAppContext,
} from './MockFlutter';

/**
 * Drives the real plugin lifecycle against mock engine/ability bindings and
 * sends method calls through the registered binary handler, i.e. exactly the
 * path a real Flutter invocation takes.
 */
class PluginHarness {
  plugin: AudioServicePlugin = new AudioServicePlugin();
  messenger: MockBinaryMessenger = new MockBinaryMessenger();
  engineBinding: MockFlutterPluginBinding = new MockFlutterPluginBinding(this.messenger, getTestAppContext());

  attachEngineOnly(): void {
    this.plugin.onAttachedToEngine(this.engineBinding.asBinding());
  }

  attachAbility(): void {
    let abilityBinding = new MockAbilityPluginBinding(new StubAbility(null).asUIAbility());
    this.plugin.onAttachedToAbility(abilityBinding);
  }

  attachAll(): void {
    this.attachEngineOnly();
    this.attachAbility();
  }

  detachEngine(): void {
    this.plugin.onDetachedFromEngine(this.engineBinding.asBinding());
  }

  detachAbility(): void {
    this.plugin.onDetachedFromAbility();
  }

  async call(method: string, args: Any): Promise<string> {
    return await callPluginMethod(this.messenger, CHANNEL_CLIENT_TEST, method, args);
  }
}

async function configuredHarness(): Promise<PluginHarness> {
  let harness = new PluginHarness();
  harness.attachAll();
  let args: Map<string, Any> = new Map<string, Any>();
  args.set('config', new Map<string, Any>());
  let reply = await harness.call('configure', args);
  expect(reply).assertEqual('ok:map(0)');
  return harness;
}

function queueArg(): Map<string, Any> {
  let args: Map<string, Any> = new Map<string, Any>();
  let queue: Map<number, Map<string, Any>> = new Map<number, Map<string, Any>>();
  let first: Map<string, Any> = new Map<string, Any>();
  first.set('id', 'p1');
  first.set('title', 'P1');
  let second: Map<string, Any> = new Map<string, Any>();
  second.set('id', 'p2');
  second.set('title', 'P2');
  queue.set(1, first);
  queue.set(2, second);
  args.set('queue', queue);
  return args;
}

export default function audioServicePluginTest() {
  describe('AudioServicePluginTest', () => {
    it('getUniqueClassNameIsStable', 0, () => {
      let harness = new PluginHarness();
      expect(harness.plugin.getUniqueClassName()).assertEqual('AudioServicePlugin');
    })

    it('engineOnlyDoesNotRegisterHandlers', 0, () => {
      let harness = new PluginHarness();
      harness.attachEngineOnly();
      expect(harness.messenger.getHandler(CHANNEL_CLIENT_TEST) == null).assertTrue();
      expect(harness.messenger.getHandler(CHANNEL_HANDLER_TEST) == null).assertTrue();
      harness.attachAbility();
      expect(harness.messenger.getHandler(CHANNEL_CLIENT_TEST) != null).assertTrue();
      expect(harness.messenger.getHandler(CHANNEL_HANDLER_TEST) != null).assertTrue();
    })

    it('abilityFirstThenEngineAlsoRegisters', 0, () => {
      let harness = new PluginHarness();
      let abilityBinding = new MockAbilityPluginBinding(new StubAbility(null).asUIAbility());
      harness.plugin.onAttachedToAbility(abilityBinding);
      expect(harness.messenger.getHandler(CHANNEL_CLIENT_TEST) == null).assertTrue();
      harness.attachEngineOnly();
      expect(harness.messenger.getHandler(CHANNEL_CLIENT_TEST) != null).assertTrue();
      expect(harness.messenger.getHandler(CHANNEL_HANDLER_TEST) != null).assertTrue();
    })

    it('detachEngineAndAbilityClearHandlers', 0, async () => {
      let harness = await configuredHarness();
      harness.detachEngine();
      expect(harness.messenger.getHandler(CHANNEL_CLIENT_TEST) == null).assertTrue();
      expect(harness.messenger.getHandler(CHANNEL_HANDLER_TEST) == null).assertTrue();

      harness.attachAll();
      let reply = await harness.call('setPlaybackInfo', new Map<string, Any>());
      expect(reply).assertEqual('ok:null');
      harness.detachAbility();
      expect(harness.messenger.getHandler(CHANNEL_CLIENT_TEST) == null).assertTrue();
    })

    it('configureFullConfigSucceeds', 0, async () => {
      let harness = new PluginHarness();
      harness.attachAll();
      let args: Map<string, Any> = new Map<string, Any>();
      let config: Map<string, Any> = new Map<string, Any>();
      config.set('fastForwardInterval', 15000);
      config.set('rewindInterval', 30000);
      config.set('artDownscaleWidth', 100);
      config.set('artDownscaleHeight', 80);
      args.set('config', config);
      let reply = await harness.call('configure', args);
      expect(reply).assertEqual('ok:map(0)');
      let again = await harness.call('configure', args);
      expect(again).assertEqual('ok:map(0)');
    })

    it('configureMissingConfigIsInvalidArgument', 0, async () => {
      let harness = new PluginHarness();
      harness.attachAll();
      let reply = await harness.call('configure', new Map<string, Any>());
      expect(reply).assertEqual('err:INVALID_ARG|config is null');
    })

    it('configurePartialConfigUsesDefaults', 0, async () => {
      let harness = new PluginHarness();
      harness.attachAll();
      let args: Map<string, Any> = new Map<string, Any>();
      let config: Map<string, Any> = new Map<string, Any>();
      config.set('fastForwardInterval', 10000);
      args.set('config', config);
      let reply = await harness.call('configure', args);
      expect(reply).assertEqual('ok:map(0)');
    })

    it('setStateBeforeConfigureIsNotInitialized', 0, async () => {
      let harness = new PluginHarness();
      harness.attachAll();
      let reply = await harness.call('setState', new Map<string, Any>());
      expect(reply).assertEqual('err:NOT_INITIALIZED|AudioService not configured');
    })

    it('setStateNullStateIsInvalidArgument', 0, async () => {
      let harness = await configuredHarness();
      let reply = await harness.call('setState', new Map<string, Any>());
      expect(reply).assertEqual('err:INVALID_ARG|state is null');
    })

    it('setStatePausedSucceeds', 0, async () => {
      let harness = await configuredHarness();
      let args: Map<string, Any> = new Map<string, Any>();
      let state: Map<string, Any> = new Map<string, Any>();
      state.set('playing', false);
      state.set('updatePosition', 1500);
      args.set('state', state);
      let reply = await harness.call('setState', args);
      expect(reply).assertEqual('ok:null');
    })

    it('setStatePlayingPropagatesBackgroundTaskFailure', 0, async () => {
      let harness = await configuredHarness();
      let args: Map<string, Any> = new Map<string, Any>();
      let state: Map<string, Any> = new Map<string, Any>();
      state.set('playing', true);
      args.set('state', state);
      let reply = await harness.call('setState', args);
      expect(reply.indexOf('err:setAVPlaybackState failed') === 0).assertTrue();
    })

    it('setQueueValidatesArguments', 0, async () => {
      let fresh = new PluginHarness();
      fresh.attachAll();
      let notInitialized = await fresh.call('setQueue', new Map<string, Any>());
      expect(notInitialized).assertEqual('err:NOT_INITIALIZED|AudioService not configured');

      let harness = await configuredHarness();
      let nullQueue = await harness.call('setQueue', new Map<string, Any>());
      expect(nullQueue).assertEqual('err:INVALID_ARG|queue is null');
      let valid = await harness.call('setQueue', queueArg());
      expect(valid).assertEqual('ok:null');
    })

    it('setMediaItemValidatesArguments', 0, async () => {
      let fresh = new PluginHarness();
      fresh.attachAll();
      let notInitialized = await fresh.call('setMediaItem', new Map<string, Any>());
      expect(notInitialized).assertEqual('err:NOT_INITIALIZED|AudioService not configured');

      let harness = await configuredHarness();
      let nullItem = await harness.call('setMediaItem', new Map<string, Any>());
      expect(nullItem).assertEqual('err:INVALID_ARG|mediaItem is null');

      let args: Map<string, Any> = new Map<string, Any>();
      let mediaItem: Map<string, Any> = new Map<string, Any>();
      mediaItem.set('id', 'p1');
      mediaItem.set('title', 'P1');
      args.set('mediaItem', mediaItem);
      let valid = await harness.call('setMediaItem', args);
      expect(valid).assertEqual('ok:null');

      let invalidArgs: Map<string, Any> = new Map<string, Any>();
      let noIdItem: Map<string, Any> = new Map<string, Any>();
      noIdItem.set('title', 'no id');
      invalidArgs.set('mediaItem', noIdItem);
      let noId = await harness.call('setMediaItem', invalidArgs);
      expect(noId.indexOf('err:setMediaItem failed') === 0).assertTrue();
    })

    it('setShuffleModeValidatesValues', 0, async () => {
      let fresh = new PluginHarness();
      fresh.attachAll();
      let notInitialized = await fresh.call('setShuffleMode', new Map<string, Any>());
      expect(notInitialized).assertEqual('err:NOT_INITIALIZED|AudioService not configured');

      let harness = await configuredHarness();
      let nullArg = await harness.call('setShuffleMode', new Map<string, Any>());
      expect(nullArg).assertEqual('err:INVALID_ARG|shuffleMode is null');

      let invalidArgs: Map<string, Any> = new Map<string, Any>();
      invalidArgs.set('shuffleMode', 5);
      let invalid = await harness.call('setShuffleMode', invalidArgs);
      expect(invalid).assertEqual('err:INVALID_ARG|unsupported shuffleMode: 5');

      let onArgs: Map<string, Any> = new Map<string, Any>();
      onArgs.set('shuffleMode', 1);
      let enabled = await harness.call('setShuffleMode', onArgs);
      expect(enabled).assertEqual('ok:null');

      let offArgs: Map<string, Any> = new Map<string, Any>();
      offArgs.set('shuffleMode', 0);
      let disabled = await harness.call('setShuffleMode', offArgs);
      expect(disabled).assertEqual('ok:null');
    })

    it('platformLimitationMethodsReplySuccess', 0, async () => {
      let harness = await configuredHarness();
      let completed: number = 0;
      expect(await harness.call('setPlaybackInfo', new Map<string, Any>())).assertEqual('ok:null');
      completed++;
      expect(await harness.call('notifyChildrenChanged', new Map<string, Any>())).assertEqual('ok:null');
      completed++;
      expect(await harness.call('setAndroidPlaybackInfo', new Map<string, Any>())).assertEqual('ok:null');
      completed++;
      expect(await harness.call('androidForceEnableMediaButtons', new Map<string, Any>())).assertEqual('ok:null');
      completed++;
      expect(completed).assertEqual(4);
    })

    it('stopServiceKeepsServiceConfigured', 0, async () => {
      let harness = await configuredHarness();
      let stopped = await harness.call('stopService', new Map<string, Any>());
      expect(stopped).assertEqual('ok:null');
      // stopService intentionally keeps the AudioService instance (Dart sends
      // configure only at init; nulling it would make the notification center
      // unrecoverable), so setState falls through to argument validation.
      let reply = await harness.call('setState', new Map<string, Any>());
      expect(reply).assertEqual('err:INVALID_ARG|state is null');
      let again = await harness.call('stopService', new Map<string, Any>());
      expect(again).assertEqual('ok:null');
    })

    it('unknownMethodRepliesNotImplemented', 0, async () => {
      let harness = await configuredHarness();
      let reply = await harness.call('frobnicate', new Map<string, Any>());
      expect(reply).assertEqual('not-implemented');
    })

    it('reattachAfterDetachCreatesFreshHandle', 0, async () => {
      let harness = new PluginHarness();
      harness.attachAll();
      let args: Map<string, Any> = new Map<string, Any>();
      args.set('config', new Map<string, Any>());
      expect(await harness.call('configure', args)).assertEqual('ok:map(0)');
      harness.detachEngine();
      harness.attachAll();
      expect(await harness.call('configure', args)).assertEqual('ok:map(0)');
      expect(await harness.call('stopService', new Map<string, Any>())).assertEqual('ok:null');
    })
  })
}
