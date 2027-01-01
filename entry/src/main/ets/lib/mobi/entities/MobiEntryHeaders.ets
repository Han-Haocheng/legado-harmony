// 上游 app/src/main/java/io/legado/app/lib/mobi/entities/MobiEntryHeaders.kt（8 行）逐字段转写。
// exth 上游为 Map<String, Any> -> ArkTS Map<string, Object>（与仓库 bridge 层 Map<string, Object> 取同一口径）。

import { PalmDocHeader } from './PalmDocHeader';
import { MobiHeader } from './MobiHeader';
import { KF8Header } from './KF8Header';

export class MobiEntryHeaders {
  readonly palmdoc: PalmDocHeader;
  readonly mobi: MobiHeader;
  readonly exth: Map<string, Object>;
  readonly kf8: KF8Header | null;

  constructor(palmdoc: PalmDocHeader, mobi: MobiHeader, exth: Map<string, Object>, kf8: KF8Header | null) {
    this.palmdoc = palmdoc;
    this.mobi = mobi;
    this.exth = exth;
    this.kf8 = kf8;
  }
}
