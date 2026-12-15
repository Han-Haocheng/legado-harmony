import {
  MultiTtsConversionResult,
  MultiTtsEngine,
  MultiTtsEngineReason,
  MultiTtsHttpSourceDraft,
  MultiTtsImportPlan,
  MultiTtsSpeakerDraft,
  MultiTtsUnsupportedEngine,
  MultiTtsVoicePack,
} from '../../model/tts/MultiTtsModels';
import { HttpTTS } from '../../data/entities/HttpTTS';

/**
 * MultiTTS 引擎 → 本端 HttpTTS 源（+ 音色参数）。
 *
 * 只有 `engine.type` 小写为 `http` **且** `url` 非空才可转换（上游分派看 type，空 url 的 http 引擎
 * 在 smali F6/l.smali:1021-1050 会被整段跳过）。其余引擎**显式报出**，不静默丢。
 *
 * url 模板的三个变量在本端求值器（model/tts/HttpTtsRequest.ets 的 prelude）里有对应绑定：
 *   speakText → speakText、speakSpeed → speakSpeed、voiceCode → currentToneID（唯一改名项）。
 * 其余表达式（例如 java.encodeURI(...)、speakVolume）本端**没有**绑定，逐条记进 unmappedVars 报出；
 * 尤其 java.* 在 service/jsengine 里目前是 L3 未实现的 stub（JsEngineProtocol.ets:37-44），不是可用能力。
 *
 * 音色参数（param/extendUI/sampleRate/speed/volume/pitch/locale）按任务口径**只存不假设语义**：
 * 已随模型完整解析并在 unmappedSpeakerFields 里明示「未映射进请求面」，不据此生成请求参数。
 */
export class MultiTtsHttpSourceMapper {
  /** 本端求值器认识的模板变量（model/tts/HttpTtsRequest.ets 的 prelude + service/jsengine 绑定）。 */
  static readonly SUPPORTED_VARS: string[] = [
    'speakText', 'speakSpeed', 'voiceCode', 'currentToneID', 'currentSpeakerName',
    'currentEmotionName', 'currentEmotionTag',
  ];

  /** 参与解析但未映射进 HttpTTS 请求面的音色字段（用途未验证，只存不假设语义）。 */
  static readonly UNMAPPED_SPEAKER_FIELDS: string[] = [
    'param', 'extendUI', 'sampleRate', 'speed', 'volume', 'pitch', 'locale',
  ];

  static isHttpEngine(engine: MultiTtsEngine): boolean {
    const type = engine.type === null ? '' : engine.type.trim().toLowerCase();
    const url = engine.url === null ? '' : engine.url;
    return type === 'http' && url.length > 0;
  }

  /** 把 MultiTTS 模板变量名换成 legado 侧绑定名；未识别的表达式原样保留（由 unmappedVars 报出）。 */
  static translateTemplate(url: string): string {
    return MultiTtsHttpSourceMapper.eachTemplate(url, (expr: string, whole: string): string => {
      return expr.trim() === 'voiceCode' ? '{{currentToneID}}' : whole;
    });
  }

  /** 模板里本端不认识的表达式（按出现顺序去重，值取 trim 后的原文）。 */
  static collectUnmappedVars(url: string): string[] {
    const out: string[] = [];
    MultiTtsHttpSourceMapper.eachTemplate(url, (expr: string, whole: string): string => {
      const trimmed = expr.trim();
      if (trimmed.length > 0 && !MultiTtsHttpSourceMapper.isSupportedExpression(trimmed) && out.indexOf(trimmed) < 0) {
        out.push(trimmed);
      }
      return whole;
    });
    return out;
  }

  /** 表达式里出现的标识符全部在白名单内才算支持（`2-speakSpeed*0.015` 支持，`java.encodeURI(...)` 不支持）。 */
  static isSupportedExpression(expr: string): boolean {
    const re = /[A-Za-z_$][A-Za-z0-9_$]*/g;
    let match = re.exec(expr);
    while (match !== null) {
      if (MultiTtsHttpSourceMapper.SUPPORTED_VARS.indexOf(match[0]) < 0) return false;
      match = re.exec(expr);
    }
    return true;
  }

