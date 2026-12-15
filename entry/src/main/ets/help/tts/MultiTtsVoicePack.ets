import {
  MultiTtsArchiveResolution,
  MultiTtsEngine,
  MultiTtsErrorCode,
  MultiTtsNamedText,
  MultiTtsPackError,
  MultiTtsRoleRule,
  MultiTtsSpeaker,
  MultiTtsSpeakerGroup,
  MultiTtsVoiceItem,
  MultiTtsVoicePack,
  MultiTtsVoicePoolGroup,
} from '../../model/tts/MultiTtsModels';
import {
  MULTITTS_YAML_FILES,
  MultiTtsYaml,
  MultiTtsYamlKind,
  MultiTtsYamlNode,
  scanUnknownTag,
} from './MultiTtsYaml';

/**
 * MultiTTS 语音包解析器：目录形态 / zip 形态 → 本端模型。
 *
 * 目录与 zip 的差别只在「怎么拿到四个条目的名字与正文」——那一步由调用方经 MultiTtsSourceReader 端口提供
 * （产品实现走 @ohos.zlib 解包，见 PORTING.md），本类只做「条目名 → 四个 yaml」的定位与解析，因此可离线重放。
 *
 * 显式错误（缺任一项都不静默丢）：
 *   E_MISSING_FILE  四个 yaml 缺件（消息列出缺失名，升序）
 *   E_UNKNOWN_TAG   出现白名单外的 !! 标签（消息带文件名之外的行号，行号按该文件 1 起算）
 *   E_EMPTY_ENGINES engines.yaml 没有 engines 列表（上游会回落内置清单，本端不内置 → 显式报错）
 *   E_UNKNOWN_ENGINE config 组名 / 池 value 前缀 / 角色 speakerId 前缀引用了 engines.yaml 里没有的 code
 *   E_MALFORMED     结构或标量超出本解析器子集
 */
export class MultiTtsVoicePackParser {
  static readonly FILES: string[] = MULTITTS_YAML_FILES;

  static baseName(name: string): string {
    const slash = name.lastIndexOf('/');
    return slash < 0 ? name : name.slice(slash + 1);
  }

  /** zip/目录条目名清单 → 四个 yaml 的定位结果；大小写不敏感的 basename 匹配，先到先得。 */
  static resolveEntries(names: string[]): MultiTtsArchiveResolution {
    const out = new MultiTtsArchiveResolution();
    for (const key of MULTITTS_YAML_FILES) {
      let found: string | null = null;
      for (const entry of names) {
        if (entry.endsWith('/')) continue;
        if (MultiTtsVoicePackParser.baseName(entry).toLowerCase() === key.toLowerCase()) {
          found = entry;
          break;
        }
      }
      if (found === null) {
        out.missing.push(key);
      } else if (key === 'engines.yaml') {
        out.engines = found;
      } else if (key === 'config.yaml') {
        out.config = found;
      } else if (key === 'voice_pool.yaml') {
        out.voicePool = found;
      } else {
        out.roles = found;
      }
    }
    return out;
  }

  /** 四个具名正文 → 全量模型。条目名按 basename 归位（zip 里常带一层目录前缀）。 */
  static parseFiles(files: MultiTtsNamedText[]): MultiTtsVoicePack {
    const texts: Map<string, string> = new Map<string, string>();
    for (const file of files) {
      const key = MultiTtsVoicePackParser.baseName(file.name).toLowerCase();
      if (!texts.has(key)) texts.set(key, file.text);
    }
    const missing: string[] = [];
    for (const key of MULTITTS_YAML_FILES) {
      if (!texts.has(key)) missing.push(key);
    }
    if (missing.length > 0) {
      missing.sort();
      throw new MultiTtsPackError(MultiTtsErrorCode.MissingFile, 'missing file(s): ' + missing.join(', '));
    }
    for (const key of MULTITTS_YAML_FILES) {
      const bad = scanUnknownTag(texts.get(key) as string);
      if (bad !== null) {
        throw new MultiTtsPackError(MultiTtsErrorCode.UnknownTag, 'unsupported yaml tag: ' + bad);
      }
    }
    const pack = new MultiTtsVoicePack();
    pack.engines = MultiTtsVoicePackParser.parseEngines(texts.get('engines.yaml') as string);
    pack.speakerGroups = MultiTtsVoicePackParser.parseConfig(texts.get('config.yaml') as string);
    pack.voicePool = MultiTtsVoicePackParser.parseVoicePool(texts.get('voice_pool.yaml') as string);
    pack.roles = MultiTtsVoicePackParser.parseRoles(texts.get('roles.yaml') as string);
    MultiTtsVoicePackParser.checkEngineCodes(pack);
    return pack;
  }

