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

import {
  AbilityPluginBinding,
  Any,
  BinaryMessageHandler,
  BinaryMessenger,
  BinaryReply,
  FlutterException,
  FlutterPluginBinding,
  MethodCall,
  NewWantListener,
  OnSaveStateListener,
  StandardMethodCodec,
  WindowFocusChangedListener,
} from '@ohos/flutter_ohos';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { common, UIAbility } from '@kit.AbilityKit';
import { avSession } from '@kit.AVSessionKit';
import { SessionParameter } from '../../../../src/main/ets/AudioProcessingState';

export const CHANNEL_CLIENT_TEST: string = 'com.ryanheise.audio_service.client.methods';
export const CHANNEL_HANDLER_TEST: string = 'com.ryanheise.audio_service.handler.methods';

export function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: (value: void) => void) => {
    setTimeout(resolve, ms);
  });
}

export async function waitFor(cond: () => boolean, timeoutMs: number): Promise<boolean> {
  let start: number = Date.now();
  while (!cond()) {
    if (Date.now() - start > timeoutMs) {
      return false;
    }
    await sleep(50);
  }
  return true;
}

export function getTestAppContext(): common.Context {
  let context: common.Context = abilityDelegatorRegistry.getAbilityDelegator()
    .getAppContext().getApplicationContext() as common.Context;
  return context;
}

/**
 * Stub UIAbility: only the `context` member is consumed by AudioService,
 * so a plain object with a nullable context is enough. Passing null keeps
 * AVSession creation failing fast (pure-logic tests).
 */
export class StubAbility {
  context: common.Context | null = null;

  constructor(context: common.Context | null) {
    this.context = context;
  }

  asUIAbility(): UIAbility {
    return this as ESObject as UIAbility;
  }
}

/**
 * Duck-typed BinaryMessenger: records registered handlers per channel and
 * every outgoing binary message. BinaryMessenger references the non-exported
 * SendableBinaryMessageHandler in its signature, so a double assertion is
 * required at the usage site.
 */
export class MockBinaryMessenger {
  handlerMap: Map<string, BinaryMessageHandler | null> = new Map<string, BinaryMessageHandler | null>();
  sentBuffers: Map<string, Array<ArrayBuffer | null>> = new Map<string, Array<ArrayBuffer | null>>();
  sendCount: number = 0;

  send(channel: String, message: ArrayBuffer | null, callback?: ESObject): void {
    this.sendCount++;
    let key: string = String(channel);
    let list: Array<ArrayBuffer | null> | undefined = this.sentBuffers.get(key);
    if (list == undefined) {
      list = new Array<ArrayBuffer | null>();
      this.sentBuffers.set(key, list);
    }
    list.push(message);
  }

  setMessageHandler(channel: String, handler: BinaryMessageHandler | null): void {
    this.handlerMap.set(String(channel), handler);
  }

  getHandler(channel: string): BinaryMessageHandler | null {
    let handler: BinaryMessageHandler | null | undefined = this.handlerMap.get(channel);
    return handler == undefined ? null : handler;
  }

  sentCount(channel: string): number {
    let list: Array<ArrayBuffer | null> | undefined = this.sentBuffers.get(channel);
    return list == undefined ? 0 : list.length;
  }

  lastSent(channel: string): ArrayBuffer | null {
    let list: Array<ArrayBuffer | null> | undefined = this.sentBuffers.get(channel);
    if (list == undefined || list.length === 0) {
      return null;
    }
    return list[list.length - 1];
  }

  asMessenger(): BinaryMessenger {
    return this as ESObject as BinaryMessenger;
  }
}

/**
 * Duck-typed FlutterPluginBinding: the plugin only calls getBinaryMessenger()
 * and getApplicationContext(). FlutterPluginBinding is a concrete class with a
 * heavy constructor, so a duck-typed stub plus double assertion is used.
 */
export class MockFlutterPluginBinding {
  messenger: MockBinaryMessenger = new MockBinaryMessenger();
  context: common.Context | null = null;

  constructor(messenger: MockBinaryMessenger, context: common.Context | null) {
    this.messenger = messenger;
    this.context = context;
  }

  getBinaryMessenger(): BinaryMessenger {
    return this.messenger.asMessenger();
  }

  getApplicationContext(): common.Context {
    return this.context as common.Context;
  }

  asBinding(): FlutterPluginBinding {
    return this as ESObject as FlutterPluginBinding;
  }
}

export class MockAbilityPluginBinding implements AbilityPluginBinding {
  ability: UIAbility;

  constructor(ability: UIAbility) {
    this.ability = ability;
  }

  getAbility(): UIAbility {
    return this.ability;
  }

  addOnNewWantListener(listener: NewWantListener): void {
  }