  static convert(pack: MultiTtsVoicePack): MultiTtsConversionResult {
    const result = new MultiTtsConversionResult();
    for (const engine of pack.engines) {
      if (!MultiTtsHttpSourceMapper.isHttpEngine(engine)) {
        const http = engine.type !== null && engine.type.trim().toLowerCase() === 'http';
        result.unsupported.push(new MultiTtsUnsupportedEngine(
          engine.code,
          engine.name,
          engine.type,
          http ? MultiTtsEngineReason.UrlEmpty : MultiTtsEngineReason.TypeNotHttp,
        ));
        continue;
      }
      const draft = new MultiTtsHttpSourceDraft();
      draft.engineCode = engine.code;
      draft.name = engine.name.length > 0 ? engine.name : engine.code;
      draft.url = MultiTtsHttpSourceMapper.translateTemplate(engine.url as string);
      draft.header = engine.header;
      draft.unmappedVars = MultiTtsHttpSourceMapper.collectUnmappedVars(engine.url as string);
      draft.unmappedSpeakerFields = MultiTtsHttpSourceMapper.UNMAPPED_SPEAKER_FIELDS;
      for (const group of pack.speakerGroups) {
        if (group.engineCode !== engine.code) continue;
        for (const speaker of group.speakers) {
          const target = new MultiTtsSpeakerDraft();
          target.toneID = speaker.code === null ? '' : speaker.code;
          target.speakerName = speaker.name === null ? target.toneID : speaker.name;
          draft.speakers.push(target);
        }
      }
      result.sources.push(draft);
    }
    result.fatalCodes = MultiTtsHttpSourceMapper.fatalCodes(pack, result);
    return result;
  }

  /**
   * 被包内引用、但本端无实现的引擎 code（按 engines.yaml 顺序）。
   * 「被引用」= 出现在 config 组名 / 池 value 的引擎段 / 角色 speakerId 的引擎段。
   */
  static fatalCodes(pack: MultiTtsVoicePack, result: MultiTtsConversionResult): string[] {
    const converted: Set<string> = new Set<string>();
    for (const source of result.sources) converted.add(source.engineCode);
    const referenced: Set<string> = new Set<string>();
    for (const group of pack.speakerGroups) referenced.add(group.engineCode);
    for (const group of pack.voicePool) {
      for (const item of group.items) {
        const prefix = MultiTtsHttpSourceMapper.enginePrefixOf(item.value);
        if (prefix !== null) referenced.add(prefix);
      }
    }
    for (const rule of pack.roles) {
      const prefix = MultiTtsHttpSourceMapper.enginePrefixOf(rule.speakerId);
      if (prefix !== null) referenced.add(prefix);
    }
    const out: string[] = [];
    for (const engine of pack.engines) {
      if (referenced.has(engine.code) && !converted.has(engine.code)) out.push(engine.code);
    }
    return out;
  }

  static enginePrefixOf(value: string | null): string | null {
    if (value === null) return null;
    const at = value.indexOf('_');
    if (at <= 0) return null;
    return value.slice(0, at);
  }

  /** 去重：同名同 url 的源已存在则跳过（同包重复导入不产生第二份源）。 */
  static plan(existing: HttpTTS[], sources: MultiTtsHttpSourceDraft[]): MultiTtsImportPlan {
    const plan = new MultiTtsImportPlan();
    const keys: Set<string> = new Set<string>();
    for (const source of existing) {
      keys.add(MultiTtsHttpSourceMapper.identityOf(source.name, source.url === null ? '' : source.url));
    }
    for (const source of sources) {
      if (keys.has(MultiTtsHttpSourceMapper.identityOf(source.name, source.url))) {
        plan.skipped++;
        continue;
      }
      plan.inserts.push(source);
    }
    return plan;
  }

  static identityOf(name: string, url: string): string {
    return name + '\u0000' + url;
  }

  private static eachTemplate(url: string, visit: (expr: string, whole: string) => string): string {
    let out = '';
    let i = 0;
    while (i < url.length) {
      const open = url.indexOf('{{', i);
      if (open < 0) {
        out += url.slice(i);
        break;
      }
      const close = url.indexOf('}}', open + 2);
      if (close < 0) {
        out += url.slice(i);
        break;
      }
      out += url.slice(i, open);
      out += visit(url.slice(open + 2, close), url.slice(open, close + 2));
      i = close + 2;
    }
    return out;
  }
}
