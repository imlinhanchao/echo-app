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
import { AudioProcessingState, SessionParameter } from '../../../../src/main/ets/AudioProcessingState';

export default function audioProcessingStateTest() {
  describe('AudioProcessingStateTest', () => {
    it('enumValuesMatchDartContract', 0, () => {
      expect(AudioProcessingState.idle).assertEqual(0);
      expect(AudioProcessingState.loading).assertEqual(1);
      expect(AudioProcessingState.buffering).assertEqual(2);
      expect(AudioProcessingState.ready).assertEqual(3);
      expect(AudioProcessingState.completed).assertEqual(4);
      expect(AudioProcessingState.error).assertEqual(5);
    })

    it('sessionParameterOptionalParams', 0, () => {
      let withoutParams: SessionParameter = { type: 'play' };
      expect(withoutParams.type).assertEqual('play');
      expect(withoutParams.params).assertUndefined();
      let withNumber: SessionParameter = { type: 'seek', params: 42 };
      expect(withNumber.params).assertEqual(42);
      let withString: SessionParameter = { type: 'toggleFavorite', params: 'asset-1' };
      expect(withString.params).assertEqual('asset-1');
    })
  })
}
