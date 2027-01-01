import {
  HttpTtsCatalogDraft,
  HttpTtsEmotionDraft,
  HttpTtsSpeakerDraft
} from '../../../domain/model/readaloud/HttpTtsCatalogDraft';


/**
 * HttpTtsCatalogParser —— 上游 help/readaloud/speech/HttpTtsCatalogParser.kt（163 行）逐行转写。
 *
 * 解析 httpTTS 源 JSON 里自带的发言人 / 情绪目录。上游为纯 Kotlin + Gson，本端以 JSON.parse
 * 替代 JsonParser（Gson 的 JsonElement 分类改由 typeof / Array.isArray 判定）。
 *
 * 兼容两种写法（与参考实现一致，第三方源两种都在用）：
 *  - 平铺：[{"speakerName":"晓晓","toneID":"zh-CN-XiaoxiaoNeural"}]
 *  - 分组：[{"groupName":"女声","items":[{"speakerName":"晓晓","toneID":"..."}]}]
 *
 * 字段别名也一并兼容：toneID / toneId / tone_id、emotionTag / tag / value。
 * speakerName 或 toneID 缺一项的条目直接丢弃——只有名字没有音色 id 的发言人是没法合成的。
 */
export class HttpTtsCatalogParser {
  /** 解析单个源对象。返回顺序与源里声明的顺序一致（平铺项在前，分组项在后）。 */
  static parse(sourceJson: string): HttpTtsCatalogDraft {
    const parsed: JsonParseResult = HttpTtsCatalogParser.parseJson(sourceJson);
    if (!parsed.ok) {
      return new HttpTtsCatalogDraft();
    }
    const root: Object | null = parsed.value;
    if (root === null || !HttpTtsCatalogParser.isObject(root)) {
      return new HttpTtsCatalogDraft();
    }
    const obj: Record<string, Object | null> = root as Record<string, Object | null>;
    return HttpTtsCatalogParser.parseCatalog(
      HttpTtsCatalogParser.readString(obj, 'speakersJson'),
      HttpTtsCatalogParser.readString(obj, 'emotionsJson'),
    );
  }

  /**
   * 解析源数组，返回与 HttpTTS.fromJsonArray 同序的目录草稿，便于按下标配对。
   * 顶层不是数组时退化成单对象解析。
   */
  static parseList(sourceJsonArray: string): HttpTtsCatalogDraft[] {
    const parsed: JsonParseResult = HttpTtsCatalogParser.parseJson(sourceJsonArray);
    if (!parsed.ok) {
      return [];
    }
    const root: Object | null = parsed.value;
    if (root === null || !Array.isArray(root)) {
      return [HttpTtsCatalogParser.parse(sourceJsonArray)];
    }
    const result: HttpTtsCatalogDraft[] = [];
    const items: Object[] = root as Object[];
    for (const element of items) {
      if (!HttpTtsCatalogParser.isObject(element)) {
        result.push(new HttpTtsCatalogDraft());
      } else {
        const obj: Record<string, Object | null> = element as Record<string, Object | null>;
        result.push(HttpTtsCatalogParser.parseCatalog(
          HttpTtsCatalogParser.readString(obj, 'speakersJson'),
          HttpTtsCatalogParser.readString(obj, 'emotionsJson'),
        ));
      }
    }
    return result;
  }

  private static parseCatalog(speakersJson: string | null, emotionsJson: string | null): HttpTtsCatalogDraft {
    const draft: HttpTtsCatalogDraft = new HttpTtsCatalogDraft();
    draft.speakers = HttpTtsCatalogParser.parseSpeakers(speakersJson);
    draft.emotions = HttpTtsCatalogParser.parseEmotions(emotionsJson);
    return draft;
  }

  private static parseSpeakers(json: string | null): HttpTtsSpeakerDraft[] {
    const flat: HttpTtsSpeakerDraft[] = [];
    const grouped: HttpTtsSpeakerDraft[] = [];
    const elements: Object[] = HttpTtsCatalogParser.elements(json);
    for (const element of elements) {
      if (!HttpTtsCatalogParser.isObject(element)) {
        continue;
      }
      const obj: Record<string, Object | null> = element as Record<string, Object | null>;
      const itemsValue: Object | null | undefined = obj['items'];
      if (HttpTtsCatalogParser.isArrayValue(itemsValue)) {
        const nested: Object[] = itemsValue as Object[];
        for (const item of nested) {
          if (HttpTtsCatalogParser.isObject(item)) {
            const speaker: HttpTtsSpeakerDraft | null =
              HttpTtsCatalogParser.speakerFrom(item as Record<string, Object | null>);
            if (speaker !== null) {
              grouped.push(speaker);
            }
          }
        }
      } else {
        const speaker: HttpTtsSpeakerDraft | null = HttpTtsCatalogParser.speakerFrom(obj);
        if (speaker !== null) {
          flat.push(speaker);
        }
      }
    }
    // 同一个 toneID 只保留首次出现的那条：重复导入不该让目录翻倍
    return HttpTtsCatalogParser.distinctSpeakers(flat.concat(grouped));
  }

  private static parseEmotions(json: string | null): HttpTtsEmotionDraft[] {
    const flat: HttpTtsEmotionDraft[] = [];
    const grouped: HttpTtsEmotionDraft[] = [];
    const elements: Object[] = HttpTtsCatalogParser.elements(json);
    for (const element of elements) {
      if (!HttpTtsCatalogParser.isObject(element)) {
        continue;
      }
      const obj: Record<string, Object | null> = element as Record<string, Object | null>;
      const itemsValue: Object | null | undefined = obj['items'];
      if (HttpTtsCatalogParser.isArrayValue(itemsValue)) {
        const nested: Object[] = itemsValue as Object[];
        for (const item of nested) {
          if (HttpTtsCatalogParser.isObject(item)) {
            const emotion: HttpTtsEmotionDraft | null =
              HttpTtsCatalogParser.emotionFrom(item as Record<string, Object | null>);
            if (emotion !== null) {
              grouped.push(emotion);
            }
          }
        }
      } else {
        const emotion: HttpTtsEmotionDraft | null = HttpTtsCatalogParser.emotionFrom(obj);
        if (emotion !== null) {
          flat.push(emotion);
        }
      }
    }
    return HttpTtsCatalogParser.distinctEmotions(flat.concat(grouped));
  }

