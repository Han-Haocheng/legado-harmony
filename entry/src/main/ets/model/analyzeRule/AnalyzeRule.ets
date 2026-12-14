/**
 * AnalyzeRule —— 上游 model/analyzeRule/AnalyzeRule.kt（982 行）的声明式子集，逐方法对应。
 * 平台边界与 Kotlin 参考实现（.refs/source-l1a/src/.../AnalyzeRule.kt）一致：
 * WebJs / XPath 模式显式抛 UnsupportedRuleModeException，不静默返回空串；
 * `@js:` / `<js>` 自 L2 起交给 service/jsengine 的 QuickJS 求值（纯 JS，宿主对象待 L3）。
 */
import { AnalyzeByJSoup } from './AnalyzeByJSoup';
import { AnalyzeByJSonPath } from './AnalyzeByJSonPath';
import { AnalyzeByRegex } from './AnalyzeByRegex';
import { getAbsoluteURL, isJsonText, splitNotBlank, unescapeHtml4 } from '../../service/source/engine/Utils';
import { JsRuleEval } from '../../service/jsengine/JsRuleEval';
import { SourceScopeEvaluator } from '../../service/jsengine/SourceScopeEvaluator';
import { evalBindingsJson } from '../../service/jsengine/SourceScopeBindings';
import { elementsOuterHtml, isElement, outerHtmlOf } from '../../lib/jsoup/Dom';
import { DomNode } from '../../lib/jsoup/lib/DomBridge';
import { BookChapter } from '../../data/entities/BookChapter';
import { Book } from '../../data/entities/Book';
import { BookSource } from '../../data/entities/BookSource';

export class UnsupportedRuleModeException extends Error {
  readonly mode: string;
  readonly rule: string;
  constructor(mode: string, rule: string) {
    super('rule mode ' + mode + ' is not supported in L1a: ' + rule.substring(0, 120));
    this.name = 'UnsupportedRuleModeException';
    this.mode = mode;
    this.rule = rule;
  }
}

export class RuleData {
  variableMap: Map<string, string> = new Map<string, string>();

  putBigVariable(key: string, value: string | null): void {
    if (value === null) this.variableMap.delete(key);
    else this.variableMap.set(key, value);
  }

  getBigVariable(key: string): string | null {
    return null;
  }

  putVariable(key: string, value: string | null): boolean {
    const keyExist = this.variableMap.has(key);
    if (value === null) {
      this.variableMap.delete(key);
      this.putBigVariable(key, null);
      return keyExist;
    }
    if (value.length < 10000) {
      this.putBigVariable(key, null);
      this.variableMap.set(key, value);
      return true;
    }
    this.variableMap.delete(key);
    this.putBigVariable(key, value);
    return keyExist;
  }

  getVariable(key: string): string {
    const v = this.variableMap.get(key);
    if (v !== undefined) return v;
    const big = this.getBigVariable(key);
    return big === null ? '' : big;
  }

  getVariableJson(): string | null {
    if (this.variableMap.size === 0) return null;
    const obj: Record<string, string> = {};
    this.variableMap.forEach((value: string, key: string) => {
      obj[key] = value;
    });
    return JSON.stringify(obj);
  }
}

export class Mode {
  static readonly XPath: string = 'XPath';
  static readonly Json: string = 'Json';
  static readonly Default: string = 'Default';
  static readonly Js: string = 'Js';
  static readonly Regex: string = 'Regex';
  static readonly WebJs: string = 'WebJs';
}

/** @get:/{{}} 片段：ArkTS 不能用无类型对象字面量，用具名小类承载 text / token 二选一 */
class RulePart {
  readonly text: string | null;
  readonly token: string | null;

  constructor(text: string | null, token: string | null) {
    this.text = text;
    this.token = token;
  }
}

/**
 * 平台边界：ArkTS 没有 Web 的 URL 全局对象，用 RFC 3986 的绝对 URI 形式代替 Kotlin 的 new URL(url) 判定：
 * 必须有 scheme；http/https/ftp/ws/wss 这类分层 scheme 还要求非空 authority。
 */
