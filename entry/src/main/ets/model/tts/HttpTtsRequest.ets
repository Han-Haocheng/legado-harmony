/**
 * HttpTTS 一次合成请求的构造（上游 AnalyzeUrl 在朗读用途下的最小等价物）。
 *
 * 上游对照：help/readaloud/playback/HttpTtsAudioSynthesizer.kt 里构造 AnalyzeUrl 的那一段：
 *   AnalyzeUrl(source.url, speakText, speakSpeed, currentToneID, currentSpeakerName,
 *              currentEmotionName, currentEmotionTag, source, readTimeout = 300s)
 * 上游把源 url 交给 AnalyzeUrl：解析 ',{...}' 选项段（method/body/headers）、把 {{...}} 当
 * JS 表达式求值（bindings 里带 speakText / speakSpeed / currentToneID / currentSpeakerName /
 * currentEmotionName / currentEmotionTag），@js: 开头的整条 URL 也按 JS 规则求值。
 *
 * 与上游的一处**实现方式差异**（语义等价，Lead 已确认可接受，记在这里防止以后被当成漏做）：
 *   - 上游：AnalyzeUrl 把 speakText / speakSpeed / currentToneID / currentSpeakerName /
 *     currentEmotionName / currentEmotionTag 作为 **bindings 注入** AnalyzeRule 的 JS 作用域
 *     （AnalyzeUrl.kt 第 387-392 行 bindings["speakText"] = speakText …）。
 *   - 本端：JsRuleEval 的 bindings 形状固定（result / baseUrl / src 三个键，见
 *     service/jsengine/JsRuleEval.ets），不能按调用方追加变量名；所以改成在求值前**前置声明**
 *     同名全局变量（evalScript 里的 prelude：var speakText=…; var speakSpeed=…）。表达式本身
 *     一字未改，源规则里照旧写 {{speakText}} / {{currentToneID}}。
 *   - 改成 bindings 注入需要动 service/jsengine/**（W3 域），本批不碰；若以后 JS 引擎开放
 *     自定义 binding，把 evalScript 的 prelude 换成 bindings 即可，调用点不变。
 *
 * 本端为什么不直接用 model/analyzeRule/AnalyzeUrl：那份是为 BookSource 写的静态门面
 * （forSearch / forUrl 都要求 BookSource），HttpTTS 字段不同。这里只实现朗读需要的子集，
 * 语义与上游 AnalyzeUrl 在这些点上保持一致：
 *   - ',{...}' 选项段：method / body / headers（charset 由响应头探测，不在这里处理）；
 *   - {{expr}}：作为 JS 表达式求值，求值失败保留原文（上游同样在失败时按原样使用）；
 *   - <js>expr</js>：按上游 innerRule 的语义逐段求值；
 *   - 整条 URL 以 '@js:' 开头：整段当 JS 表达式求值，结果就是 URL。
 */
import { HttpTTS } from '../../data/entities/HttpTTS';
import { JsRuleEval } from '../../service/jsengine/JsRuleEval';
import { JsWorkerReply } from '../../service/jsengine/JsEngineProtocol';
import { Logger } from '../../utils/AppLog';

/** 合成所需的变量（对应上游 AnalyzeUrl 的 speak* / current* 参数）。 */
export class HttpTtsSpeakContext {
  text: string = '';
  /** 源级语速换算值：上游是 (source.speed ?: 5) + 5，取值范围 5..85。 */
  speed: number = 10;
  toneId: string = '';
  speakerName: string = '';
  emotionName: string = '';
  emotionTag: string = '';
}

/** 一次待发送的合成请求。 */
export class HttpTtsRequest {
  url: string = '';
  method: string = 'GET';
  headers: Record<string, string> = {};
  body: string | null = null;
  /** 源声明的 Content-Type 正则（校验响应真的是音频）。 */
  expectedContentType: string | null = null;
}

/** ',{...}' 选项段的形状（与上游 AnalyzeUrl 的 json 选项一致）。 */
interface HttpTtsUrlOptions {
  method?: string;
  body?: string;
  headers?: Record<string, string>;
}

const TEMPLATE_TIMEOUT_MS: number = 3000;

export class HttpTtsRequestBuilder {
  /** 构造请求（纯函数：不读网络、不读设置；jsLib 由调用方在 JsEngineClient 侧预置）。 */
  static build(source: HttpTTS, ctx: HttpTtsSpeakContext): HttpTtsRequest {
    const request = new HttpTtsRequest();
    request.expectedContentType = source.contentType;
    const split: string[] = HttpTtsRequestBuilder.splitOptions(source.url);
    let urlPart: string = split[0];
    const optionsJson: string = split[1];
    let options: HttpTtsUrlOptions | null = null;
    if (optionsJson.length > 0) {
      options = HttpTtsRequestBuilder.parseOptions(optionsJson);
    }
    urlPart = HttpTtsRequestBuilder.render(urlPart, ctx);
    request.url = urlPart.trim();
    request.headers = HttpTtsRequestBuilder.parseHeaders(source.header);
    if (options !== null) {
      const method: string | undefined = options.method;
      if (method !== undefined && method.length > 0) {
        request.method = method.toUpperCase();
      }
      const body: string | undefined = options.body;
      if (body !== undefined) {
        request.body = HttpTtsRequestBuilder.render(body, ctx);
      }
      const headers: Record<string, string> | undefined = options.headers;
      if (headers !== undefined) {
        const merged: Record<string, string> = request.headers;
        for (const key of Object.keys(headers)) {
          merged[key] = headers[key];
        }
        request.headers = merged;
      }
    }
    return request;
  }

