import { HttpTTS } from '../../../data/entities/HttpTTS';

import { ReadAloudVoice } from '../../../domain/model/readaloud/ReadAloudSpeechModels';
import { HttpTtsSpeakerDraft } from '../../../domain/model/readaloud/HttpTtsCatalogDraft';


/**
 * HttpTtsCatalogExporter —— 上游 help/readaloud/speech/HttpTtsCatalogExporter.kt（42 行）逐行转写。
 * 外部格式只传目录；enabled/excluded 等本机状态由标准备份单独保存。
 *
 * 形态差异（逐条）：Gson JsonArray → 手工组装对象数组后 JSON.stringify；Gson 默认不序列化 null 字段，
 * JSON.stringify 会保留 null —— 备份文件里多出显式 null 键，读取方（restore/Gson）两者都接受。
 */
export class HttpTtsCatalogExporter {
  static export(sources: HttpTTS[], voices: ReadAloudVoice[]): string {
    const byEngine: Map<string, ReadAloudVoice[]> = new Map<string, ReadAloudVoice[]>();
    for (const voice of voices) {
      if (voice.engineType !== ReadAloudVoice.ENGINE_HTTP ||
        voice.managedBy !== ReadAloudVoice.MANAGED_BY_HTTP_SOURCE_CATALOG) continue;
      const bucket: ReadAloudVoice[] | undefined = byEngine.get(voice.engineId);
      if (bucket === undefined) byEngine.set(voice.engineId, [voice]);
      else bucket.push(voice);
    }
    const out: Object[] = [];
    for (const source of sources) {
      const json: Record<string, Object> = JSON.parse(JSON.stringify(source)) as Record<string, Object>;
      const catalog: ReadAloudVoice[] = byEngine.get(source.id.toString()) ?? [];
      if (catalog.length > 0) {
        const speakers: HttpTtsSpeakerDraft[] = [];
        for (const voice of catalog) {
          const speaker: HttpTtsSpeakerDraft = new HttpTtsSpeakerDraft();
          speaker.speakerName = voice.displayName;
          speaker.toneID = voice.speakerId;
          try {
            const tags: string[] = JSON.parse(voice.traitsJson) as string[];
            speaker.tags = Array.isArray(tags) ? tags : [];
          } catch (_error) {
            speaker.tags = [];
          }
          speakers.push(speaker);
        }
        json['speakersJson'] = JSON.stringify(speakers);
        json['emotionsJson'] = catalog[0].emotionCatalogJson;
      }
      out.push(json);
    }
    return JSON.stringify(out);
  }
}