  static parseEngines(text: string): MultiTtsEngine[] {
    const root = MultiTtsYaml.parse(text);
    const node = root.get('engines');
    if (node === null || (node.kind === MultiTtsYamlKind.Scalar && node.scalar === null)) {
      throw new MultiTtsPackError(MultiTtsErrorCode.EmptyEngines, 'engines.yaml has no engines list');
    }
    if (node.kind !== MultiTtsYamlKind.Sequence) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, 'engines must be a sequence');
    }
    if (node.items.length === 0) {
      throw new MultiTtsPackError(MultiTtsErrorCode.EmptyEngines, 'engines.yaml has no engines list');
    }
    const out: MultiTtsEngine[] = [];
    for (const item of node.items) {
      const engine = new MultiTtsEngine();
      engine.code = MultiTtsVoicePackParser.textOfRequired(item, 'code', '');
      engine.name = MultiTtsVoicePackParser.textOfRequired(item, 'name', '');
      engine.note = MultiTtsVoicePackParser.textOf(item, 'note', null);
      engine.param = MultiTtsVoicePackParser.textOf(item, 'param', null);
      engine.type = MultiTtsVoicePackParser.textOf(item, 'type', null);
      engine.url = MultiTtsVoicePackParser.textOf(item, 'url', null);
      engine.header = MultiTtsVoicePackParser.textOf(item, 'header', null);
      out.push(engine);
    }
    return out;
  }

  static parseConfig(text: string): MultiTtsSpeakerGroup[] {
    const root = MultiTtsYaml.parse(text);
    const groups: MultiTtsSpeakerGroup[] = [];
    for (const entry of root.entries) {
      const group = new MultiTtsSpeakerGroup();
      group.engineCode = entry.key;
      if (entry.node.kind === MultiTtsYamlKind.Sequence) {
        for (const item of entry.node.items) {
          group.speakers.push(MultiTtsVoicePackParser.parseSpeaker(item));
        }
      }
      groups.push(group);
    }
    return groups;
  }

  static parseSpeaker(item: MultiTtsYamlNode): MultiTtsSpeaker {
    const speaker = new MultiTtsSpeaker();
    speaker.avatar = MultiTtsVoicePackParser.textOf(item, 'avatar', null);
    speaker.code = MultiTtsVoicePackParser.textOf(item, 'code', null);
    speaker.desc = MultiTtsVoicePackParser.textOf(item, 'desc', null);
    speaker.extendUI = MultiTtsVoicePackParser.textOf(item, 'extendUI', null);
    speaker.gender = MultiTtsVoicePackParser.intOf(item, 'gender', 0);
    speaker.group = MultiTtsVoicePackParser.textOf(item, 'group', null);
    speaker.id = MultiTtsVoicePackParser.textOf(item, 'id', null);
    speaker.locale = MultiTtsVoicePackParser.textOf(item, 'locale', null);
    speaker.name = MultiTtsVoicePackParser.textOf(item, 'name', null);
    speaker.note = MultiTtsVoicePackParser.textOf(item, 'note', null);
    speaker.param = MultiTtsVoicePackParser.textOf(item, 'param', null);
    speaker.pitch = MultiTtsVoicePackParser.floatOf(item, 'pitch', 1.0);
    speaker.sampleRate = MultiTtsVoicePackParser.intOf(item, 'sampleRate', 0);
    speaker.speed = MultiTtsVoicePackParser.floatOf(item, 'speed', 0.0);
    speaker.type = MultiTtsVoicePackParser.intOf(item, 'type', 0);
    speaker.volume = MultiTtsVoicePackParser.floatOf(item, 'volume', 0.0);
    return speaker;
  }

  static parseVoicePool(text: string): MultiTtsVoicePoolGroup[] {
    const root = MultiTtsYaml.parse(text);
    const groups: MultiTtsVoicePoolGroup[] = [];
    for (const entry of root.entries) {
      const group = new MultiTtsVoicePoolGroup();
      group.group = entry.key;
      if (entry.node.kind === MultiTtsYamlKind.Sequence) {
        for (const item of entry.node.items) {
          const voice = new MultiTtsVoiceItem();
          voice.activate = MultiTtsVoicePackParser.boolOf(item, 'activate', false);
          voice.group = MultiTtsVoicePackParser.textOf(item, 'group', null);
          voice.id = MultiTtsVoicePackParser.textOf(item, 'id', null);
          voice.name = MultiTtsVoicePackParser.textOf(item, 'name', null);
          voice.value = MultiTtsVoicePackParser.textOf(item, 'value', null);
          group.items.push(voice);
        }
      }
      groups.push(group);
    }
    return groups;
  }

  static parseRoles(text: string): MultiTtsRoleRule[] {
    const root = MultiTtsYaml.parse(text);
    const node = root.get('roles');
    const out: MultiTtsRoleRule[] = [];
    if (node === null) return out;
    if (node.kind !== MultiTtsYamlKind.Sequence) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, 'roles must be a sequence');
    }
    for (const item of node.items) {
      const rule = new MultiTtsRoleRule();
      rule.activate = MultiTtsVoicePackParser.boolOf(item, 'activate', false);
      rule.group = MultiTtsVoicePackParser.textOf(item, 'group', null);
      rule.isAbstract = MultiTtsVoicePackParser.boolOf(item, 'isAbstract', false);
      rule.matchAfter = MultiTtsVoicePackParser.boolOf(item, 'matchAfter', false);
      rule.matchBefore = MultiTtsVoicePackParser.boolOf(item, 'matchBefore', false);
      rule.message = MultiTtsVoicePackParser.textOf(item, 'message', null);
      rule.mode = MultiTtsVoicePackParser.intOf(item, 'mode', 2);
      rule.name = MultiTtsVoicePackParser.textOf(item, 'name', null);
      rule.regex = MultiTtsVoicePackParser.textOf(item, 'regex', null);
      rule.speakerId = MultiTtsVoicePackParser.textOf(item, 'speakerId', null);
      rule.speakerName = MultiTtsVoicePackParser.textOf(item, 'speakerName', null);
      out.push(rule);
    }
    return out;
  }

  /** 引用一致性：组名 / 池 value 前缀 / 角色 speakerId 前缀都必须能在 engines.yaml 找到 code。 */
  static checkEngineCodes(pack: MultiTtsVoicePack): void {
    const codes: Set<string> = new Set<string>();
    for (const engine of pack.engines) codes.add(engine.code);
    for (const group of pack.speakerGroups) {
      if (!codes.has(group.engineCode)) {
        throw new MultiTtsPackError(MultiTtsErrorCode.UnknownEngine,
          'unknown engine code: ' + group.engineCode + ' (referenced by config group)');
      }
    }
    for (const group of pack.voicePool) {
      for (const item of group.items) {
        const prefix = MultiTtsVoicePackParser.enginePrefixOf(item.value);
        if (prefix !== null && !codes.has(prefix)) {
          throw new MultiTtsPackError(MultiTtsErrorCode.UnknownEngine,
            'unknown engine code: ' + prefix + ' (referenced by voice pool value)');
        }
      }
    }
    for (const rule of pack.roles) {
      const prefix = MultiTtsVoicePackParser.enginePrefixOf(rule.speakerId);
      if (prefix !== null && !codes.has(prefix)) {
        throw new MultiTtsPackError(MultiTtsErrorCode.UnknownEngine,
          'unknown engine code: ' + prefix + ' (referenced by role speakerId)');
      }
    }
  }

  /** `<engine.code>_<speaker.code>` 的引擎段；不带下划线（离线内置音色）返回 null。 */
  static enginePrefixOf(value: string | null): string | null {
    if (value === null) return null;
    const at = value.indexOf('_');
    if (at <= 0) return null;
    return value.slice(0, at);
  }

  private static scalarOf(item: MultiTtsYamlNode, key: string): string | null {
    const node = item.get(key);
    if (node === null) return null;
    if (node.kind !== MultiTtsYamlKind.Scalar) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, key + ' must be a scalar (line ' + node.line + ')');
    }
    return node.scalar;
  }

  /** 非空串字段：缺省与显式 null 都落回 fallback（ArkTS 里 string 字段不接受 null）。 */
  private static textOfRequired(item: MultiTtsYamlNode, key: string, fallback: string): string {
    const value = MultiTtsVoicePackParser.textOf(item, key, null);
    return value === null ? fallback : value;
  }

  private static textOf(item: MultiTtsYamlNode, key: string, fallback: string | null): string | null {
    const node = item.get(key);
    if (node === null) return fallback;
    const value = MultiTtsVoicePackParser.scalarOf(item, key);
    return value === null ? fallback : value;
  }

  private static intOf(item: MultiTtsYamlNode, key: string, fallback: number): number {
    const value = MultiTtsVoicePackParser.scalarOf(item, key);
    if (value === null) return fallback;
    if (!/^[+-]?[0-9]+$/.test(value)) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, key + ' must be an integer: ' + value);
    }
    return parseInt(value, 10);
  }

  private static floatOf(item: MultiTtsYamlNode, key: string, fallback: number): number {
    const value = MultiTtsVoicePackParser.scalarOf(item, key);
    if (value === null) return fallback;
    if (!/^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$/.test(value)) {
      throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, key + ' must be a number: ' + value);
    }
    return parseFloat(value);
  }

  private static boolOf(item: MultiTtsYamlNode, key: string, fallback: boolean): boolean {
    const value = MultiTtsVoicePackParser.scalarOf(item, key);
    if (value === null) return fallback;
    if (value === 'true' || value === 'True' || value === 'TRUE') return true;
    if (value === 'false' || value === 'False' || value === 'FALSE') return false;
    throw new MultiTtsPackError(MultiTtsErrorCode.Malformed, key + ' must be a boolean: ' + value);
  }
}
