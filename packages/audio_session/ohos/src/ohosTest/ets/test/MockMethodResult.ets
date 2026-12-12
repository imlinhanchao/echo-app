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

import { MethodResult } from '@ohos/flutter_ohos';

/** Records MethodResult callbacks for assertions. */
export class MockMethodResult implements MethodResult {
  successCount: number = 0;
  errorCount: number = 0;
  notImplementedCount: number = 0;
  lastSuccess: ESObject = null;
  lastErrorCode: string = '';
  lastErrorMessage: string = '';
  lastErrorDetails: ESObject = null;

  success(result: ESObject): void {
    this.successCount++;
    this.lastSuccess = result;
  }

  error(errorCode: string, errorMessage: string, errorDetails: ESObject): void {
    this.errorCount++;
    this.lastErrorCode = errorCode;
    this.lastErrorMessage = errorMessage;
    this.lastErrorDetails = errorDetails;
  }

  notImplemented(): void {
    this.notImplementedCount++;
  }

  replyCount(): number {
    return this.successCount + this.errorCount + this.notImplementedCount;
  }
}
