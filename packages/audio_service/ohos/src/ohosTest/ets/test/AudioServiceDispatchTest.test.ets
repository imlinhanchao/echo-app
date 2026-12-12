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
import { SessionParameter } from '../../../../src/main/ets/AudioProcessingState';
import { FakeAVSession, SessionRecorder, StubAbility, getTestAppContext } from './MockFlutter';

/**
 * A fresh AudioService wired to a fake session (real callback references are
 * registered on the fake) plus its own recorder, so every test starts from a
 * clean command-filter state.
 */
class WiredService {
  service: AudioService;
  recorder: SessionRecorder = new SessionRecorder();
  fake: FakeAVSession = new FakeAVSession();

  constructor(service: AudioService) {
    this.service = service;
  }
}

function newWiredService(): WiredService {
  let wired = new WiredService(new AudioService(getTestAppContext(), new StubAbility(null).asUIAbility()));
  let target = wired;
  wired.service.setSessionCallback((parameter: SessionParameter) => {
    target.recorder.onEvent(parameter);
  });
  wired.service.setListenerForMesFromController(wired.fake.asSession());
  return wired;
}

function pausedState(): Map<string, Any> {
  let state: Map<string, Any> = new Map<string, Any>();
  state.set('playing', false);
  return state;
}

export default function audioServiceDispatchTest() {
  describe('AudioServiceDispatchTest', () => {
    it('registersAllElevenListeners', 0, () => {
      let wired = newWiredService();
      expect(wired.fake.has('play')).assertTrue();
      expect(wired.fake.has('pause')).assertTrue();
      expect(wired.fake.has('stop')).assertTrue();
      expect(wired.fake.has('playNext')).assertTrue();
      expect(wired.fake.has('playPrevious')).assertTrue();
      expect(wired.fake.has('fastForward')).assertTrue();
      expect(wired.fake.has('rewind')).assertTrue();
      expect(wired.fake.has('seek')).assertTrue();
      expect(wired.fake.has('setSpeed')).assertTrue();
      expect(wired.fake.has('setLoopMode')).assertTrue();
      expect(wired.fake.has('toggleFavorite')).assertTrue();
    })

    it('noParamEventsDispatchWithTypeOnly', 0, () => {
      let wired = newWiredService();
      wired.fake.invokeVoid('play');
      wired.fake.invokeVoid('pause');
      wired.fake.invokeVoid('stop');
      wired.fake.invokeVoid('playNext');
      wired.fake.invokeVoid('playPrevious');
      wired.fake.invokeVoid('fastForward');
      wired.fake.invokeVoid('rewind');
      expect(wired.recorder.events.length).assertEqual(7);
      expect(wired.recorder.countOf('play')).assertEqual(1);
      expect(wired.recorder.countOf('pause')).assertEqual(1);
      expect(wired.recorder.countOf('stop')).assertEqual(1);
      expect(wired.recorder.countOf('playNext')).assertEqual(1);
      expect(wired.recorder.countOf('playPrevious')).assertEqual(1);
      expect(wired.recorder.countOf('fastForward')).assertEqual(1);
      expect(wired.recorder.countOf('rewind')).assertEqual(1);
      let playEvent: SessionParameter | null = wired.recorder.firstOf('play');
      expect(playEvent != null).assertTrue();
      if (playEvent != null) {
        expect(playEvent.params).assertUndefined();
      }
    })

    it('paramEventsForwardParams', 0, () => {
      let wired = newWiredService();
      wired.fake.invokeNumber('seek', 5000);
      wired.fake.invokeNumber('setSpeed', 1.5);
      wired.fake.invokeString('toggleFavorite', 'asset-9');
      let seekEvent: SessionParameter | null = wired.recorder.firstOf('seek');
      expect(seekEvent != null).assertTrue();
      if (seekEvent != null) {
        expect(seekEvent.params).assertEqual(5000);
      }
      let speedEvent: SessionParameter | null = wired.recorder.firstOf('setSpeed');
      expect(speedEvent != null).assertTrue();
      if (speedEvent != null) {
        expect(speedEvent.params).assertEqual(1.5);
      }
      let favoriteEvent: SessionParameter | null = wired.recorder.firstOf('toggleFavorite');
      expect(favoriteEvent != null).assertTrue();
      if (favoriteEvent != null) {
        expect(favoriteEvent.params).assertEqual('asset-9');
      }
    })

    it('loopModeShuffleExitsToSequence', 0, () => {
      let wired = newWiredService();
      wired.fake.invokeNumber('setLoopMode', avSession.LoopMode.LOOP_MODE_SHUFFLE);
      expect(wired.recorder.countOf('setShuffleMode')).assertEqual(1);
      expect(wired.recorder.countOf('setLoopMode')).assertEqual(1);
      let shuffleEvent: SessionParameter | null = wired.recorder.firstOf('setShuffleMode');
      expect(shuffleEvent != null).assertTrue();
      if (shuffleEvent != null) {
        expect(shuffleEvent.params).assertEqual(0);
      }
      let loopEvent: SessionParameter | null = wired.recorder.firstOf('setLoopMode');
      expect(loopEvent != null).assertTrue();
      if (loopEvent != null) {
        expect(loopEvent.params).assertEqual(avSession.LoopMode.LOOP_MODE_SEQUENCE);
      }
    })

    it('loopModeListWrapsToSequence', 0, () => {
      let wired = newWiredService();
      wired.fake.invokeNumber('setLoopMode', avSession.LoopMode.LOOP_MODE_LIST);
      expect(wired.recorder.countOf('setLoopMode')).assertEqual(1);
      let loopEvent: SessionParameter | null = wired.recorder.firstOf('setLoopMode');
      expect(loopEvent != null).assertTrue();
      if (loopEvent != null) {
        expect(loopEvent.params).assertEqual(avSession.LoopMode.LOOP_MODE_SEQUENCE);
      }
    })

    it('loopModeSingleAdvancesToListAndSequenceToSingle', 0, () => {
      let wired = newWiredService();
      wired.fake.invokeNumber('setLoopMode', avSession.LoopMode.LOOP_MODE_SINGLE);
      expect(wired.recorder.countOf('setLoopMode')).assertEqual(1);
      let singleEvent: SessionParameter | null = wired.recorder.firstOf('setLoopMode');
      expect(singleEvent != null).assertTrue();
      if (singleEvent != null) {
        expect(singleEvent.params).assertEqual(avSession.LoopMode.LOOP_MODE_LIST);
      }

      wired.fake.invokeNumber('setLoopMode', avSession.LoopMode.LOOP_MODE_SEQUENCE);
      expect(wired.recorder.countOf('setLoopMode')).assertEqual(2);
      let sequenceEvent: SessionParameter | null = wired.recorder.events[1];
      expect(sequenceEvent != null).assertTrue();
      if (sequenceEvent != null) {
        expect(sequenceEvent.type).assertEqual('setLoopMode');
        expect(sequenceEvent.params).assertEqual(avSession.LoopMode.LOOP_MODE_SINGLE);
      }
    })

    it('controlsFilterDisablesUnlistedCommands', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      let controls: Array<Map<string, Any>> = new Array<Map<string, Any>>();
      let pauseControl: Map<string, Any> = new Map<string, Any>();
      pauseControl.set('action', 1);
      controls.push(pauseControl);
      state.set('controls', controls);
      await wired.service.setAVPlaybackState(state);

      // play and pause stay paired: the controller play/pause button sends
      // either command from its own view of the playback state, so declaring
      // one keeps both dispatchable; seek is not declared and stays filtered.
      wired.fake.invokeVoid('play');
      expect(wired.recorder.countOf('play')).assertEqual(1);
      wired.fake.invokeVoid('pause');
      expect(wired.recorder.countOf('pause')).assertEqual(1);
      wired.fake.invokeNumber('seek', 1);
      expect(wired.recorder.countOf('seek')).assertEqual(0);
    })

    it('repeatAndFavoriteFollowControlsFilter', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      let controls: Array<Map<string, Any>> = new Array<Map<string, Any>>();
      let pauseControl: Map<string, Any> = new Map<string, Any>();
      pauseControl.set('action', 1);
      controls.push(pauseControl);
      state.set('controls', controls);
      await wired.service.setAVPlaybackState(state);

      wired.fake.invokeNumber('setLoopMode', avSession.LoopMode.LOOP_MODE_SINGLE);
      expect(wired.recorder.countOf('setLoopMode')).assertEqual(0);
      wired.fake.invokeString('toggleFavorite', 'x');
      expect(wired.recorder.countOf('toggleFavorite')).assertEqual(0);
    })

    it('systemActionsEnableRepeatAndFavorite', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      let systemActions: Array<number> = new Array<number>();
      systemActions.push(18); // MediaAction.setRepeatMode -> setLoopMode
      systemActions.push(7);  // MediaAction.setRating -> toggleFavorite
      state.set('systemActions', systemActions);
      await wired.service.setAVPlaybackState(state);

      wired.fake.invokeNumber('setLoopMode', avSession.LoopMode.LOOP_MODE_SINGLE);
      expect(wired.recorder.countOf('setLoopMode')).assertEqual(1);
      wired.fake.invokeString('toggleFavorite', 'y');
      expect(wired.recorder.countOf('toggleFavorite')).assertEqual(1);
    })

    it('listenerRegistrationFollowsControls', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      let systemActions: Array<number> = new Array<number>();
      systemActions.push(8);  // seek
      systemActions.push(18); // setRepeatMode -> setLoopMode
      systemActions.push(7);  // setRating -> toggleFavorite
      systemActions.push(21); // setShuffleMode -> shares the setLoopMode listener
      state.set('systemActions', systemActions);
      await wired.service.setAVPlaybackState(state);

      // Re-register on a fresh fake: only enabled commands get listeners
      wired.fake = new FakeAVSession();
      wired.service.setListenerForMesFromController(wired.fake.asSession());
      expect(wired.fake.has('play')).assertFalse();
      expect(wired.fake.has('pause')).assertFalse();
      expect(wired.fake.has('seek')).assertTrue();
      expect(wired.fake.has('setLoopMode')).assertTrue();
      expect(wired.fake.has('toggleFavorite')).assertTrue();
    })

    it('playPauseEnablesBothPlayAndPause', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      let systemActions: Array<number> = new Array<number>();
      systemActions.push(9); // MediaAction.playPause -> play + pause
      state.set('systemActions', systemActions);
      await wired.service.setAVPlaybackState(state);

      wired.fake = new FakeAVSession();
      wired.service.setListenerForMesFromController(wired.fake.asSession());
      expect(wired.fake.has('play')).assertTrue();
      expect(wired.fake.has('pause')).assertTrue();
      expect(wired.fake.has('seek')).assertFalse();
    })

    it('conditionalPlayControlEnablesBothPlayAndPause', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      // The canonical Dart pattern `if (playing) pause else play` declares
      // only MediaControl.pause (action 1) while playing; the OHOS play/pause
      // controller button still needs both commands valid (issue: taps no-op
      // after the play toggle flipped the registered command).
      let controls: Array<Map<string, Any>> = new Array<Map<string, Any>>();
      let control: Map<string, Any> = new Map<string, Any>();
      control.set('action', 1); // MediaAction.pause
      controls.push(control);
      state.set('controls', controls);
      await wired.service.setAVPlaybackState(state);

      wired.fake = new FakeAVSession();
      wired.service.setListenerForMesFromController(wired.fake.asSession());
      expect(wired.fake.has('pause')).assertTrue();
      expect(wired.fake.has('play')).assertTrue();
      expect(wired.fake.has('seek')).assertFalse();
    })

    it('systemActionsEnableCommands', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      let systemActions: Array<number> = new Array<number>();
      systemActions.push(8);
      systemActions.push(99);
      state.set('systemActions', systemActions);
      await wired.service.setAVPlaybackState(state);

      wired.fake.invokeNumber('seek', 250);
      expect(wired.recorder.countOf('seek')).assertEqual(1);
      let seekEvent: SessionParameter | null = wired.recorder.firstOf('seek');
      expect(seekEvent != null).assertTrue();
      if (seekEvent != null) {
        expect(seekEvent.params).assertEqual(250);
      }
      wired.fake.invokeVoid('play');
      expect(wired.recorder.countOf('play')).assertEqual(0);
    })

    it('invalidControlEntriesAreIgnoredButValidOnesApply', 0, async () => {
      let wired = newWiredService();
      let state: Map<string, Any> = pausedState();
      let controls: Array<Map<string, Any>> = new Array<Map<string, Any>>();
      let noActionControl: Map<string, Any> = new Map<string, Any>();
      controls.push(noActionControl);
      let nanControl: Map<string, Any> = new Map<string, Any>();
      nanControl.set('action', NaN);
      controls.push(nanControl);
      let unknownControl: Map<string, Any> = new Map<string, Any>();
      unknownControl.set('action', 99);
      controls.push(unknownControl);
      let playControl: Map<string, Any> = new Map<string, Any>();
      playControl.set('action', 2);
      controls.push(playControl);
      state.set('controls', controls);
      await wired.service.setAVPlaybackState(state);

      wired.fake.invokeVoid('play');
      expect(wired.recorder.countOf('play')).assertEqual(1);
      // play(2) also enables pause: the pair must stay valid together
      wired.fake.invokeVoid('pause');
      expect(wired.recorder.countOf('pause')).assertEqual(1);
    })

    it('withoutControlsAllCommandsEnabled', 0, async () => {
      let wired = newWiredService();
      await wired.service.setAVPlaybackState(pausedState());
      wired.fake.invokeVoid('play');
      wired.fake.invokeVoid('pause');
      wired.fake.invokeNumber('seek', 3);
      expect(wired.recorder.countOf('play')).assertEqual(1);
      expect(wired.recorder.countOf('pause')).assertEqual(1);
      expect(wired.recorder.countOf('seek')).assertEqual(1);
    })

    it('throwingSessionCallbackIsCaught', 0, () => {
      let wired = newWiredService();
      wired.recorder.shouldThrow = true;
      wired.fake.invokeVoid('play');
      expect(wired.recorder.countOf('play')).assertEqual(0);
      wired.recorder.shouldThrow = false;
      wired.fake.invokeVoid('play');
      expect(wired.recorder.countOf('play')).assertEqual(1);
    })

    it('releaseMakesRegisteredCallbacksInert', 0, async () => {
      let wired = newWiredService();
      wired.fake.invokeVoid('play');
      expect(wired.recorder.countOf('play')).assertEqual(1);

      wired.service.release();
      expect(wired.service.getCurrentQueue().length).assertEqual(0);
      wired.fake.invokeVoid('play');
      expect(wired.recorder.countOf('play')).assertEqual(1);
      wired.fake.invokeNumber('seek', 9);
      expect(wired.recorder.countOf('seek')).assertEqual(0);

      let paused: Map<string, Any> = new Map<string, Any>();
      paused.set('playing', false);
      await wired.service.setAVPlaybackState(paused);
      expect(wired.service.getCurrentQueue().length).assertEqual(0);
    })
  })
}
