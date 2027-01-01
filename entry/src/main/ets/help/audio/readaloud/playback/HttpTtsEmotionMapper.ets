import { HttpTtsEmotionDraft } from '../../../../domain/model/readaloud/HttpTtsCatalogDraft';


/**
 * 情绪值 -> 源声明的情绪目录项。
 *
 * 上游对照：help/readaloud/playback/HttpTtsEmotionMapper.kt（41 行，逐行搬运）。
 * 原则（上游注释照抄）：只发送目录声明过的值；未知情绪交给源默认值，不猜测源的私有标签。
 * 未声明目录的旧源继续接收原有变量，兼容它自己的 JS 映射。
 */
export class HttpTtsEmotionMapper {
  static readonly VERSION: string = 'http-emotion-v1';

  /** 上游同义词表：每组第一项是规范值。 */
  private static readonly aliases: string[][] = [
    ['neutral', 'default', '默认', '中性', '正常'],
    ['cheerful', 'happy', '开心', '高兴', '快乐', '愉快'],
    ['sad', 'sadness', '悲伤', '伤心', '难过'],
    ['angry', 'anger', '愤怒', '生气'],
    ['fearful', 'fear', 'scared', '害怕', '恐惧'],
    ['surprised', 'surprise', '惊讶', '吃惊'],
    ['disgusted', 'disgust', '厌恶', '反感'],
    ['whispering', 'whisper', '耳语', '小声', '低语'],
    ['calm', '平静', '冷静'],
  ];

  /** 解析源自带的 emotionsJson（GSON.fromJson(json, Array<HttpTtsEmotionDraft>)）。 */
  static parseCatalog(json: string | null): HttpTtsEmotionDraft[] {
    if (json === null || json.length === 0) {
      return [];
    }
    try {
      const raw = JSON.parse(json) as Object[];
      const result: HttpTtsEmotionDraft[] = [];
      for (const item of raw) {
        const entry = item as Record<string, Object>;
        const name: Object | undefined = entry['emotionName'];
        const tag: Object | undefined = entry['emotionTag'];
        result.push(new HttpTtsEmotionDraft(
          typeof name === 'string' ? name as string : '',
          typeof tag === 'string' ? tag as string : ''));
      }
      return result;
    } catch (e) {
      return [];
    }
  }

  /** 上游 map(emotion, catalog)：精确匹配 -> 同义词 -> 中性目录项 -> 空。 */
  static map(emotion: string, catalog: HttpTtsEmotionDraft[]): HttpTtsEmotionDraft {
    if (catalog.length === 0) {
      return new HttpTtsEmotionDraft('', emotion);
    }
    const key: string = emotion.trim().toLowerCase();
    for (const item of catalog) {
      if (item.emotionTag.toLowerCase() === key || item.emotionName.toLowerCase() === key) {
        return item;
      }
    }
    let synonyms: string[] | null = null;
    for (const group of HttpTtsEmotionMapper.aliases) {
      if (group.indexOf(key) >= 0) {
        synonyms = group;
        break;
      }
    }
    if (synonyms !== null) {
      for (const item of catalog) {
        if (synonyms.indexOf(item.emotionTag.toLowerCase()) >= 0 ||
          synonyms.indexOf(item.emotionName.toLowerCase()) >= 0) {
          return item;
        }
      }
    }
    const neutral: string[] = HttpTtsEmotionMapper.aliases[0];
    for (const item of catalog) {
      if (neutral.indexOf(item.emotionTag.toLowerCase()) >= 0 ||
        neutral.indexOf(item.emotionName.toLowerCase()) >= 0) {
        return item;
      }
    }
    return new HttpTtsEmotionDraft('', '');
  }
}
