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
import { AudioProcessingState } from '../../../../src/main/ets/AudioProcessingState';
import { StubAbility, getTestAppContext } from './MockFlutter';

function newLogicService(): AudioService {
  let ability = new StubAbility(null);
  return new AudioService(getTestAppContext(), ability.asUIAbility());
}

function fullItem(id: string): Map<string, Any> {
  let item: Map<string, Any> = new Map<string, Any>();
  item.set('id', id);
  item.set('title', 'Title-' + id);
  item.set('album', 'Album-' + id);
  item.set('artist', 'Artist-' + id);
  item.set('genre', 'Rock');
  item.set('duration', 60000);
  item.set('artUri', 'http://art/' + id);
  item.set('playable', true);
  item.set('displayTitle', 'Display-' + id);
  item.set('displaySubtitle', 'Subtitle-' + id);
  item.set('displayDescription', 'Desc-' + id);
  let rating: Map<string, Object> = new Map<string, Object>();
  rating.set('value', 1);
  item.set('rating', rating);
  let extras: Map<string, Object> = new Map<string, Object>();
  extras.set('k', 'v');
  item.set('extras', extras);
  return item;
}

function subtitleOnlyItem(id: string): Map<string, Any> {
  let item: Map<string, Any> = new Map<string, Any>();
  item.set('id', id);
  item.set('displayTitle', 'DT-' + id);
  item.set('displaySubtitle', 'DS-' + id);
  item.set('displayDescription', 'DD-' + id);
  item.set('artUri', 'http://art/sub/' + id);
  return item;
}

function itemWithoutId(): Map<string, Any> {
  let item: Map<string, Any> = new Map<string, Any>();
  item.set('title', 'no-id-item');
  return item;
}

function minimalItem(id: string): Map<string, Any> {
  let item: Map<string, Any> = new Map<string, Any>();
  item.set('id', id);
  return item;
}

// Media item whose rating is `{type, value}` as Dart's RatingMessage.toMap()
// sends it (RatingStyle.heart = 1).
function ratedItem(id: string, type: number, value: Any): Map<string, Any> {
  let item: Map<string, Any> = minimalItem(id);
  item.set('title', 'Title-' + id);
  let rating: Map<string, Any> = new Map<string, Any>();
  rating.set('type', type);
  rating.set('value', value);
  item.set('rating', rating);
  return item;
}

function pausedState(): Map<string, Any> {
  let state: Map<string, Any> = new Map<string, Any>();
  state.set('playing', false);
  state.set('updatePosition', 1000);
  return state;
}

// The favorite flag on the playback state last handed to the session.
function favoriteOf(service: AudioService): boolean {
  let state: avSession.AVPlaybackState | null = service.getLastPlaybackState();
  expect(state != null).assertTrue();
  if (state == null) {
    throw new Error('no playback state was written');
  }
  return state.isFavorite === true;
}

function buildQueue(itemCount: number): Map<number, Map<string, Any>> {
  let queue: Map<number, Map<string, Any>> = new Map<number, Map<string, Any>>();
  queue.set(1, fullItem('a1'));
  if (itemCount >= 2) {
    queue.set(2, fullItem('a2'));
  }
  if (itemCount >= 3) {
    queue.set(3, fullItem('a3'));
  }
  return queue;
}

function sortedAssetIds(items: Array<avSession.AVQueueItem>): string {
  let ids: Array<string> = [];
  for (let item of items) {
    ids.push(item.description?.assetId ?? '');
  }
  ids.sort();
  return ids.join(',');
}

