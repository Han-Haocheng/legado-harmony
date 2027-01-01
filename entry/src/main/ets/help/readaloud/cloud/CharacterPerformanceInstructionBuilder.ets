
import { CloudTtsProviderType } from '../../../domain/model/readaloud/CloudTtsModels';
import { CharacterPerformanceProfile } from '../../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * CharacterPerformanceInstructionBuilder —— 上游 help/readaloud/playback/
 * CharacterPerformanceInstructionBuilder.kt（52 行，object）逐项复刻。
 * 角色表演档案 → 指令文本（声音表演一致性，不进朗读内容）。
 *
 * 形态差异：上游 VoicePoolStore.poolNameOrEmpty（object）-> VoicePoolNamesPort 注入
 * （本端 VoicePoolStore 是实例类、带 DB 面；池名校验按批 4 VoicePoolNamesPort 惯例）；
 * Kotlin Regex [\p{Cc}\p{Cf}] -> 逐字符码点过滤（C0/C1 控制字符 + 常见格式字符）。
 */

/** 平台替身：上游 VoicePoolStore.poolNameOrEmpty 窄接口。 */
export interface VoicePoolNamesPort {
  poolNameOrEmpty(raw: string | null): string;
}

export class CharacterPerformanceInstructionBuilder {
  static readonly VERSION: string = 'character-performance-v1';

  private readonly voicePoolNames: VoicePoolNamesPort;

  constructor(voicePoolNames: VoicePoolNamesPort) {
    this.voicePoolNames = voicePoolNames;
  }

  private static readonly SUPPORTED_PROVIDERS: string[] = [
    CloudTtsProviderType.OpenAiSpeech,
    CloudTtsProviderType.GeminiTts,
    CloudTtsProviderType.Mimo,
    CloudTtsProviderType.AlibabaCloud,
  ];

  build(provider: string, profile: CharacterPerformanceProfile | null): string {
    if (!CharacterPerformanceInstructionBuilder.SUPPORTED_PROVIDERS.includes(provider) || profile === null) return '';
    const role = CharacterPerformanceInstructionBuilder.toRoleLabel(profile.role);
    const voicePool = this.toSafeTraitText(this.voicePoolNames.poolNameOrEmpty(profile.voiceAgeBand));
    const personality = this.toSafeTraitText(profile.personality);
    if (role.trim() === '' && voicePool === '' && personality === '') return '';
    let out = '保持该角色的声音表演一致。';
    if (role !== '') { out += '角色定位：' + role + '。'; }
    if (voicePool !== '') { out += '声音池：' + voicePool + '。'; }
    if (personality !== '') { out += '性格特征：' + personality + '。'; }
    out += '这些内容仅用于控制表演，不要朗读，也不要修改台词。';
    return out;
  }

  /** 上游 String.toRoleLabel()：trim 后按枚举映射。 */
  private static toRoleLabel(role: string): string {
    switch (role.trim()) {
      case 'male_lead': return '男主角';
      case 'female_lead': return '女主角';
      case 'male_supporting': return '男性配角';
      case 'female_supporting': return '女性配角';
      default: return '';
    }
  }

  private toSafeTraitText(text: string): string {
    return CharacterPerformanceInstructionBuilder.stripUnsafe(text);
  }

  /**
   * 上游 replace(CONTROL_CHARACTERS, " ").replace(WHITESPACE, " ").trim().take(240)：
   * [\p{Cc}\p{Cf}] 逐字符换成空格 -> Java \s+（ASCII 空白）折叠 -> trim(<= U+0020) -> 截 240。
   */
  private static stripUnsafe(text: string): string {
    let replaced = '';
    for (const ch of text) {
      const code = ch.codePointAt(0) ?? 0;
      if (CharacterPerformanceInstructionBuilder.isControlOrFormat(code)) {
        replaced += ' ';
      } else {
        replaced += ch;
      }
    }
    const collapsed = replaced.replace(/[ \t\n\x0b\f\r]+/g, ' ');
    const trimmed = collapsed.replace(/^[\u0000-\u0020]+|[\u0000-\u0020]+$/g, '');
    return trimmed.substring(0, 240);
  }

  /** \p{Cc}（C0/C1 控制）+ \p{Cf}（格式字符）常见区段。 */
  private static isControlOrFormat(code: number): boolean {
    if (code <= 0x1f || (code >= 0x7f && code <= 0x9f)) return true;
    if (code === 0x00ad || code === 0x061c || code === 0x180e || code === 0xfeff) return true;
    if (code >= 0x200b && code <= 0x200f) return true;
    if (code >= 0x202a && code <= 0x202e) return true;
    if (code >= 0x2060 && code <= 0x2064) return true;
    if (code >= 0x2066 && code <= 0x206f) return true;
    if (code >= 0xfff9 && code <= 0xfffb) return true;
    if (code >= 0x110bd && code <= 0x110cd) return true;
    if (code >= 0x13430 && code <= 0x1343f) return true;
    if (code >= 0x1bca0 && code <= 0x1bca3) return true;
    if (code >= 0x1d173 && code <= 0x1d17a) return true;
    if (code === 0x600 || code === 0x6dd || code === 0x70f || code === 0x8e2) return true;
    return false;
  }
}
