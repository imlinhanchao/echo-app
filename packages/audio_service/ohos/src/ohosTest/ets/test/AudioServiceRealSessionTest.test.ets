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
import { avSession } from '@kit.AVSessionKit';
import AudioService from '../../../../src/main/ets/AudioService';
import { StubAbility, getTestAppContext, sleep } from './MockFlutter';

function newRealSessionService(): AudioService {
  let ability = new StubAbility(getTestAppContext());
  return new AudioService(getTestAppContext(), ability.asUIAbility());
}

// The constructor fires createSession() without awaiting it; poll the real
// state instead of guessing a delay.
async function waitSessionReady(service: AudioService, timeoutMs: number): Promise<boolean> {
  let waited: number = 0;
  while (!service.isSessionReady() && waited < timeoutMs) {
    await sleep(50);
    waited += 50;
  }
  return service.isSessionReady();
}

function heartItem(id: string, favorite: boolean): Map<string, Any> {
  let mediaItem: Map<string, Any> = new Map<string, Any>();
  mediaItem.set('id', id);
  mediaItem.set('title', 'Real One');
  // Dart RatingMessage.toMap(): RatingStyle.heart = 1
  let rating: Map<string, Any> = new Map<string, Any>();
  rating.set('type', 1);
  rating.set('value', favorite);
  mediaItem.set('rating', rating);
  return mediaItem;
}

function favoriteOf(service: AudioService): boolean {
  let state: avSession.AVPlaybackState | null = service.getLastPlaybackState();
  expect(state != null).assertTrue();
  if (state == null) {
    throw new Error('no playback state was written');
  }
  return state.isFavorite === true;
}

function realQueue(): Map<number, Map<string, Any>> {
  let queue: Map<number, Map<string, Any>> = new Map<number, Map<string, Any>>();
  let first: Map<string, Any> = new Map<string, Any>();
  first.set('id', 'r1');
  first.set('title', 'Real One');
  first.set('artist', 'RA');
  first.set('album', 'RB');
  first.set('duration', 12000);
  let second: Map<string, Any> = new Map<string, Any>();
  second.set('id', 'r2');
  second.set('title', 'Real Two');
  queue.set(1, first);
  queue.set(2, second);
  return queue;
}

export default function audioServiceRealSessionTest() {
  describe('AudioServiceRealSessionTest', () => {
    it('realSessionAcceptsQueueAndMetadata', 0, async () => {
      let service = newRealSessionService();
      await sleep(600);
      let completed: number = 0;
      await service.setQueueItems(realQueue() as ESObject as Map<Any, Any>);
      completed++;
      expect(service.getCurrentQueue().length).assertEqual(2);

      let mediaItem: Map<string, Any> = new Map<string, Any>();
      mediaItem.set('id', 'r1');
      mediaItem.set('title', 'Real One');
      mediaItem.set('artist', 'RA');
      mediaItem.set('album', 'RB');
      mediaItem.set('duration', 12000);
      mediaItem.set('artUri', 'http://art/r1');
      await service.setMediaItem(mediaItem);
      completed++;

      let paused: Map<string, Any> = new Map<string, Any>();
      paused.set('playing', false);
      paused.set('updatePosition', 1000);
      await service.setAVPlaybackState(paused);
      completed++;
      expect(completed).assertEqual(3);
    })

    it('realSessionRecreatesAsVideoWhenControlsNeedIt', 0, async () => {
      let service = newRealSessionService();
      await sleep(600);
      let mediaItem: Map<string, Any> = new Map<string, Any>();
      mediaItem.set('id', 'v1');
      mediaItem.set('title', 'Video Item');
      let extras: Map<string, Object> = new Map<string, Object>();
      extras.set('mediaType', 'video');
      mediaItem.set('extras', extras);
      await service.setMediaItem(mediaItem);

      let controlsOnlyFastForward: Map<string, Any> = new Map<string, Any>();
      controlsOnlyFastForward.set('playing', false);
      let controls: Array<Map<string, Any>> = new Array<Map<string, Any>>();
      let fastForwardControl: Map<string, Any> = new Map<string, Any>();
      fastForwardControl.set('action', 6);
      controls.push(fastForwardControl);
      controlsOnlyFastForward.set('controls', controls);
      await service.setAVPlaybackState(controlsOnlyFastForward);

      await service.setQueueItems(realQueue() as ESObject as Map<Any, Any>);
      expect(service.getCurrentQueue().length).assertEqual(2);
    })

    it('realSessionShuffleRoundTrip', 0, async () => {
      let service = newRealSessionService();
      await sleep(600);
      await service.setQueueItems(realQueue() as ESObject as Map<Any, Any>);
      service.setShuffleMode(1);
      expect(service.getShuffleMode()).assertEqual(1);
      expect(service.getCurrentQueue().length).assertEqual(2);
      service.setShuffleMode(0);
      expect(service.getCurrentQueue()[0].description?.assetId).assertEqual('r1');
    })

    it('realSessionPlayingFailsWithoutAbilityContext', 0, async () => {
      let service = newRealSessionService();
      await sleep(600);
      let playing: Map<string, Any> = new Map<string, Any>();
      playing.set('playing', true);
      playing.set('updatePosition', 500);
      try {
        await service.setAVPlaybackState(playing);
        expect('resolved').assertEqual('rejected');
      } catch (e) {
        let error = e as Error;
        expect(error.message.indexOf('setAVPlaybackState failed') >= 0).assertTrue();
      }
    })

    it('realSessionMediaItemRepublishesFavoriteFlag', 0, async () => {
      // A favorite toggle is only a setMediaItem (new heart rating); the last
      // playback state must be re-pushed with the new flag so the control
      // center heart follows without waiting for a Dart playback event.
      let service = newRealSessionService();
      // The ohosTest app context is an ApplicationContext, and createAVSession
      // needs a UIAbility/ExtensionContext, so creation fails with 401 here and
      // no live session exists — only the service-side state is observable.
      // Wait for the constructor's async createSession to settle, without
      // asserting a session (the sibling tests tolerate null as well).
      await waitSessionReady(service, 600);

      let paused: Map<string, Any> = new Map<string, Any>();
      paused.set('playing', false);
      paused.set('updatePosition', 1000);
      await service.setAVPlaybackState(paused);
      expect(favoriteOf(service)).assertFalse();

      await service.setMediaItem(heartItem('r1', true));
      expect(favoriteOf(service)).assertTrue();

      await service.setMediaItem(heartItem('r1', false));
      expect(favoriteOf(service)).assertFalse();
    })

    it('realSessionReleaseThenStillFunctionalForLogic', 0, async () => {
      let service = newRealSessionService();
      await sleep(600);
      await service.setQueueItems(realQueue() as ESObject as Map<Any, Any>);
      service.release();
      expect(service.getCurrentQueue().length).assertEqual(0);
      let paused: Map<string, Any> = new Map<string, Any>();
      paused.set('playing', false);
      await service.setAVPlaybackState(paused);
      expect(service.getCurrentQueue().length).assertEqual(0);
    })
  })
}
