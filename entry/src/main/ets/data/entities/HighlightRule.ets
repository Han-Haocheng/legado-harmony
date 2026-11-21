import { util } from '@kit.ArkTS';

/**
 * HighlightRule — 上游 data/entities/HighlightRule.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 highlightRules；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class HighlightRule {
  /** 上游 Uuid.random().toString() */
  id: string = util.generateRandomUUID(true);
  name: string = '';
  pattern: string = '';
  sampleText: string = '';
  /** 上游 TARGET_ALL */
  targetScope: number = 0;
  enabled: boolean = true;
  position: number = 0;
  textColor: number | null = null;
  bgColor: number | null = null;
  underlineMode: number = 0;
  underlineColor: number | null = null;
  underlineWidth: number = 1;
  underlineOffset: number = 2;
  underlineSvgPath: string | null = null;
  bgImage: string | null = null;
  bgImageFit: number = 0;
  bgImageScale: number = 1;
  configName: string | null = null;
  fontPath: string | null = null;
  fontWeight: number = 400;
  isItalic: boolean = false;
  fontSizeOffset: number = 0;
  npLeft: number = 0.1;
  npRight: number = 0.1;
  npTop: number = 0.1;
  npBottom: number = 0.1;
  manualNineSlice: boolean = true;
  letterSpacingBefore: number = 0;
  letterSpacingAfter: number = 0;
  lineSpacingTop: number = 0;
  lineSpacingBottom: number = 0;
  bgLengthOffsetLeft: number = 0;
  bgLengthOffsetRight: number = 0;
  borderColor: number | null = null;
  borderWidth: number = 1;
  borderRadius: number = 4;
}