  private static distinctSpeakers(list: HttpTtsSpeakerDraft[]): HttpTtsSpeakerDraft[] {
    const seen: Set<string> = new Set<string>();
    const result: HttpTtsSpeakerDraft[] = [];
    for (const item of list) {
      if (!seen.has(item.toneID)) {
        seen.add(item.toneID);
        result.push(item);
      }
    }
    return result;
  }

  private static distinctEmotions(list: HttpTtsEmotionDraft[]): HttpTtsEmotionDraft[] {
    const seen: Set<string> = new Set<string>();
    const result: HttpTtsEmotionDraft[] = [];
    for (const item of list) {
      if (!seen.has(item.emotionTag)) {
        seen.add(item.emotionTag);
        result.push(item);
      }
    }
    return result;
  }

  private static speakerFrom(obj: Record<string, Object | null>): HttpTtsSpeakerDraft | null {
    const name: string | null = HttpTtsCatalogParser.firstNonBlank(obj, ['speakerName', 'name']);
    const toneId: string | null =
      HttpTtsCatalogParser.firstNonBlank(obj, ['toneID', 'toneId', 'tone_id']);
    if (name === null || toneId === null) {
      return null;
    }
    const draft: HttpTtsSpeakerDraft = new HttpTtsSpeakerDraft();
    draft.speakerName = name;
    draft.toneID = toneId;
    draft.tags = HttpTtsCatalogParser.stringArray(obj, 'tags');
    return draft;
  }

  private static emotionFrom(obj: Record<string, Object | null>): HttpTtsEmotionDraft | null {
    const name: string | null = HttpTtsCatalogParser.firstNonBlank(obj, ['emotionName', 'name']);
    const tag: string | null =
      HttpTtsCatalogParser.firstNonBlank(obj, ['emotionTag', 'tag', 'value']);
    if (name === null || tag === null) {
      return null;
    }
    return new HttpTtsEmotionDraft(name, tag);
  }

  /** 顶层是数组就展开，是单个对象就包一层——两种写法第三方源都在用。 */
  private static elements(json: string | null): Object[] {
    if (json === null || json.trim().length === 0) {
      return [];
    }
    const parsed: JsonParseResult = HttpTtsCatalogParser.parseJson(json);
    if (!parsed.ok) {
      return [];
    }
    const root: Object | null = parsed.value;
    if (root === null) {
      return [];
    }
    if (Array.isArray(root)) {
      return root as Object[];
    }
    if (HttpTtsCatalogParser.isObject(root)) {
      return [root];
    }
    return [];
  }

  private static firstNonBlank(obj: Record<string, Object | null>, names: string[]): string | null {
    for (const name of names) {
      const element: Object | null | undefined = obj[name];
      if (element === null || element === undefined) {
        continue;
      }
      const value: string | null = HttpTtsCatalogParser.primitiveAsString(element);
      if (value === null) {
        continue;
      }
      if (value.trim().length > 0) {
        return value;
      }
    }
    return null;
  }

  private static stringArray(obj: Record<string, Object | null>, name: string): string[] {
    const value: Object | null | undefined = obj[name];
    if (!HttpTtsCatalogParser.isArrayValue(value)) {
      return [];
    }
    const result: string[] = [];
    const array: Object[] = value as Object[];
    for (const element of array) {
      const text: string | null = HttpTtsCatalogParser.primitiveAsString(element);
      if (text !== null && text.trim().length > 0) {
        result.push(text);
      }
    }
    return result;
  }

  /**
   * 取字符串字段。
   * 目录字段在源里也可能被写成对象/数组（用户手误），这里只认字符串，
   * 其它形态当空处理，避免把 {"a":1} 之类塞给下一层解析。
   */
  private static readString(obj: Record<string, Object | null>, name: string): string | null {
    const element: Object | null | undefined = obj[name];
    if (element === null || element === undefined) {
      return null;
    }
    return HttpTtsCatalogParser.primitiveAsString(element);
  }

  /** Gson JsonPrimitive.asString 的等价物；非标量（对象/数组/null）返回 null。 */
  private static primitiveAsString(value: Object | null | undefined): string | null {
    if (value === null || value === undefined) {
      return null;
    }
    if (typeof value === 'string') {
      return value as string;
    }
    if (typeof value === 'number') {
      return String(value as number);
    }
    if (typeof value === 'boolean') {
      return (value as boolean) ? 'true' : 'false';
    }
    return null;
  }

  private static isObject(value: Object | null | undefined): boolean {
    return value !== null && value !== undefined && typeof value === 'object' && !Array.isArray(value);
  }

  private static isArrayValue(value: Object | null | undefined): boolean {
    return value !== null && value !== undefined && Array.isArray(value);
  }

  private static parseJson(text: string): JsonParseResult {
    try {
      const parsed: Object | null = JSON.parse(text) as Object | null;
      return new JsonParseResult(true, parsed);
    } catch (_error) {
      return new JsonParseResult(false, null);
    }
  }
}

class JsonParseResult {
  readonly ok: boolean;
  readonly value: Object | null;

  constructor(ok: boolean, value: Object | null) {
    this.ok = ok;
    this.value = value;
  }
}
