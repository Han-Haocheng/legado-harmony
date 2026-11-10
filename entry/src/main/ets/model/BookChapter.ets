/**
 * 章节实体，对应上游 `data/entities/BookChapter.kt` 的 18 个主构造参数。
 *
 * 字段名、默认值、可空性与上游逐项一致（顺序也按上游）；末尾 `endPos` 是鸿蒙端 1.0
 * 的历史列，上游没有对应字段（上游用 `end`），保留它是为了让已落库的 TXT 章节偏移
 * 与 service/TxtBookParser.ets 的读取路径不用改：
 *
 *   - TXT 本地书当前把 `url` 写成正文起始字节偏移的字符串、`endPos` 写结束偏移；
 *     上游用的是 `url`（章节地址）+ `start`/`end`（章节起止位置）。
 *   - 因此 `start`/`end` 现在是「上游语义位」，解析器迁到上游模型前不写入；
 *     已落库数据的 `start`/`end` 为 null，读正文仍走 url/endPos。
 *
 * 新增字段只做加法：DB 侧见 data/DbHelper.ets 的 chapters 建表与 guarded ALTER，
 * data/ChapterRepositoryImpl.ets 的列清单同步。
 */
export class BookChapter {
  /** 章节地址；TXT 本地书当前放正文字节起始偏移（见文件头说明） */
  url: string = '';
  title: string = '';
  /** 是否是卷名，上游 BookHelp.hasContent 一类逻辑用它判断卷 */
  isVolume: boolean = false;
  /** 目录层级，0 为顶层 */
  tocLevel: number = 0;
  /** 用来拼接相对 url */
  baseUrl: string = '';
  bookUrl: string = '';
  /** 章节序号，从 0 开始 */
  index: number = 0;
  /** 是否 VIP */
  isVip: boolean = false;
  /** 是否已购买 */
  isPay: boolean = false;
  /** 音频真实 URL */
  resourceUrl: string | null = null;
  /** 更新时间或其他章节附加信息 */
  tag: string | null = null;
  /** 本章节字数 */
  wordCount: string | null = null;
  /** 章节起始位置（上游语义；本地 TXT 目前仍用 url/endPos，见文件头） */
  start: number | null = null;
  /** 章节终止位置 */
  end: number | null = null;
  /** EPUB 书籍当前章节的 fragmentId */
  startFragmentId: string | null = null;
  /** EPUB 书籍下一章节的 fragmentId */
  endFragmentId: string | null = null;
  /** 变量，上游是 JSON 串 */
  variable: string | null = null;
  /** 段评图标 */
  reviewImg: string | null = null;
  /** 鸿蒙端 1.0 历史列：正文结束字节偏移（上游用 end） */
  endPos: number = 0;
}
