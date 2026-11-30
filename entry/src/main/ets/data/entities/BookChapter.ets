import { ReplaceRule } from './ReplaceRule';
import { getAbsoluteURL as resolveAbsoluteUrl } from '../../service/source/engine/Utils';
import { ChineseUtils } from '../../utils/ChineseUtils';
import { md5Encode16 } from '../../utils/MD5Utils';
import { isNotBlank, replaceLiteralAll, replaceRegexAll } from '../../utils/RegexDeadlineSequence';

/** 上游 AppPattern.rnRegex = Regex("[\\r\\n]") */
const RN_PATTERN: string = "[\\r\\n]";

/**
 * 上游 AnalyzeUrl.paramPattern = Regex("\\s*,\\s*(?=\\{)")：Url 里 ",{...}" 选项段的起点。
 * 就地声明而不是从 model/analyzeRule/AnalyzeUrl 导入：实体层 -> 规则引擎层会形成循环导入
 * （AnalyzeUrl 的实例面要引用 BookChapter），模块初始化顺序不保证。两处必须同步修改。
 */
const PARAM_PATTERN: RegExp = /\s*,\s*(?=\{)/;

/** Kotlin String.format("%05d") 的补位（负数走 "%05d" 的符号位，与实际章节号无关） */
function pad5(value: number): string {
  const text: string = value.toString();
  if (text.length >= 5) {
    return text;
  }
  return "00000".substring(text.length) + text;
}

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
 * 新增字段只做加法：DB 侧见 data/AppDatabase.ets 的 chapters 建表与 guarded ALTER，
 * data/BookChapterDaoImpl.ets 的列清单同步。
 *
 * 批 4 收敛：本文件合并了原 `service/search/data/entities/BookChapter.ets`（搜索侧切片，
 * 带 getDisplayTitle / getFileName）与 `service/localBook/Models.ets` 的 BookChapter 切片。
 * 主构造参数顺序按上游 data class，全部带默认值，`new BookChapter()` 仍然可用。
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
  /** 变量，上游是 JSON 串（GSON 序列化的 Map<String,String>；存取见 putVariable/getVariable） */
  variable: string | null = null;
  /** 段评图标 */
  reviewImg: string | null = null;
  /** 鸿蒙端 1.0 历史列：正文结束字节偏移（上游用 end） */
  endPos: number = 0;

  /**
   * 主构造参数顺序 = 上游 `data/entities/BookChapter.kt` 的 data class 顺序（18 个），
   * 末尾追加鸿蒙端历史列 `endPos`。全部带默认值，`new BookChapter()` 等价于 Kotlin 的 `BookChapter()`。
   */
  constructor(
    url: string = '',
    title: string = '',
    isVolume: boolean = false,
    tocLevel: number = 0,
    baseUrl: string = '',
    bookUrl: string = '',
    index: number = 0,
    isVip: boolean = false,
    isPay: boolean = false,
    resourceUrl: string | null = null,
    tag: string | null = null,
    wordCount: string | null = null,
    start: number | null = null,
    end: number | null = null,
    startFragmentId: string | null = null,
    endFragmentId: string | null = null,
    variable: string | null = null,
    reviewImg: string | null = null,
    endPos: number = 0,
  ) {
    this.url = url;
    this.title = title;
    this.isVolume = isVolume;
    this.tocLevel = tocLevel;
    this.baseUrl = baseUrl;
    this.bookUrl = bookUrl;
    this.index = index;
    this.isVip = isVip;
    this.isPay = isPay;
    this.resourceUrl = resourceUrl;
    this.tag = tag;
    this.wordCount = wordCount;
    this.start = start;
    this.end = end;
    this.startFragmentId = startFragmentId;
    this.endFragmentId = endFragmentId;
    this.variable = variable;
    this.reviewImg = reviewImg;
    this.endPos = endPos;
  }

  // ---------------- 合并自搜索侧切片（上游 BookChapter.kt 的同名方法） ----------------

  /**
   * 上游 `BookChapter.getDisplayTitle`。与上游的唯一差别：正则超时后「落库禁用规则」的
   * 分支不在实体层（本端规则超时由 utils/RegexDeadlineSequence 的截止时间承担），异常直接抛出。
   */
  getDisplayTitle(
    replaceRules: ReplaceRule[] | null = null,
    useReplace: boolean = true,
    chineseConvert: boolean = true,
    chineseConverterType: number = 0,
  ): string {
    let displayTitle: string = replaceRegexAll(this.title, RN_PATTERN, "");
    if (chineseConvert) {
      if (chineseConverterType === 1) {
        displayTitle = ChineseUtils.t2s(displayTitle);
      } else if (chineseConverterType === 2) {
        displayTitle = ChineseUtils.s2t(displayTitle);
      }
    }
    if (useReplace && replaceRules !== null) {
      for (const item of replaceRules) {
        if (item.pattern.length > 0) {
          const mDisplayTitle: string = item.isRegex
            ? replaceRegexAll(displayTitle, item.pattern, item.replacement)
            : replaceLiteralAll(displayTitle, item.pattern, item.replacement);
          if (isNotBlank(mDisplayTitle)) {
            displayTitle = mDisplayTitle;
          }
        }
      }
    }
    return displayTitle;
  }

  /** 上游 `BookChapter.getFileName(suffix)`：`%05d-md5(title).suffix` */
  getFileName(suffix: string = "nb"): string {
    return pad5(this.index) + "-" + md5Encode16(this.title) + "." + suffix;
  }

  /**
   * 上游 BookChapter.kt:147 fun getAbsoluteURL(): String
   * 用 baseUrl 把相对 url 拼成绝对地址；若 baseUrl 自带 ",{...}" 选项段，把该段原样接在结果后面
   * （上游就是把 baseUrl 的选项段续在绝对 url 尾部，测试源依赖这个形态）。
   */
  getAbsoluteURL(): string {
    const match: RegExpExecArray | null = PARAM_PATTERN.exec(this.baseUrl);
    if (match !== null) {
      const urlNoOption: string = this.baseUrl.substring(0, match.index);
      const urlAbsolute: string = resolveAbsoluteUrl(urlNoOption, this.url);
      return urlAbsolute + this.baseUrl.substring(match.index + match[0].length);
    }
    return resolveAbsoluteUrl(this.baseUrl, this.url);
  }


  /**
   * 写入章节变量，返回语义对齐上游 RuleDataInterface.putVariable：
   * value==null → 删除并返回「key 是否曾存在」；value.length<10000 → 写入并返回 true；
   * 否则 → 删除并返回旧状态。
   *
   * 上游的 variableMap 是 GSON 反序列化的内存 map，每次 put 后回写 GSON JSON；鸿蒙端没有 GSON，
   * 直接对 variable 列做 JSON 对象读写（同样的 {"key":"value"} 形态，缺省返回 "" 而不是 null）。
   * EPUB 目录算法的 nextUrl / epubTocContainer 就是靠它落库的，否则跨资源截取会退化。
   */
  putVariable(key: string, value: string | null): boolean {
    const variables: Map<string, string> = BookChapter.readVariables(this.variable);
    const keyExist: boolean = variables.has(key);
    if (value === null) {
      variables.delete(key);
      this.variable = BookChapter.writeVariables(variables);
      return keyExist;
    }
    if (value.length < 10000) {
      variables.set(key, value);
      this.variable = BookChapter.writeVariables(variables);
      return true;
    }
    variables.delete(key);
    this.variable = BookChapter.writeVariables(variables);
    return keyExist;
  }

  /** 读章节变量，缺省返回 ""（上游 getVariable 语义） */
  getVariable(key: string): string {
    const value: string | undefined = BookChapter.readVariables(this.variable).get(key);
    return value === undefined ? '' : value;
  }

  private static readVariables(json: string | null): Map<string, string> {
    const result: Map<string, string> = new Map<string, string>();
    if (json === null || json.length === 0) {
      return result;
    }
    try {
      const parsed: Record<string, string> = JSON.parse(json) as Record<string, string>;
      const keys: string[] = Object.keys(parsed);
      for (let i: number = 0; i < keys.length; i++) {
        const value: string = parsed[keys[i]];
        if (typeof value === 'string') {
          result.set(keys[i], value);
        }
      }
    } catch (err) {
      return result;
    }
    return result;
  }

  private static writeVariables(variables: Map<string, string>): string {
    const plain: Record<string, string> = {};
    variables.forEach((value: string, key: string): void => {
      plain[key] = value;
    });
    return JSON.stringify(plain);
  }
}