export default function audioServiceTest() {
  describe('AudioServiceTest', () => {
    it('setQueueItemsSkipsItemWithoutId', 0, async () => {
      let service = newLogicService();
      let queue: Map<number, Map<string, Any>> = new Map<number, Map<string, Any>>();
      queue.set(1, fullItem('a1'));
      queue.set(2, subtitleOnlyItem('a2'));
      queue.set(3, itemWithoutId());
      queue.set(4, minimalItem('a3'));
      await service.setQueueItems(queue as ESObject as Map<Any, Any>);
      let current = service.getCurrentQueue();
      expect(current.length).assertEqual(3);
      expect(sortedAssetIds(current)).assertEqual('a1,a2,a3');
    })

    it('setQueueItemsEmptyQueueKeepsEmptyState', 0, async () => {
      let service = newLogicService();
      let queue: Map<number, Map<string, Any>> = new Map<number, Map<string, Any>>();
      await service.setQueueItems(queue as ESObject as Map<Any, Any>);
      expect(service.getCurrentQueue().length).assertEqual(0);
    })

    it('setMediaItemRequiresId', 0, async () => {
      let service = newLogicService();
      let mediaItem: Map<string, Any> = new Map<string, Any>();
      mediaItem.set('title', 'no-id');
      try {
        await service.setMediaItem(mediaItem);
        expect('resolved').assertEqual('rejected');
      } catch (e) {
        let error = e as Error;
        expect(error.message.indexOf('setMediaItem failed') >= 0).assertTrue();
      }
    })

    it('setMediaItemResolvesForHeadMiddleTailAndUnknown', 0, async () => {
      let service = newLogicService();
      await service.setQueueItems(buildQueue(3) as ESObject as Map<Any, Any>);
      let completed: number = 0;
      await service.setMediaItem(fullItem('a1'));
      completed++;
      await service.setMediaItem(fullItem('a2'));
      completed++;
      await service.setMediaItem(fullItem('a3'));
      completed++;
      await service.setMediaItem(fullItem('zz-not-in-queue'));
      completed++;
      let mediaItem: Map<string, Any> = fullItem('a1');
      let extras: Map<string, Object> = new Map<string, Object>();
      extras.set('mediaType', 'video');
      mediaItem.set('extras', extras);
      await service.setMediaItem(mediaItem);
      completed++;
      let withoutDuration: Map<string, Any> = minimalItem('a2');
      withoutDuration.set('title', 'T');
      await service.setMediaItem(withoutDuration);
      completed++;
      expect(completed).assertEqual(6);
    })

    it('setMediaItemSingleItemQueue', 0, async () => {
      let service = newLogicService();
      await service.setQueueItems(buildQueue(1) as ESObject as Map<Any, Any>);
      await service.setMediaItem(fullItem('a1'));
      expect(service.getCurrentQueue().length).assertEqual(1);
    })

    it('intervalSettersAcceptAndIgnoreValues', 0, async () => {
      let service = newLogicService();
      service.setFastForwardInterval(30000);
      service.setFastForwardInterval(12345);
      service.setRewindInterval(15000);
      service.setRewindInterval(7);
      service.setArtDownscaleSize(100, 80);
      let completed: number = 0;
      await service.setQueueItems(buildQueue(2) as ESObject as Map<Any, Any>);
      completed++;
      await service.setMediaItem(fullItem('a1'));
      completed++;
      expect(completed).assertEqual(2);
    })

    it('setAVPlaybackStateIdleDismissesSystemPlayer', 0, async () => {
      // The StubAbility context cannot host a real AVSession (this.session
      // stays null), so dismissal is observed via a createSession probe:
      // after idle, setMediaItem must not rebuild the dismissed session.
      let createSessionCalls: Array<string> = new Array<string>();
      class ProbedService extends AudioService {
        async createSession(sessionType?: avSession.AVSessionType): Promise<void> {
          createSessionCalls.push('create');
          await super.createSession(sessionType);
        }
      }
      let service = new ProbedService(getTestAppContext(), new StubAbility(null).asUIAbility());
      // The constructor fires the single (failing) initial session creation.
      expect(createSessionCalls.length).assertEqual(1);
      let idle: Map<string, Any> = new Map<string, Any>();
      idle.set('playing', false);
      idle.set('processingState', AudioProcessingState.idle);
      idle.set('updatePosition', 8000);
      await service.setAVPlaybackState(idle);
      // A later idle update must not throw or recreate a visible player.
      await service.setAVPlaybackState(idle);
      let mediaItem: Map<string, Any> = new Map<string, Any>();
      mediaItem.set('id', 'after-stop');
      mediaItem.set('title', 'After Stop');
      await service.setMediaItem(mediaItem);
      // The sessionDismissed guard kept setMediaItem from recreating the
      // session; visual dismissal itself needs a device AVSession test.
      expect(createSessionCalls.length).assertEqual(1);
    })

    it('setAVPlaybackStatePausedVariantsResolve', 0, async () => {
      let service = newLogicService();
      let completed: number = 0;

      let pausedWithPosition: Map<string, Any> = new Map<string, Any>();
      pausedWithPosition.set('playing', false);
      pausedWithPosition.set('updatePosition', 5000);
      pausedWithPosition.set('updateTime', 123456);
      pausedWithPosition.set('queueIndex', 1);
      pausedWithPosition.set('shuffleMode', 0);
      pausedWithPosition.set('repeatMode', 0);
      pausedWithPosition.set('speed', 1.5);
      await service.setAVPlaybackState(pausedWithPosition);
      completed++;

      let completedState: Map<string, Any> = new Map<string, Any>();
      completedState.set('playing', false);
      completedState.set('processingState', 4);
      await service.setAVPlaybackState(completedState);
      completed++;

      let shufflePriority: Map<string, Any> = new Map<string, Any>();
      shufflePriority.set('playing', false);
      shufflePriority.set('shuffleMode', 2);
      shufflePriority.set('repeatMode', 1);
      await service.setAVPlaybackState(shufflePriority);
      completed++;

      let repeatList: Map<string, Any> = new Map<string, Any>();
      repeatList.set('playing', false);
      repeatList.set('repeatMode', 3);
      repeatList.set('bufferedPosition', 100);
      repeatList.set('errorCode', 7);
      repeatList.set('errorMessage', 'boom');
      repeatList.set('captioningEnabled', true);
      await service.setAVPlaybackState(repeatList);
      completed++;

      let repeatOne: Map<string, Any> = new Map<string, Any>();
      repeatOne.set('playing', false);
      repeatOne.set('repeatMode', 1);
      await service.setAVPlaybackState(repeatOne);
      completed++;

      expect(completed).assertEqual(5);
    })

    it('setAVPlaybackStatePlayingFailsWithoutBackgroundTask', 0, async () => {
      let service = newLogicService();
      let playingState: Map<string, Any> = new Map<string, Any>();
      playingState.set('playing', true);
      playingState.set('updatePosition', 1000);
      try {
        await service.setAVPlaybackState(playingState);
        expect('resolved').assertEqual('rejected');
      } catch (e) {
        let error = e as Error;
        expect(error.message.indexOf('setAVPlaybackState failed') >= 0).assertTrue();
      }
    })

    it('resolvePlaybackStateMapsBufferingToFreezeProgress', 0, () => {
      // Not-ready states report PAUSE so the lock screen and control center stop
      // interpolating without forcing speed to 0 (that zeroes the skip step).
      expect(AudioService.resolvePlaybackState(true, AudioProcessingState.idle))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
      expect(AudioService.resolvePlaybackState(true, AudioProcessingState.loading))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
      expect(AudioService.resolvePlaybackState(false, AudioProcessingState.loading))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
      expect(AudioService.resolvePlaybackState(true, AudioProcessingState.buffering))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
      expect(AudioService.resolvePlaybackState(false, AudioProcessingState.buffering))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
      expect(AudioService.resolvePlaybackState(true, AudioProcessingState.error))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
      // Playing + ready/completed, or no processingState provided → PLAY
      expect(AudioService.resolvePlaybackState(true, AudioProcessingState.ready))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PLAY);
      expect(AudioService.resolvePlaybackState(true, AudioProcessingState.completed))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PLAY);
      expect(AudioService.resolvePlaybackState(true, undefined as ESObject as number))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PLAY);
      expect(AudioService.resolvePlaybackState(false, AudioProcessingState.ready))
        .assertEqual(avSession.PlaybackState.PLAYBACK_STATE_PAUSE);
    })

    it('setAVPlaybackStateBufferingKeepsBackgroundTaskFlow', 0, async () => {
      // buffering with playing=true still goes through startContinuousTask to keep
      // the background task (throws 'setAVPlaybackState failed' without an ability
      // context, per the existing convention)
      let service = newLogicService();
      let bufferingState: Map<string, Any> = new Map<string, Any>();
      bufferingState.set('playing', true);
      bufferingState.set('processingState', AudioProcessingState.buffering);
      bufferingState.set('updatePosition', 8000);
      try {
        await service.setAVPlaybackState(bufferingState);
        expect('resolved').assertEqual('rejected');
      } catch (e) {
        let error = e as Error;
        expect(error.message.indexOf('setAVPlaybackState failed') >= 0).assertTrue();
      }
    })

    it('playbackStateCarriesMediaItemHeartRating', 0, async () => {
      // Without a live session (StubAbility context is null) setMediaItem cannot
      // re-push the last state, so the flag is read back on the next state.
      let service = newLogicService();
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();

      await service.setMediaItem(ratedItem('a1', 1, true));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertTrue();

      // A heart rating of false clears the icon again.
      await service.setMediaItem(ratedItem('a1', 1, false));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();

      // Only RatingStyle.heart (1) maps: thumb (2) and stars (4) with a truthy
      // value are ignored.
      await service.setMediaItem(ratedItem('a1', 2, true));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();
      await service.setMediaItem(ratedItem('a1', 4, 3));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();

      // A rating without a type (fullItem), one that is not a map, and an item
      // without any rating all keep the flag off.
      await service.setMediaItem(fullItem('a1'));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();
      let untyped: Map<string, Any> = fullItem('a1');
      untyped.set('rating', 'not-a-map' as Any);
      await service.setMediaItem(untyped);
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();
      await service.setMediaItem(minimalItem('a1'));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();
    })

    it('releaseAndIdleClearFavoriteState', 0, async () => {
      let service = newLogicService();
      await service.setMediaItem(ratedItem('a1', 1, true));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertTrue();
      // idle tears the session down: the cached state must not be re-pushed to
      // the session rebuilt by the next playback.
      let idle: Map<string, Any> = pausedState();
      idle.set('processingState', AudioProcessingState.idle);
      await service.setAVPlaybackState(idle);
      expect(service.getLastPlaybackState()).assertNull();

      // A later state after a non-rated item starts from "not favorite".
      await service.setMediaItem(ratedItem('a2', 1, true));
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertTrue();
      service.release();
      expect(service.getLastPlaybackState()).assertNull();
      await service.setAVPlaybackState(pausedState());
      expect(favoriteOf(service)).assertFalse();
    })

    it('shuffleModeLifecycle', 0, async () => {
      let service = newLogicService();
      await service.setQueueItems(buildQueue(3) as ESObject as Map<Any, Any>);
      expect(service.getShuffleMode()).assertEqual(0);
      expect(service.getNextTrackIndex()).assertEqual(1);
      expect(service.getPreviousTrackIndex()).assertEqual(2);

      service.setShuffleMode(1);
      expect(service.getShuffleMode()).assertEqual(1);
      expect(service.getCurrentQueue().length).assertEqual(3);
      expect(sortedAssetIds(service.getCurrentQueue())).assertEqual('a1,a2,a3');
      let nextInShuffle: number = service.getNextTrackIndex();
      expect(nextInShuffle >= 0 && nextInShuffle < 3).assertTrue();
      let previousInShuffle: number = service.getPreviousTrackIndex();
      expect(previousInShuffle >= 0 && previousInShuffle < 3).assertTrue();

      service.setShuffleMode(0);
      expect(service.getShuffleMode()).assertEqual(0);
      expect(service.getCurrentQueue().length).assertEqual(3);
      expect(service.getCurrentQueue()[0].description?.assetId).assertEqual('a1');
      expect(service.getNextTrackIndex()).assertEqual(1);
      expect(service.getPreviousTrackIndex()).assertEqual(2);
    })

    it('shuffleWithoutQueueShufflesEmpty', 0, () => {
      let service = newLogicService();
      service.setShuffleMode(1);
      expect(service.getShuffleMode()).assertEqual(1);
      expect(service.getCurrentQueue().length).assertEqual(0);
      expect(service.getNextTrackIndex()).assertEqual(0);
      expect(service.getPreviousTrackIndex()).assertEqual(0);
      service.setShuffleMode(0);
      expect(service.getCurrentQueue().length).assertEqual(0);
    })

    it('releaseClearsQueueAndShuffleState', 0, async () => {
      let service = newLogicService();
      await service.setQueueItems(buildQueue(2) as ESObject as Map<Any, Any>);
      service.setShuffleMode(1);
      service.release();
      service.release();
      expect(service.getCurrentQueue().length).assertEqual(0);
      expect(service.getShuffleMode()).assertEqual(0);
      expect(service.getNextTrackIndex()).assertEqual(0);
      expect(service.getPreviousTrackIndex()).assertEqual(0);

      let paused: Map<string, Any> = new Map<string, Any>();
      paused.set('playing', false);
      await service.setAVPlaybackState(paused);
      expect(service.getCurrentQueue().length).assertEqual(0);
    })
  })
}
