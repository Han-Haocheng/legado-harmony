import { CloudTtsProviderType } from '../../../domain/model/readaloud/CloudTtsModels';
import { SpeechRoleType } from '../../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * CloudTtsRoleInstructionMapper —— 上游 help/readaloud/playback/CloudTtsRoleInstructionMapper.kt（20 行）逐项复刻。
 * 心声段（Thought）→ 支持内省语气的提供商的自然语言指令。
 */
export class CloudTtsRoleInstructionMapper {
  static readonly VERSION: string = 'speech-role-v1';

  static map(provider: string, roleType: SpeechRoleType): string {
    if (roleType !== SpeechRoleType.Thought) return '';
    switch (provider) {
      case CloudTtsProviderType.OpenAiSpeech:
      case CloudTtsProviderType.GeminiTts:
      case CloudTtsProviderType.Mimo:
      case CloudTtsProviderType.AlibabaCloud:
        return 'Use an intimate internal-monologue delivery, restrained and slightly quieter than spoken dialogue.';
      default:
        return '';
    }
  }
}