  removeOnNewWantListener(listener: NewWantListener): void {
  }

  addOnWindowFocusChangedListener(listener: WindowFocusChangedListener): void {
  }

  removeOnWindowFocusChangedListener(listener: WindowFocusChangedListener): void {
  }

  addOnSaveStateListener(listener: OnSaveStateListener): void {
  }

  removeOnSaveStateListener(listener: OnSaveStateListener): void {
  }
}

/**
 * Captures the binary reply produced by the registered channel handler.
 * A null buffer with replied=true means the notImplemented reply.
 */
export class CaptureReply {
  buffer: ArrayBuffer | null = null;
  replied: boolean = false;

  reply(reply: ArrayBuffer | null): void {
    this.buffer = reply;
    this.replied = true;
  }
}

/**
 * Decodes a reply buffer into a comparable string marker:
 * - 'ok:null' / 'ok:map(0)' / 'ok:<scalar>'
 * - 'err:<code>|<message>' when the envelope is an error
 * - 'not-implemented' for a null reply buffer
 */
export function decodeReplyMarker(buffer: ArrayBuffer | null): string {
  if (buffer == null) {
    return 'not-implemented';
  }
  let codec = StandardMethodCodec.INSTANCE;
  try {
    let value: Any = codec.decodeEnvelope(buffer);
    if (value == null) {
      return 'ok:null';
    }
    if (value instanceof Map) {
      let mapValue: Map<string, Object> = value as Map<string, Object>;
      return 'ok:map(' + mapValue.size + ')';
    }
    return 'ok:' + String(value);
  } catch (e) {
    let code: string = '';
    let message: string = '';
    if (e instanceof FlutterException) {
      code = e.code;
      message = e.message;
    } else {
      let exception = e as Error;
      message = exception.message;
    }
    return 'err:' + code + '|' + message;
  }
}

/**
 * Sends a method call through the binary handler the plugin registered on the
 * mock messenger (exactly the path a real Flutter call takes) and resolves
 * with the decoded reply marker once exactly one reply arrived.
 */
export async function callPluginMethod(messenger: MockBinaryMessenger, channel: string,
  method: string, args: Any): Promise<string> {
  let handler: BinaryMessageHandler | null = messenger.getHandler(channel);
  if (handler == null) {
    return 'no-handler';
  }
  let codec = StandardMethodCodec.INSTANCE;
  let message: ArrayBuffer = codec.encodeMethodCall(new MethodCall(method, args));
  let capture: CaptureReply = new CaptureReply();
  handler.onMessage(message, capture as ESObject as BinaryReply);
  let replied: boolean = await waitFor((): boolean => capture.replied, 2500);
  if (!replied) {
    return 'timeout';
  }
  return decodeReplyMarker(capture.buffer);
}

/**
 * Fake AVSession for setListenerForMesFromController: records the real
 * callback references registered via on() so tests can trigger them.
 */
export class FakeAVSession {
  listenerMap: Map<string, ESObject> = new Map<string, ESObject>();
  onCount: number = 0;
  offCount: number = 0;

  on(type: string, callback: ESObject): void {
    this.onCount++;
    this.listenerMap.set(type, callback);
  }

  off(type: string, callback?: ESObject): void {
    this.offCount++;
    this.listenerMap.delete(type);
  }

  has(type: string): boolean {
    return this.listenerMap.has(type);
  }

  invokeVoid(type: string): void {
    let callback = this.listenerMap.get(type) as (() => void);
    callback();
  }

  invokeNumber(type: string, value: number): void {
    let callback = this.listenerMap.get(type) as ((v: number) => void);
    callback(value);
  }

  invokeString(type: string, value: string): void {
    let callback = this.listenerMap.get(type) as ((v: string) => void);
    callback(value);
  }

  asSession(): avSession.AVSession {
    return this as ESObject as avSession.AVSession;
  }
}

/**
 * Records SessionParameter events dispatched by AudioService. Can also be
 * switched into a throwing mode to exercise the dispatch catch branches.
 */
export class SessionRecorder {
  events: Array<SessionParameter> = new Array<SessionParameter>();
  shouldThrow: boolean = false;

  onEvent(parameter: SessionParameter): void {
    if (this.shouldThrow) {
      throw new Error('recorder boom');
    }
    this.events.push(parameter);
  }

  countOf(type: string): number {
    let count: number = 0;
    for (let parameter of this.events) {
      if (parameter.type === type) {
        count++;
      }
    }
    return count;
  }

  firstOf(type: string): SessionParameter | null {
    for (let parameter of this.events) {
      if (parameter.type === type) {
        return parameter;
      }
    }
    return null;
  }

  reset(): void {
    this.events = new Array<SessionParameter>();
    this.shouldThrow = false;
  }
}
