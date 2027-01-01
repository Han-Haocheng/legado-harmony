/**
 * 上游：app/src/main/java/io/legado/app/help/book/BookChapterExtensions.kt（16 行）
 *
 * 视频章节的弹幕，与上游一致挂在 danmaku 变量上：
 * 先取章节变量（内存/DB），再取规则大数据落盘的内容。
 *
 * 平台替换（平台替身，档 4）：上游 `variableMap["danmaku"]` 是 RuleDataInterface 的 Map；
 * 本端 BookChapter 的 variable 是 GSON JSON 串（读走 getVariable 会丢「缺失 vs 空串」），
 * 因此这里解析 variable JSON 区分 null 与空串，保持 `?:` 只对 null 回落 RuleBigDataHelp 的语义。
 */
import { BookChapter } from '../../data/entities/BookChapter';
import { RuleBigDataHelp } from '../RuleBigDataHelp';

/** 读取章节变量 map 里的 key 值（缺失返回 null，空串仍是空串） */
function readVariable(chapter: BookChapter, key: string): string | null {
  const json: string | null = chapter.variable;
  if (json === null || json.length === 0) {
    return null;
  }
  try {
    const parsed: Record<string, string> = JSON.parse(json) as Record<string, string>;
    const keys: string[] = Object.keys(parsed);
    for (let i: number = 0; i < keys.length; i++) {
      if (keys[i] === key) {
        const value: string = parsed[key];
        return typeof value === 'string' ? value : null;
      }
    }
  } catch (err) {
    return null;
  }
  return null;
}

/** 上游 fun BookChapter.getDanmaku(): String? */
export function getDanmaku(bookChapter: BookChapter): string | null {
  const local: string | null = readVariable(bookChapter, 'danmaku');
  if (local !== null) {
    return local;
  }
  return RuleBigDataHelp.getChapterVariable(bookChapter.bookUrl, bookChapter.url, 'danmaku');
}

/** 上游 fun BookChapter.putDanmaku(value: String?) */
export function putDanmaku(bookChapter: BookChapter, value: string | null): void {
  bookChapter.putVariable('danmaku', value);
}
