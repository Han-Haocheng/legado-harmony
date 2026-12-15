/**
 * MultiTTS 语音包模型（控制层·模型，1:1 字段）。
 *
 * 字段来源（只读反编译产物 /mnt/d/Project/AndroidStudy/.re/multitts-1.8.3/）：
 *   - MultiTtsEngine      ← P/tts/engine/Engine.java:10-17（code/count(transient)/header/name/note/param/type/url）
 *   - MultiTtsEngineConfig← P/tts/engine/EngineConfig.java:6-13（engines）
 *   - MultiTtsSpeaker     ← P/tts/speaker/Speaker.java:12-29（16 字段）
 *   - MultiTtsVoiceItem   ← F6/l.java:56-69、tts/role/VoiceItem.java:6-12（activate/group/id + PairItem 的 name/value）
 *   - MultiTtsRoleRule    ← tts/role/RoleRule.java:8-22（含无参构造的 mode=2 默认）
 *   - MultiTtsRoleConfig  ← tts/role/RoleConfig.java:6-13（roles）
 *
 * 与上游的形态差：Java 的 transient/派生字段（Engine.count、RoleRule.pattern）本端按「不参与解析」处理，
 * count 恒为 0、role 只保留 regex（pattern 是运行期编译产物）。字段名、缺省值、类型语义逐项对齐。
 *
 * 本文件**不 import 任何东西**：它同时被 cases/multitts-voicepack 的 Node 重放直接加载，
 * 保持零依赖才能让 golden 只覆盖纯数据面。
 */

/** P/tts/engine/Engine.java:10-17 */
export class MultiTtsEngine {
  code: string = '';
  /** 上游 transient int count：Gson/解析都不写，恒 0。 */
  count: number = 0;
  header: string | null = null;
  name: string = '';
  note: string | null = null;
  param: string | null = null;
  type: string | null = null;
  url: string | null = null;
}

/** P/tts/engine/EngineConfig.java:6-13 */
export class MultiTtsEngineConfig {
  engines: MultiTtsEngine[] = [];
}

/** P/tts/speaker/Speaker.java:12-29 */
export class MultiTtsSpeaker {
  avatar: string | null = null;
  code: string | null = null;
  desc: string | null = null;
  extendUI: string | null = null;
  gender: number = 0;
  group: string | null = null;
  id: string | null = null;
  locale: string | null = null;
  name: string | null = null;
  note: string | null = null;
  param: string | null = null;
  /** 上游 Speaker() 只把 pitch 置 1.0，其余保持 Java 零值（:27-29）。 */
  pitch: number = 1.0;
  sampleRate: number = 0;
  speed: number = 0.0;
  type: number = 0;
  volume: number = 0.0;
}

/** tts/role/VoiceItem.java:6-12 + ui/common/PairItem.java:10-11 */
export class MultiTtsVoiceItem {
  /** 上游无参构造不置 true（只有三个带参构造置 true），故解析缺省为 false。 */
  activate: boolean = false;
  group: string | null = null;
  id: string | null = null;
  name: string | null = null;
  value: string | null = null;
}

/** tts/role/RoleRule.java:8-22 */
export class MultiTtsRoleRule {
  activate: boolean = false;
  group: string | null = null;
  isAbstract: boolean = false;
  matchAfter: boolean = false;
  matchBefore: boolean = false;
  message: string | null = null;
  /** 上游无参构造置 2（ROLE_RULE_MODE_ROLE）。 */
  mode: number = 2;
  name: string | null = null;
  regex: string | null = null;
  speakerId: string | null = null;
  speakerName: string | null = null;
}

/** tts/role/RoleConfig.java:6-13 */
export class MultiTtsRoleConfig {
  roles: MultiTtsRoleRule[] = [];
}

/** config.yaml 的一组音色（组名 = engines.yaml 的 engine.code）。 */
export class MultiTtsSpeakerGroup {
  engineCode: string = '';
  speakers: MultiTtsSpeaker[] = [];
}

/** voice_pool.yaml 的一组（顶层键即分组名，保持文件出现顺序）。 */
export class MultiTtsVoicePoolGroup {
  group: string = '';
  items: MultiTtsVoiceItem[] = [];
}

