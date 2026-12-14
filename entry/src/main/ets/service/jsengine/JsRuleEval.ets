/**
 * L2：AnalyzeRule 的 `@js:` / `<js>` 求值门面。
 *
 * 上游对应 AnalyzeRule.evalJS(jsStr, result)：用 Rhino 在一个持久 scope 里跑规则脚本，
 * bindings 里有 java/cookie/cache/source/book/result/baseUrl/chapter/title/src/
 * nextChapterUrl/rssArticle/fromBookInfo。
 *
 * L2 的边界（#276 起宿主面部分接线）：
 *  1. 宿主对象：java.ajax/connect/get/post/head、cache.*、cookie.getCookie/getKey/getCookieMap、
 *     source.getVariable/getTag 已走宿主桥；java.getString 系（嵌套规则求值，主线程阻塞无法应答
 *     宿主回调）、加密族、Packages 仍抛 JsL3UnsupportedError（消息以 "L3 未实现" 开头，
 *     规则作者能看懂，上层也能统计）。
 *  2. book / chapter 实体位以 null 注入：`book.bookUrl` 会抛 TypeError，
 *     和上游"实体为空"时的失败方式一致。source 走 prelude 宿主对象（上下文经
 *     bindings 的 sourceCtx 注入；未注入时 getVariable/getTag 返回空串）。`src` 已由
 *     JsBindings.src 注入（content 的 outerHtml）。
 *  3. result 是 DOM Element/Elements 时取它的 outerHtml 字符串（上游把 Rhino 的
 *     NativeObject 交给 JS，L2 没有宿主对象，只能用字符串形态）。
 */
import { isElement, outerHtmlOf, elementsOuterHtml } from '../../lib/jsoup/Dom';
import { DomNode } from '../../lib/jsoup/lib/DomBridge';
import { JsEngineClient } from './JsEngineClient';
import { JsWorkerReply, JsRuntimeOptions, JS_DEFAULT_TIMEOUT_MS, JS_L3_PRELUDE } from './JsEngineProtocol';
import { JsEvalError, JsTimeoutError, JsL3UnsupportedError } from './JsEngineError';

/** 注入给规则 JS 的变量，字段名必须和上游 bindings 一致。 */
class JsBindings {
  result: Object | null = null;
  baseUrl: string = '';
  src: string = '';
  book: Object | null = null;
  source: Object | null = null;
  chapter: Object | null = null;
  title: string = '';
  nextChapterUrl: string = '';
  fromBookInfo: boolean = false;
}

const L3_PREFIX: string = 'L3 未实现';

export class JsRuleEval {
  private static timeoutMs: number = JS_DEFAULT_TIMEOUT_MS;
  private static evalCount: number = 0;
  private static errorCount: number = 0;
  private static l3Count: number = 0;
  private static timeoutCount: number = 0;
  private static lastElapsedMs: number = 0;

  /** 规则 JS 超时（毫秒）。上层可整体调小/调大。 */
  static setTimeoutMs(ms: number): void {
    JsRuleEval.timeoutMs = ms > 0 ? ms : JS_DEFAULT_TIMEOUT_MS;
  }

  static getTimeoutMs(): number {
    return JsRuleEval.timeoutMs;
  }

  /** 运行统计：自检与真机验证用。 */
  static statsJson(): string {
    return '{"evals":' + JsRuleEval.evalCount + ',"errors":' + JsRuleEval.errorCount +
      ',"l3":' + JsRuleEval.l3Count + ',"timeouts":' + JsRuleEval.timeoutCount +
      ',"lastElapsedMs":' + JsRuleEval.lastElapsedMs + '}';
  }

  static resetStats(): void {
    JsRuleEval.evalCount = 0;
    JsRuleEval.errorCount = 0;
    JsRuleEval.l3Count = 0;
    JsRuleEval.timeoutCount = 0;
    JsRuleEval.lastElapsedMs = 0;
  }