  /** 按上游 splitUrlOptions 的口径切出 地址 / ',{...}' 选项段。 */
  static splitOptions(rawUrl: string): string[] {
    const trimmed: string = rawUrl.trim();
    const index: number = trimmed.indexOf(',{');
    if (index < 0) {
      return [trimmed, ''];
    }
    return [trimmed.substring(0, index).trim(), trimmed.substring(index + 1)];
  }

  private static parseOptions(json: string): HttpTtsUrlOptions | null {
    try {
      return JSON.parse(json) as HttpTtsUrlOptions;
    } catch (e) {
      Logger.warn('HttpTtsRequestBuilder: url 选项段不是合法 JSON，按无选项处理');
      return null;
    }
  }

  /** 源 header 是 JSON 对象字符串（上游 BaseSource.header）。 */
  static parseHeaders(header: string | null): Record<string, string> {
    const result: Record<string, string> = {};
    if (header === null || header.trim().length === 0) {
      return result;
    }
    try {
      const parsed = JSON.parse(header) as Record<string, Object>;
      for (const key of Object.keys(parsed)) {
        const value: Object = parsed[key];
        if (typeof value === 'string') {
          result[key] = value as string;
        } else if (typeof value === 'number' || typeof value === 'boolean') {
          result[key] = value.toString();
        }
      }
    } catch (e) {
      Logger.error('HttpTtsRequestBuilder: header 不是合法 JSON，忽略');
    }
    return result;
  }

  /**
   * 渲染字符串：整条 @js: / @webjs: 求值，<js> 块求值，{{expr}} 逐个求值。
   * 求值失败保留原文（上游 AnalyzeUrl 对模板求值失败同样按原样继续）。
   */
  static render(template: string, ctx: HttpTtsSpeakContext): string {
    let text: string = template;
    if (/^\s*@(?:web)?js:/i.test(text)) {
      const script: string = text.replace(/^\s*@(?:web)?js:/i, '');
      const evaluated: string | null = HttpTtsRequestBuilder.evalScript(script, ctx);
      return evaluated === null ? text : evaluated;
    }
    text = HttpTtsRequestBuilder.renderJsBlocks(text, ctx);
    return HttpTtsRequestBuilder.renderBraces(text, ctx);
  }

  /** 上游 innerRule('<js>', '</js>')：每段单独求值并替换。 */
  private static renderJsBlocks(text: string, ctx: HttpTtsSpeakContext): string {
    let result: string = '';
    let cursor: number = 0;
    while (cursor < text.length) {
      const open: number = text.indexOf('<js>', cursor);
      if (open < 0) {
        result += text.substring(cursor);
        break;
      }
      const close: number = text.indexOf('</js>', open + 4);
      if (close < 0) {
        result += text.substring(cursor);
        break;
      }
      result += text.substring(cursor, open);
      const script: string = text.substring(open + 4, close);
      const evaluated: string | null = HttpTtsRequestBuilder.evalScript(script, ctx);
      result += evaluated === null ? text.substring(open, close + 5) : evaluated;
      cursor = close + 5;
    }
    return result;
  }

  /** 上游 innerRule('{{', '}}')：按 {{...}} 分段求值。 */
  private static renderBraces(text: string, ctx: HttpTtsSpeakContext): string {
    let result: string = '';
    let cursor: number = 0;
    while (cursor < text.length) {
      const open: number = text.indexOf('{{', cursor);
      if (open < 0) {
        result += text.substring(cursor);
        break;
      }
      const close: number = text.indexOf('}}', open + 2);
      if (close < 0) {
        result += text.substring(cursor);
        break;
      }
      result += text.substring(cursor, open);
      const expr: string = text.substring(open + 2, close);
      const evaluated: string | null = HttpTtsRequestBuilder.evalScript(expr, ctx);
      result += evaluated === null ? text.substring(open, close + 2) : evaluated;
      cursor = close + 2;
    }
    return result;
  }

  /**
   * 在带朗读变量的作用域里求值一段 JS。
   *
   * 上游把 speakText 等写进 AnalyzeRule 的 bindings（朗读源普遍写成 {{speakText}}）；
   * 本端 JsRuleEval 的 bindings 形状固定（result/baseUrl/src），所以用脚本前置声明把这些
   * 变量定义成同名全局，再求值表达式——语义等价，且不越界改 JS 引擎。
   */
  private static evalScript(script: string, ctx: HttpTtsSpeakContext): string | null {
    const prelude: string = HttpTtsRequestBuilder.prelude(ctx);
    const source: string = prelude + '\n(' + script + ')';
    try {
      const reply: JsWorkerReply = JsRuleEval.evalRaw(source, '{}', TEMPLATE_TIMEOUT_MS);
      if (!reply.ok) {
        Logger.warn('HttpTtsRequestBuilder: JS 求值失败 ' + reply.errorName + ': ' + reply.errorMessage);
        return null;
      }
      if (reply.valueKind === 'undefined' || reply.valueKind === 'null') {
        return '';
      }
      return reply.value;
    } catch (e) {
      Logger.warn('HttpTtsRequestBuilder: JS 求值异常 ' + (e as Error).message);
      return null;
    }
  }

  private static prelude(ctx: HttpTtsSpeakContext): string {
    return 'var speakText=' + JSON.stringify(ctx.text) + ';' +
      'var speakSpeed=' + ctx.speed.toString() + ';' +
      'var currentToneID=' + JSON.stringify(ctx.toneId) + ';' +
      'var currentSpeakerName=' + JSON.stringify(ctx.speakerName) + ';' +
      'var currentEmotionName=' + JSON.stringify(ctx.emotionName) + ';' +
      'var currentEmotionTag=' + JSON.stringify(ctx.emotionTag) + ';';
  }
}