/** 一个 MultiTTS 语音包解析后的全量模型。 */
export class MultiTtsVoicePack {
  engines: MultiTtsEngine[] = [];
  speakerGroups: MultiTtsSpeakerGroup[] = [];
  voicePool: MultiTtsVoicePoolGroup[] = [];
  roles: MultiTtsRoleRule[] = [];
}

/** 一个待导入的音色（HttpTTS 目录条目里的发言人位）。 */
export class MultiTtsSpeakerDraft {
  toneID: string = '';
  speakerName: string = '';
  tags: string[] = [];
}

/** 由 MultiTTS 引擎转换来的一个 HttpTTS 源草案（落库时再包成 HttpTtsSourceCatalogEntry）。 */
export class MultiTtsHttpSourceDraft {
  engineCode: string = '';
  name: string = '';
  url: string = '';
  header: string | null = null;
  speakers: MultiTtsSpeakerDraft[] = [];
  /** url 模板里本端求值器不认识的 {{…}} 表达式（按出现顺序去重）；空数组表示模板可完整求值。 */
  unmappedVars: string[] = [];
  /** 参与解析、但未映射进 HttpTTS 请求面的音色参数字段名（用途未验证，只存不假设语义）。 */
  unmappedSpeakerFields: string[] = [];
}

/** 引擎不支持转换的原因（用静态常量而不是 enum：golden 走 Node 的 strip-only 模式，enum 会生成代码）。 */
export class MultiTtsEngineReason {
  static readonly TypeNotHttp: string = 'ENGINE_TYPE_NOT_HTTP';
  static readonly UrlEmpty: string = 'ENGINE_URL_EMPTY';
}

/** 一个无法转换的引擎（显式报出，不静默丢）。 */
export class MultiTtsUnsupportedEngine {
  engineCode: string = '';
  name: string = '';
  type: string | null = null;
  reason: string = '';

  constructor(engineCode: string = '', name: string = '', type: string | null = null, reason: string = '') {
    this.engineCode = engineCode;
    this.name = name;
    this.type = type;
    this.reason = reason;
  }
}

/** 转换结果。fatalCodes 非空时导入必须显式失败。 */
export class MultiTtsConversionResult {
  sources: MultiTtsHttpSourceDraft[] = [];
  unsupported: MultiTtsUnsupportedEngine[] = [];
  /** 被 config 组名 / 池 value 前缀 / 角色 speakerId 前缀引用、但本端无实现的引擎 code（engines.yaml 顺序）。 */
  fatalCodes: string[] = [];
}

/** 去重结果：同包重复导入不产生第二份源。 */
export class MultiTtsImportPlan {
  inserts: MultiTtsHttpSourceDraft[] = [];
  skipped: number = 0;
}

/** 导入回执。 */
export class MultiTtsImportReport {
  inserted: number = 0;
  skippedExisting: number = 0;
  speakerCount: number = 0;
  unsupported: MultiTtsUnsupportedEngine[] = [];
  unmappedVars: string[] = [];
}

/** 解析/导入的显式错误码（静态常量，理由同上）。 */
export class MultiTtsErrorCode {
  static readonly MissingFile: string = 'E_MISSING_FILE';
  static readonly UnknownTag: string = 'E_UNKNOWN_TAG';
  static readonly UnknownEngine: string = 'E_UNKNOWN_ENGINE';
  static readonly EmptyEngines: string = 'E_EMPTY_ENGINES';
  static readonly Malformed: string = 'E_MALFORMED';
  static readonly UnsupportedEngine: string = 'E_UNSUPPORTED_ENGINE';
  static readonly NoSource: string = 'E_NO_SOURCE';
}

export class MultiTtsPackError extends Error {
  readonly code: string;

  constructor(code: string, message: string) {
    super(message);
    this.code = code;
  }
}

/** 一个具名文本（目录形态来自文件系统、zip 形态来自压缩包条目）。 */
export class MultiTtsNamedText {
  name: string = '';
  text: string = '';

  constructor(name: string = '', text: string = '') {
    this.name = name;
    this.text = text;
  }
}

/** 压缩包/目录里四个 yaml 的定位结果。 */
export class MultiTtsArchiveResolution {
  engines: string | null = null;
  config: string | null = null;
  voicePool: string | null = null;
  roles: string | null = null;
  missing: string[] = [];
}