function isAbsoluteUrl(url: string): boolean {
  const m = /^([a-zA-Z][a-zA-Z0-9+.\-]*):(\/\/([^/?#\s]*))?([^?#\s]*)(\?[^#\s]*)?(#\S*)?$/.exec(url);
  if (m === null) return false;
  const scheme = m[1].toLowerCase();
  const hierarchical = scheme === 'http' || scheme === 'https' || scheme === 'ftp' ||
    scheme === 'ws' || scheme === 'wss';
  if (!hierarchical) return true;
  const authority = m[3];
  return authority !== undefined && authority.length > 0;
}

const PUT_PATTERN: RegExp = /@put:(\{[^}]+?\})/gi;
const EVAL_PATTERN: RegExp = /@get:\{[^}]+?\}|\{\{[\w\W]*?\}\}/gi;
const REGEX_PATTERN: RegExp = /\$\d{1,2}/g;
const JS_PATTERN: RegExp = /<js>([\w\W]*?)<\/js>|@js:([\w\W]*)/gi;
const WEBJS_PATTERN: RegExp = /@webjs:([\w\W]{5,})/gi;

export class AnalyzeRule {
  private ruleData: RuleData | null = null;
  /** 上游 AnalyzeRule 构造第二参 source: BaseSource?（evalJS 的 source 上下文，#276 起可携带） */
  private source: BookSource | null = null;
  /** 上游 private val book get() = ruleData as? BaseBook 的本端承载位（book 实体独立持有） */
  private book: Book | null = null;
  private content: Object | null = null;
  private baseUrl: string | null = null;
  private redirectUrl: string | null = null;
  private isJSON: boolean = false;
  private isRegex: boolean = false;
  private analyzeByJSoupCache: AnalyzeByJSoup | null = null;
  private analyzeByJsonPathCache: AnalyzeByJSonPath | null = null;
  private stringRuleCache: Map<string, SourceRule[]> = new Map<string, SourceRule[]>();
  private regexCache: Map<string, string | null> = new Map<string, string | null>();
  private loggedNonStandardJSON: boolean = false;
  readonly notes: string[] = [];
  /** 上游 private var chapter: BookChapter?（JS 作用域里的 chapter 绑定 + 目录规则求值上下文） */
  private chapter: BookChapter | null = null;
  /** 上游 private var nextChapterUrl: String?（JS 作用域里的 nextChapterUrl 绑定） */
  private nextChapterUrl: string | null = null;

  constructor(ruleData: RuleData | null = null) {
    this.ruleData = ruleData;
  }

  /** 上游 AnalyzeRule(ruleData, source, preUpdateJs, isFromBookInfo) 第二/三参的对应槽位（#276）。 */
  static withSource(ruleData: RuleData | null, source: BookSource | null, book: Book | null): AnalyzeRule {
    const analyzer = new AnalyzeRule(ruleData);
    analyzer.source = source;
    analyzer.book = book;
    return analyzer;
  }

  getSource(): BookSource | null {
    return this.source;
  }

  getBook(): Book | null {
    return this.book;
  }

  /**
   * 上游 fun evalJS(jsStr, result)（AnalyzeRule.kt:832-860）的宿主面（#276 已接线）：
   * bindings：java/cookie/cache（prelude 宿主对象）+ baseUrl + result + source 上下文
   * （sourceCtxJson：name/sourceUrl/variable，prelude source 对象读）。
   * 未绑定（显式缺口，known-deviations）：chapter/book 实体引用、src/title/nextChapterUrl、
   * rssArticle、fromBookInfo —— 规则里访问会得到 undefined/null，与上游实体为空的失败形态一致。
   */
  evalJS(jsStr: string, result: Object | null = null): Object | null {
    return SourceScopeEvaluator.evalSourceJs(
      this.source === null ? null : this.source.jsLib,
      this.baseUrl === null ? '' : this.baseUrl,
      null, jsStr,
      evalBindingsJson(
        this.source === null ? '' : this.source.bookSourceName,
        this.source === null ? '' : this.source.bookSourceUrl,
        this.source === null ? '' : this.source.getVariable(),
        null, null, result));
  }

  /** 上游 makeUpRule 里 jsEval 的字符串化：整值 number 按 %.0f（Locale.ROOT），其余 String()。 */
  static inlineJsStrOf(value: Object): string {
    if (typeof value === 'number' && Number.isFinite(value) && value % 1 === 0) {
      return String(Math.trunc(value));
    }
    return String(value);
  }

  setRuleData(ruleData: RuleData | null): AnalyzeRule {
    this.ruleData = ruleData;
    return this;
  }

  /** 上游 fun AnalyzeRule.setChapter(chapter: BookChapter?): AnalyzeRule（AnalyzeRule.kt:975） */
  setChapter(chapter: BookChapter | null): AnalyzeRule {
    this.chapter = chapter;
    return this;
  }

  /** 上游 fun AnalyzeRule.setNextChapterUrl(nextChapterUrl: String?): AnalyzeRule（AnalyzeRule.kt:970） */
  setNextChapterUrl(nextChapterUrl: string | null): AnalyzeRule {
    this.nextChapterUrl = nextChapterUrl;
    return this;
  }

  /**
   * Kotlin 里 result.toString()：Element 走 jsoup 的 Element.outerHtml()，
   * Elements（数组）走 jsoup 的 Elements.outerHtml()（逐元素 outerHtml 用 "\n" 连接），其余走 toString。
   * getElement() 的 html 分支返回的是 Elements，漏掉数组分支就会得到 "[object Object]"。
   */
  private static toStr(value: Object | null): string {
    if (isElement(value)) return outerHtmlOf(value as DomNode);
    if (Array.isArray(value)) return elementsOuterHtml(value as DomNode[]);
    return String(value);
  }

  setRuleName(_name: string): void {
    // 平台边界：上游用于日志标签，L1a 无日志宿主
  }

  setContent(content: Object, baseUrl: string | null = null): AnalyzeRule {
    if (content === null || content === undefined) throw new Error('内容不可空（Content cannot be null）');
    this.content = content;
    // 上游：content is Node -> false；否则 content.toString().isJson()。
    // Elements 的 toString() 是 outerHtml()，因此这里必须用同一个字符串化口径。
    this.isJSON = isElement(content) ? false : isJsonText(AnalyzeRule.toStr(content));
    this.setBaseUrl(baseUrl);
    this.analyzeByJSoupCache = null;
    this.analyzeByJsonPathCache = null;
    return this;
  }

  setBaseUrl(baseUrl: string | null): AnalyzeRule {
    if (baseUrl !== null && baseUrl !== undefined) this.baseUrl = baseUrl;
    return this;
  }

  setRedirectUrl(url: string): string | null {
    if (/^data:.*?;base64,/.test(url)) return this.redirectUrl;
    // 只做合法性校验，取值时用原始字符串拼接（与上游 URL 解析结果等价）；
    // 平台边界：ArkTS 没有 URL 全局对象，用 isAbsoluteUrl 代替 new URL(url) 的抛出判定。
    if (isAbsoluteUrl(url)) {
      this.redirectUrl = url;
    } else {
      this.notes.push('URL(' + url + ') error');
    }
    return this.redirectUrl;
  }

  isJSONContent(): boolean {
    return this.isJSON;
  }

  isRegexMode(): boolean {
    return this.isRegex;
  }

  private getAnalyzeByJSoup(o: Object): AnalyzeByJSoup {
    if (o !== this.content) return new AnalyzeByJSoup(o);
    const content = this.content;
    if (content === null || content === undefined) return new AnalyzeByJSoup(o);
    if (this.analyzeByJSoupCache === null) this.analyzeByJSoupCache = new AnalyzeByJSoup(content);
    return this.analyzeByJSoupCache;
  }

  private getAnalyzeByJsonPath(o: Object): AnalyzeByJSonPath {
    if (o !== this.content) return new AnalyzeByJSonPath(o);
    const content = this.content;
    if (content === null || content === undefined) return new AnalyzeByJSonPath(o);
    if (this.analyzeByJsonPathCache === null) this.analyzeByJsonPathCache = new AnalyzeByJSonPath(content);
    return this.analyzeByJsonPathCache;
  }

  getStringList(rule: string | null, mContent: Object | null = null, isUrl: boolean = false): string[] | null {
    if (rule === null || rule === undefined || rule.length === 0) return null;
    return this.getStringListOf(this.splitSourceRuleCacheString(rule), mContent, isUrl);
  }

  getStringListOf(ruleList: SourceRule[], mContent: Object | null = null, isUrl: boolean = false): string[] | null {
    let result: Object | null = null;
    const content = mContent !== null && mContent !== undefined ? mContent : this.content;
    if (content !== null && content !== undefined && ruleList.length > 0) {
      result = content;
      for (const sourceRule of ruleList) {
        this.putRuleMap(sourceRule.putMap);
        sourceRule.makeUpRule(result);
        if (result === null || result === undefined) continue;
        const rule = sourceRule.rule;
        if (rule.length > 0) {
          if (sourceRule.mode === Mode.WebJs) throw new UnsupportedRuleModeException(sourceRule.mode, rule);
          if (sourceRule.mode === Mode.Js) result = JsRuleEval.evalJs(rule, result, this.baseUrl, this.content);
          else if (sourceRule.mode === Mode.Json) result = this.getAnalyzeByJsonPath(result).getStringList(rule);
          else if (sourceRule.mode === Mode.XPath) throw new UnsupportedRuleModeException(sourceRule.mode, rule);
          else if (sourceRule.mode === Mode.Default) result = this.getAnalyzeByJSoup(result).getStringList(rule);
          else result = rule;
        }
        if (sourceRule.replaceRegex.length > 0 && Array.isArray(result)) {
          const newList: string[] = [];
          const items: Object[] = result as Object[];
          for (const item of items) newList.push(this.replaceRegex(AnalyzeRule.toStr(item), sourceRule));
          result = newList;
        } else if (sourceRule.replaceRegex.length > 0) {
          result = this.replaceRegex(AnalyzeRule.toStr(result), sourceRule);
        }
      }
    }
    if (result === null || result === undefined) return null;
    if (typeof result === 'string') result = result.split('\n');
    if (isUrl) {
      const urlList: string[] = [];
      if (Array.isArray(result)) {
        const items: Object[] = result as Object[];
        for (const url of items) {
          const absoluteURL = getAbsoluteURL(this.redirectUrl, String(url));
          if (absoluteURL.length > 0 && urlList.indexOf(absoluteURL) < 0) urlList.push(absoluteURL);
        }
      }
      return urlList;
    }
    return result as string[];
  }

  getString(ruleStr: string | null, mContent: Object | null = null, isUrl: boolean = false): string {
    if (ruleStr === null || ruleStr === undefined || ruleStr.length === 0) return '';
    return this.getStringOf(this.splitSourceRuleCacheString(ruleStr), mContent, isUrl, true);
  }

  getStringUnescaped(ruleStr: string | null, unescape: boolean): string {
    if (ruleStr === null || ruleStr === undefined || ruleStr.length === 0) return '';
    return this.getStringOf(this.splitSourceRuleCacheString(ruleStr), null, false, unescape);
  }

  getStringOf(ruleList: SourceRule[], mContent: Object | null = null, isUrl: boolean = false, unescape: boolean = true): string {
    let result: Object | null = null;
    const content = mContent !== null && mContent !== undefined ? mContent : this.content;
    if (content !== null && content !== undefined && ruleList.length > 0) {
      result = content;
      for (const sourceRule of ruleList) {
        this.putRuleMap(sourceRule.putMap);
        sourceRule.makeUpRule(result);
        if (result === null || result === undefined) continue;
        const rule = sourceRule.rule;
        if (rule.trim().length > 0 || sourceRule.replaceRegex.length === 0) {
          if (sourceRule.mode === Mode.WebJs) throw new UnsupportedRuleModeException(sourceRule.mode, rule);
          if (sourceRule.mode === Mode.Js) result = JsRuleEval.evalJs(rule, result, this.baseUrl, this.content);
          else if (sourceRule.mode === Mode.Json) result = this.getAnalyzeByJsonPath(result).getString(rule);
          else if (sourceRule.mode === Mode.XPath) throw new UnsupportedRuleModeException(sourceRule.mode, rule);
          else if (sourceRule.mode === Mode.Default) {
            result = isUrl ? this.getAnalyzeByJSoup(result).getString0(rule) : this.getAnalyzeByJSoup(result).getString(rule);
          } else result = rule;
        }
        if (result !== null && result !== undefined && sourceRule.replaceRegex.length > 0) {
          result = this.replaceRegex(AnalyzeRule.toStr(result), sourceRule);
        }
      }
    }
    if (result === null || result === undefined) result = '';
    const resultStr = AnalyzeRule.toStr(result);
    const str = unescape && resultStr.indexOf('&') > -1 ? unescapeHtml4(resultStr) : resultStr;
    if (isUrl) {
      return str.trim().length === 0 ? (this.baseUrl === null ? '' : this.baseUrl) : getAbsoluteURL(this.redirectUrl, str);
    }
    return str;
  }

  getElement(ruleStr: string): Object | null {
    if (ruleStr === null || ruleStr === undefined || ruleStr.length === 0) return null;
    let result: Object | null = null;
    const content = this.content;
    const ruleList = this.splitSourceRule(ruleStr, true);
    if (content !== null && ruleList.length > 0) {
      result = content;
      for (const sourceRule of ruleList) {
        this.putRuleMap(sourceRule.putMap);
        sourceRule.makeUpRule(result);
        if (result === null || result === undefined) continue;
        const rule = sourceRule.rule;
        if (sourceRule.mode === Mode.Regex) {
          result = AnalyzeByRegex.getElement(AnalyzeRule.toStr(result), splitNotBlank(rule, '&&'), 0);
        } else if (sourceRule.mode === Mode.WebJs) {
          throw new UnsupportedRuleModeException(sourceRule.mode, rule);
        } else if (sourceRule.mode === Mode.Js) {
          result = JsRuleEval.evalJs(rule, result, this.baseUrl, this.content);
        } else if (sourceRule.mode === Mode.Json) {
          result = this.getAnalyzeByJsonPath(result).getObject(rule);
        } else if (sourceRule.mode === Mode.XPath) {
          throw new UnsupportedRuleModeException(sourceRule.mode, rule);
        } else {
          result = this.getAnalyzeByJSoup(result).getElements(rule);
        }
        if (sourceRule.replaceRegex.length > 0) {
          result = this.replaceRegex(AnalyzeRule.toStr(result), sourceRule);
        }
      }
    }
    return result;
  }

  getElements(ruleStr: string): Object[] {
    let result: Object | null = null;
    const content = this.content;
    const ruleList = this.splitSourceRule(ruleStr, true);
    if (content !== null && ruleList.length > 0) {
      result = content;
      for (const sourceRule of ruleList) {
        this.putRuleMap(sourceRule.putMap);
        if (result === null || result === undefined) continue;
        const rule = sourceRule.rule;
        if (sourceRule.mode === Mode.Regex) {
          result = AnalyzeByRegex.getElements(AnalyzeRule.toStr(result), splitNotBlank(rule, '&&'), 0);
        } else if (sourceRule.mode === Mode.WebJs) {
          throw new UnsupportedRuleModeException(sourceRule.mode, rule);
        } else if (sourceRule.mode === Mode.Js) {
          result = JsRuleEval.evalJs(rule, result, this.baseUrl, this.content);
        } else if (sourceRule.mode === Mode.Json) {
          result = this.getAnalyzeByJsonPath(result).getList(rule);
        } else if (sourceRule.mode === Mode.XPath) {
          throw new UnsupportedRuleModeException(sourceRule.mode, rule);
        } else {
          result = this.getAnalyzeByJSoup(result).getElements(rule);
        }
      }
    }
    if (result === null || result === undefined) return [];
    return result as Object[];
  }

  private putRuleMap(map: Map<string, string>): void {
    if (map.size === 0) return;
    map.forEach((value: string, key: string) => {
      this.put(key, this.getString(value));
    });
  }

  putRuleSplit(ruleStr: string, putMap: Map<string, string>): string {
    let vRuleStr = ruleStr;
    const pattern = new RegExp(PUT_PATTERN.source, 'gi');
    let m: RegExpExecArray | null;
    while ((m = pattern.exec(vRuleStr)) !== null) {
      vRuleStr = vRuleStr.split(m[0]).join('');
      const putJsonStr = m[1];
      let parsed: Record<string, Object> | null = null;
      try {
        parsed = JSON.parse(putJsonStr) as Record<string, Object>;
      } catch (e) {
        parsed = null;
      }
      if (parsed !== null && typeof parsed === 'object') {
        for (const key of Object.keys(parsed)) putMap.set(key, String(parsed[key]));
        continue;
      }
      try {
        parsed = JSON.parse(putJsonStr.replace(/([{,]\s*)([A-Za-z_][A-Za-z0-9_]*)\s*:/g, '$1"$2":')) as Record<string, Object>;
      } catch (e) {
        parsed = null;
      }
      if (parsed !== null && typeof parsed === 'object') {
        if (!this.loggedNonStandardJSON) {
          this.notes.push('≡@put 规则 JSON 格式不规范，请改为规范格式');
          this.loggedNonStandardJSON = true;
        }
        for (const key of Object.keys(parsed)) putMap.set(key, String(parsed[key]));
      }
      pattern.lastIndex = m.index + m[0].length;
    }
    return vRuleStr;
  }

  private compileRegexCache(pattern: string): string | null {
    const cached = this.regexCache.get(pattern);
    if (cached !== undefined) return cached;
    let value: string | null = pattern;
    try {
      new RegExp(pattern);
    } catch (e) {
      value = null;
    }
    if (this.regexCache.size < 16) this.regexCache.set(pattern, value);
    return value;
  }

  private replaceRegex(result: string, rule: SourceRule): string {
    if (rule.replaceRegex.length === 0) return result;
    const pattern = this.compileRegexCache(rule.replaceRegex);
    const replacement = rule.replacement;
    if (rule.replaceFirst) {
      if (pattern !== null) {
        try {
          const m = new RegExp(pattern).exec(result);
          if (m !== null) return m[0].replace(new RegExp(pattern), replacement);
          return '';
        } catch (e) {
          return replacement;
        }
      }
      return replacement;
    }
    if (pattern !== null) {
      try {
        return result.replace(new RegExp(pattern, 'g'), replacement);
      } catch (e) {
        return result.split(rule.replaceRegex).join(replacement);
      }
    }
    return result.split(rule.replaceRegex).join(replacement);
  }

  private splitSourceRuleCacheString(ruleStr: string | null): SourceRule[] {
    if (ruleStr === null || ruleStr === undefined || ruleStr.length === 0) return [];
    const cached = this.stringRuleCache.get(ruleStr);
    if (cached !== undefined) return cached;
    const parsed = this.splitSourceRule(ruleStr, false);
    this.stringRuleCache.set(ruleStr, parsed);
    return parsed;
  }

  splitSourceRule(ruleStr: string | null, allInOne: boolean = false): SourceRule[] {
    if (ruleStr === null || ruleStr === undefined || ruleStr.length === 0) return [];
    const ruleList: SourceRule[] = [];
    let mMode: string = Mode.Default;
    let start = 0;
    if (allInOne && ruleStr.startsWith(':')) {
      mMode = Mode.Regex;
      this.isRegex = true;
      start = 1;
    } else if (this.isRegex) {
      mMode = Mode.Regex;
    }
    let tmp: string;
    const jsPattern = new RegExp(JS_PATTERN.source, 'gi');
    let jsMatch: RegExpExecArray | null;
    while ((jsMatch = jsPattern.exec(ruleStr)) !== null) {
      if (jsMatch.index > start) {
        tmp = ruleStr.substring(start, jsMatch.index).trim();
        if (tmp.length > 0) ruleList.push(new SourceRule(this, tmp, mMode));
      }
      const g2 = jsMatch[2] === undefined ? '' : jsMatch[2];
      const g1 = jsMatch[1] === undefined ? '' : jsMatch[1];
      ruleList.push(new SourceRule(this, g2.length > 0 ? g2 : g1, Mode.Js));
      start = jsMatch.index + jsMatch[0].length;
      if (jsMatch[0].length === 0) jsPattern.lastIndex++;
    }
    const webPattern = new RegExp(WEBJS_PATTERN.source, 'gi');
    let webMatch: RegExpExecArray | null;
    while ((webMatch = webPattern.exec(ruleStr)) !== null) {
      if (webMatch.index > start) {
        tmp = ruleStr.substring(start, webMatch.index).trim();
        if (tmp.length > 0) ruleList.push(new SourceRule(this, tmp, mMode));
      }
      ruleList.push(new SourceRule(this, webMatch[1] === undefined ? '' : webMatch[1], Mode.WebJs));
      start = webMatch.index + webMatch[0].length;
      if (webMatch[0].length === 0) webPattern.lastIndex++;
    }
    if (ruleStr.length > start) {
      tmp = ruleStr.substring(start).trim();
      if (tmp.length > 0) ruleList.push(new SourceRule(this, tmp, mMode));
    }
    return ruleList;
  }

  getOrCreateSingleSourceRule(rule: string): SourceRule[] {
    const cached = this.stringRuleCache.get(rule);
    if (cached !== undefined) return cached;
    const created = [new SourceRule(this, rule, Mode.Default)];
    if (this.stringRuleCache.size < 16) this.stringRuleCache.set(rule, created);
    return created;
  }

  put(key: string, value: string): string {
    if (this.ruleData !== null) this.ruleData.putVariable(key, value);
    return value;
  }

  get(key: string): string {
    if (this.ruleData === null) return '';
    const v = this.ruleData.getVariable(key);
    return v.length > 0 ? v : '';
  }
}

export class SourceRule {
  mode: string;
  rule: string = '';
  replaceRegex: string = '';
  replacement: string = '';
  replaceFirst: boolean = false;
  readonly putMap: Map<string, string> = new Map<string, string>();
  private ruleParam: string[] = [];
  private ruleType: number[] = [];
  private parent: AnalyzeRule;
  private static readonly GET_RULE_TYPE = -2;
  private static readonly JS_RULE_TYPE = -1;
  private static readonly DEFAULT_RULE_TYPE = 0;

  constructor(parent: AnalyzeRule, ruleStr: string, mode: string = Mode.Default) {
    this.parent = parent;
    this.mode = mode;
    let rule: string;
    if (mode === Mode.Js || mode === Mode.Regex) {
      rule = ruleStr;
    } else if (ruleStr.toLowerCase().startsWith('@css:')) {
      this.mode = Mode.Default;
      rule = ruleStr;
    } else if (ruleStr.startsWith('@@')) {
      this.mode = Mode.Default;
      rule = ruleStr.substring(2);
    } else if (ruleStr.toLowerCase().startsWith('@xpath:')) {
      this.mode = Mode.XPath;
      rule = ruleStr.substring(7);
    } else if (ruleStr.toLowerCase().startsWith('@json:')) {
      this.mode = Mode.Json;
      rule = ruleStr.substring(6);
    } else if (parent.isJSONContent() || ruleStr.startsWith('$.') || ruleStr.startsWith('$[')) {
      this.mode = Mode.Json;
      rule = ruleStr;
    } else if (ruleStr.startsWith('/')) {
      this.mode = Mode.XPath;
      rule = ruleStr;
    } else {
      rule = ruleStr;
    }
    rule = parent.putRuleSplit(rule, this.putMap);

    let start = 0;
    let tmp: string;
    const firstMatch = new RegExp(EVAL_PATTERN.source, 'i').exec(rule);
    if (firstMatch !== null) {
      tmp = rule.substring(start, firstMatch.index);
      if (this.mode !== Mode.Js && this.mode !== Mode.Regex &&
          (firstMatch.index === 0 || tmp.indexOf('##') < 0)) {
        this.mode = Mode.Regex;
      }
    }
    const evalPattern = new RegExp(EVAL_PATTERN.source, 'gi');
    let evalMatch: RegExpExecArray | null;
    const parts: RulePart[] = [];
    while ((evalMatch = evalPattern.exec(rule)) !== null) {
      if (evalMatch.index > start) {
        parts.push(new RulePart(rule.substring(start, evalMatch.index), null));
      }
      parts.push(new RulePart(null, evalMatch[0]));
      start = evalMatch.index + evalMatch[0].length;
      if (evalMatch[0].length === 0) evalPattern.lastIndex++;
    }
    if (rule.length > start) parts.push(new RulePart(rule.substring(start), null));
    for (const part of parts) {
      const partText = part.text;
      if (partText !== null) {
        this.splitRegex(partText);
      } else {
        const token: string = part.token === null ? '' : part.token;
        if (token.toLowerCase().startsWith('@get:')) {
          this.ruleType.push(SourceRule.GET_RULE_TYPE);
          this.ruleParam.push(token.substring(6, token.length - 1));
        } else if (token.startsWith('{{')) {
          this.ruleType.push(SourceRule.JS_RULE_TYPE);
          this.ruleParam.push(token.substring(2, token.length - 2));
        } else {
          this.splitRegex(token);
        }
      }
    }
    this.rule = rule;
  }

  private splitRegex(ruleStr: string): void {
    let start = 0;
    let tmp: string;
    const ruleStrArray = ruleStr.split('##');
    const head = ruleStrArray[0];
    if (head.search(new RegExp(REGEX_PATTERN.source)) >= 0) {
      if (this.mode !== Mode.Js && this.mode !== Mode.Regex) this.mode = Mode.Regex;
    }
    const pattern = new RegExp(REGEX_PATTERN.source, 'g');
    let m: RegExpExecArray | null;
    while ((m = pattern.exec(head)) !== null) {
      if (m.index > start) {
        tmp = ruleStr.substring(start, m.index);
        this.ruleType.push(SourceRule.DEFAULT_RULE_TYPE);
        this.ruleParam.push(tmp);
      }
      tmp = m[0];
      this.ruleType.push(parseInt(tmp.substring(1), 10));
      this.ruleParam.push(tmp);
      start = m.index + m[0].length;
      if (m[0].length === 0) pattern.lastIndex++;
    }
    if (ruleStr.length > start) {
      tmp = ruleStr.substring(start);
      this.ruleType.push(SourceRule.DEFAULT_RULE_TYPE);
      this.ruleParam.push(tmp);
    }
  }

  makeUpRule(result: Object | null): void {
    let infoVal = '';
    if (this.ruleParam.length > 0) {
      let index = this.ruleParam.length;
      while (index-- > 0) {
        const regType = this.ruleType[index];
        if (regType > SourceRule.DEFAULT_RULE_TYPE) {
          if (Array.isArray(result)) {
            const arr: Object[] = result as Object[];
            if (arr.length > regType) {
              const v = arr[regType];
              if (v !== null && v !== undefined) infoVal = String(v) + infoVal;
            }
          } else {
            infoVal = this.ruleParam[index] + infoVal;
          }
        } else if (regType === SourceRule.JS_RULE_TYPE) {
          if (SourceRule.isRule(this.ruleParam[index])) {
            const ruleList = this.parent.getOrCreateSingleSourceRule(this.ruleParam[index]);
            infoVal = this.parent.getStringOf(ruleList) + infoVal;
          } else {
            // 上游 AnalyzeRule.kt:745-759：evalJS(param, result)；null → 不插入；
            // String 原样；整值 number 按 %.0f；其余 toString（#276 起真实求值）。
            const evaluated: Object | null = this.parent.evalJS(this.ruleParam[index], result);
            if (evaluated !== null && evaluated !== undefined) {
              infoVal = AnalyzeRule.inlineJsStrOf(evaluated) + infoVal;
            }
          }
        } else if (regType === SourceRule.GET_RULE_TYPE) {
          infoVal = this.parent.get(this.ruleParam[index]) + infoVal;
        } else {
          infoVal = this.ruleParam[index] + infoVal;
        }
      }
      this.rule = infoVal;
    }
    const ruleStrS = this.rule.split('##');
    this.rule = ruleStrS[0].trim();
    if (ruleStrS.length > 1) this.replaceRegex = ruleStrS[1];
    if (ruleStrS.length > 2) this.replacement = ruleStrS[2];
    if (ruleStrS.length > 3) this.replaceFirst = true;
  }

  private static isRule(ruleStr: string): boolean {
    return ruleStr.startsWith('@') || ruleStr.startsWith('$.') || ruleStr.startsWith('$[') ||
      ruleStr.startsWith('//');
  }

  getParamSize(): number {
    return this.ruleParam.length;
  }
}