  /**
   * 求值一条 JS 规则，返回 JS 结果在 ArkTS 侧的等价物。
   * 语义对齐上游 evalJS + AnalyzeRule.toStr：
   *  - string            → string
   *  - number / boolean  → 字符串形式（上游 toString()）
   *  - null / undefined  → null
   *  - array             → string[]（元素是对象时给 JSON 文本；上游 Rhino 返回 NativeArray）
   *  - object            → "[object Object]"（与上游 toString() 一致）
   */
  static evalJs(rule: string, result: Object | null, baseUrl: string | null, content: Object | null): Object | null {
    JsRuleEval.evalCount++;
    const client = JsEngineClient.shared();
    const bindings = new JsBindings();
    bindings.result = JsRuleEval.toJsValue(result);
    bindings.baseUrl = baseUrl === null || baseUrl === undefined ? '' : baseUrl;
    bindings.src = content === null || content === undefined ? '' : JsRuleEval.toJsText(content);
    const reply: JsWorkerReply = client.evalSync(rule, JSON.stringify(bindings),
      JsRuleEval.timeoutMs, '<rule>');
    JsRuleEval.lastElapsedMs = reply.elapsedMs;
    if (!reply.ok) {
      if (reply.interrupted) {
        JsRuleEval.timeoutCount++;
        throw new JsTimeoutError(JsRuleEval.timeoutMs, reply.overrunMs);
      }
      JsRuleEval.errorCount++;
      if (reply.errorMessage.startsWith(L3_PREFIX)) {
        JsRuleEval.l3Count++;
        throw new JsL3UnsupportedError(reply.errorMessage);
      }
      throw new JsEvalError(reply.errorName, reply.errorMessage, reply.errorStack);
    }
    return JsRuleEval.fromJsValue(reply);
  }

  /** 直接跑一段脚本（自检/调试用，绕过 AnalyzeRule）。 */
  /** 直接跑一段脚本（formatJs 逐章批处理 / 自检 / 调试用，绕过 AnalyzeRule）。 */
  static evalRaw(source: string, bindingsJson: string, timeoutMs: number): JsWorkerReply {
    return JsEngineClient.shared().evalSync(source, bindingsJson, timeoutMs, '<raw>');
  }

  static runtimeStatsJson(): string {
    return JsEngineClient.shared().statsJson();
  }

  static registerHostObject(name: string): boolean {
    return JsEngineClient.shared().registerHostObject(name);
  }

  static l3Prelude(): string {
    return JS_L3_PRELUDE;
  }

  // ---- 值转换 -------------------------------------------------------------

  /** ArkTS 侧的值 → 可 JSON 化的 JS 入参。DOM 节点退化成 outerHtml 字符串。 */
  private static toJsValue(value: Object | null): Object | null {
    if (value === null || value === undefined) {
      return null;
    }
    if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') {
      return value;
    }
    if (Array.isArray(value)) {
      const items: Object[] = value as Object[];
      const out: string[] = [];
      for (const item of items) {
        out.push(JsRuleEval.toJsText(item));
      }
      return out;
    }
    return JsRuleEval.toJsText(value);
  }

  /** 上游 result.toString() 的口径：Element → outerHtml，Elements → 逐元素 outerHtml。 */
  private static toJsText(value: Object | null): string {
    if (value === null || value === undefined) {
      return '';
    }
    if (isElement(value)) {
      return outerHtmlOf(value as DomNode);
    }
    if (Array.isArray(value)) {
      return elementsOuterHtml(value as DomNode[]);
    }
    return String(value);
  }

  /** JS 结果 → ArkTS 侧值。 */
  /** L2/L3 共用解包（A2-A3：SourceScopeEvaluator 也走此出口，单源不复制）。 */
  static fromJsValue(reply: JsWorkerReply): Object | null {
    const kind: string = reply.valueKind;
    if (kind === 'undefined' || kind === 'null') {
      return null;
    }
    if (kind === 'string' || kind === 'number' || kind === 'boolean') {
      return reply.value;
    }
    if (kind === 'array') {
      if (reply.valueJson.length === 0) {
        return reply.value;
      }
      try {
        const parsed: Object = JSON.parse(reply.valueJson) as Object;
        if (!Array.isArray(parsed)) {
          return reply.value;
        }
        const items: Object[] = parsed as Object[];
        const out: string[] = [];
        for (const item of items) {
          out.push(typeof item === 'string' ? item : JSON.stringify(item));
        }
        return out;
      } catch (e) {
        return reply.value;
      }
    }
    return reply.value;
  }
}
