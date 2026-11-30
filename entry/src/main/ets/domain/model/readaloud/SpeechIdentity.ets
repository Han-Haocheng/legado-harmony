/**
 * SpeechIdentity —— 上游 domain/model/readaloud/SpeechIdentity.kt（48 行）逐项复刻。
 *
 * 五个稳定 id 生成器全部保留真实实现（不是 TODO）：哈希由同目录纯函数 sha256Hex 提供，
 * 对拍过 Node crypto（5 组向量 0 差异，见 SpeechHash.ets 文件头）。
 *
 * 形态差异：object -> 导出函数；Kotlin 的 `take(32)`（取十六进制前 32 位）-> substring(0, 32)；
 * 分隔符沿用上游的 \u0000 / \u0001 / \u0002（本端写作 String.fromCharCode(0/1/2)，避免不可见字符进源码）。
 *
 * 类型来源（上游 ReadAloudSpeechModels.kt 的两个 data class）：
 *  - CanonicalSpeechParagraph：产品侧已在 model/audio/ReadAloudTypes.ets L241 落地（字段同名同序）；
 *  - SpeakerCharacter：目前落在 domain/usecase/ResolveLocalSpeakersUseCase.ets L63（字段同名同序），
 *    属借用位置，口径是把领域模型挪回 domain/model/readaloud 后再改 import（记为技术债，不是我这份文件该定的）。
 */
import { sha256Hex } from './SpeechHash';
import { CanonicalSpeechParagraph } from '../../../model/audio/ReadAloudTypes';
import { SpeakerCharacter } from '../../usecase/ResolveLocalSpeakersUseCase';

const NUL: string = String.fromCharCode(0);
const SOH: string = String.fromCharCode(1);
const STX: string = String.fromCharCode(2);

/** 上游 voiceId：`voice:${sha256(engineType\0engineId\0speakerId).take(32)}` */
export function speechVoiceId(engineType: string, engineId: string, speakerId: string): string {
  return 'voice:' + sha256Hex(engineType + NUL + engineId + NUL + speakerId).substring(0, 32);
}

/** 上游 chapterContentHash：段落按 index / chapterPosition / text 拼接后整体哈希（段间用 \u0001）。 */
export function speechChapterContentHash(paragraphs: CanonicalSpeechParagraph[]): string {
  const parts: string[] = [];
  for (const paragraph of paragraphs) {
    parts.push(paragraph.index + NUL + paragraph.chapterPosition + NUL + paragraph.text);
  }
  return sha256Hex(parts.join(SOH));
}

/** 上游 analysisId：`speech-analysis:${sha256(bookUrl\0chapterIndex\0contentHash\0resolverVersion).take(32)}` */
export function speechAnalysisId(bookUrl: string, chapterIndex: number, contentHash: string,
  resolverVersion: string): string {
  return 'speech-analysis:' + sha256Hex(
    bookUrl + NUL + chapterIndex + NUL + contentHash + NUL + resolverVersion).substring(0, 32);
}

/** 上游 segmentId：`speech-segment:${sha256(analysisId\0paragraphIndex\0start\0end).take(32)}` */
export function speechSegmentId(analysisId: string, paragraphIndex: number, start: number,
  end: number): string {
  return 'speech-segment:' + sha256Hex(
    analysisId + NUL + paragraphIndex + NUL + start + NUL + end).substring(0, 32);
}

/**
 * 上游 characterRevision：角色按 id 升序，逐角色拼接
 * id / name / aliases(升序，用 \u0002 连接) / role / voiceGender / voiceAgeBand / updatedAt(十进制)，
 * 角色之间用 \u0001 连接后哈希。别名本身若含分隔符不做转义（与上游一致）。
 */
export function speechCharacterRevision(characters: SpeakerCharacter[]): string {
  const sorted = characters.slice().sort((left: SpeakerCharacter, right: SpeakerCharacter) =>
    left.id < right.id ? -1 : (left.id > right.id ? 1 : 0));
  const rows: string[] = [];
  for (const character of sorted) {
    const aliases = character.aliases.slice().sort();
    rows.push([character.id, character.name, aliases.join(STX), character.role,
      character.voiceGender, character.voiceAgeBand, character.updatedAt.toString()].join(NUL));
  }
  return sha256Hex(rows.join(SOH));
}
