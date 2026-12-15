/**
 * HttpTTS 一次合成请求的构造（上游两套规则的等价物）。
 *
 * 上游对照（两条线并存，逐项标注；#380 之前只按 A 线写，B 线的四项 binding 与三段求值顺序缺失）：
 *
 *   A. legado-with-MD3：help/readaloud/playback/HttpTtsAudioSynthesizer.kt 构造 AnalyzeUrl
 *      → model/analyzeRule/AnalyzeUrl.kt。bindings 是 speakText / speakSpeed / currentToneID /
 *      currentSpeakerName / currentEmotionName / currentEmotionTag（AnalyzeUrl.kt:387-392）。
 *   B. MultiTTS 1.8.3：org.nobody.multitts.plugin.httptts.RequestObject（在线包的 url 模板求值）
 *      → 反编译产物 /mnt/d/Project/AndroidStudy/.re/multitts-1.8.3/tts-engine/01-src-java/
 *        org/nobody/multitts/plugin/httptts/RequestObject.java
 *      - 5 个 binding：params / voiceCode / speakText / speakSpeed / speakVolume（:404-408）
 *      - 求值顺序：analyzeJs → replaceKeyJs → analyzeUrl（:413-415）
 *      - 选项段切分：paramPattern = /\s*,\s*(?=\{)/（:60），find() 取第一个（:482-483）
 *      - JS 段匹配：JS_PATTERN = /<js>([\w\W]*?)<\/js>|@js:([\w\W]*)/（:61）
 *      - POST 用 getUrlNoQuery()（:658-669、F6/l.smali:1304），GET 用 getUrl()（F6/l.smali:1498）
 *
 * 本批（#380）落地的七项里，本文件承载 1 / 4 / 5 / 6 与 3 的字段面；
 * 3 的 escape/查询串重编码与 7 的多音色/预取按「判定不做」处理，理由与取证见
 * docs/known-deviations.md 的 #380 节（不是漏做）。
 *
 * 与上游的实现方式差异（B 线 binding 注入位）：
 *   - 上游把 5 个变量 put 进 Rhino bindings（RequestObject.java:404-408）。
 *   - 本端 JsRuleEval 的 bindings 形状固定（result/baseUrl/src，见 service/jsengine/JsRuleEval.ets），
 *     不能按调用方追加变量名；所以改成求值前**前置声明同名全局变量**（evalScript 的 prelude）。
 *     表达式本身一字未改，源规则里照旧写 {{speakText}} / {{voiceCode}}。
 *   - 改成 bindings 注入需要动 service/jsengine/** 的 bindings 协议；本文件只在 prelude 里声明。
 *
 * 本端为什么不直接用 model/analyzeRule/AnalyzeUrl：那份是为 BookSource 写的静态门面
 * （forSearch / forUrl 都要求 BookSource），HttpTTS 字段不同。这里只实现朗读需要的子集。
 */
import { HttpTTS } from '../../data/entities/HttpTTS';
import { JsRuleEval } from '../../service/jsengine/JsRuleEval';
import { JsWorkerReply } from '../../service/jsengine/JsEngineProtocol';
import { Logger } from '../../utils/AppLog';

/**
 * 合成所需的变量。
 *
 * 字段是 A / B 两条上游 binding 面的**并集**（多出的键不影响旧规则；缺键才会让规则拿到 undefined）：
 *  - text / speed / toneId / speakerName / emotionName / emotionTag ← A 线 AnalyzeUrl.kt:387-392；
 *  - voiceCode / volume / params ← B 线 RequestObject.java:404-408。
 */
export class HttpTtsSpeakContext {
  text: string = '';
  /** 源级语速换算值：上游是 (source.speed ?: 5) + 5，取值范围 5..85。 */
  speed: number = 10;
  toneId: string = '';
  speakerName: string = '';
  emotionName: string = '';
  emotionTag: string = '';
  /**
   * B 线 binding `voiceCode`（RequestObject.java:405）。上游值 = Speaker.code
   * （F6/l.smali:941 取 speaker.code 后作为 RequestObject 第 2 参）。
   */
  voiceCode: string = '';
  /**
   * B 线 binding `speakVolume`（RequestObject.java:408）。上游是 float
   * （F6/l.smali 的第 5 参 p2，来自音色/Speaker.volume）。
   */
  volume: number = 0;
  /**
   * B 线 binding `params`（RequestObject.java:404）。上游是 String[]：引擎参数名数组按
   * ExtendUI.parseExtendParams 的结果逐项取值后的字符串数组（F6/l.smali:241-273）。
   */
  params: string[] = [];
}

/** 一次待发送的合成请求。 */
export class HttpTtsRequest {
  /** 实际发送地址：GET 用 getUrl()、POST 用 getUrlNoQuery()（RequestObject.java:655-676）。 */
  url: string = '';
  /**
   * 上游 `urlNoQuery`（RequestObject.java:524-533）：先等于 url，仅当 method == "GET"
   * 且 url 含 '?' 时截到 '?' 之前。所以 POST 的 urlNoQuery 恒等于 url（见 known-deviations #380）。
   */
  urlNoQuery: string = '';
  method: string = 'GET';
  headers: Record<string, string> = {};
  body: string | null = null;
  /** 上游 charset（UrlOption.charset / RequestObject.java:275-280、520）：上游无消费方，本端只做字段面。 */
  charset: string = '';
  /** 源声明的 Content-Type 正则（校验响应真的是音频）。 */
  expectedContentType: string | null = null;
}

/** ',{...}' 选项段的形状（与上游 RequestObject.UrlOption 的字段对齐，取本路径用到的子集）。 */
interface HttpTtsUrlOptions {
  method?: string;
  body?: string;
  headers?: Record<string, string>;
  charset?: string;
}

const TEMPLATE_TIMEOUT_MS: number = 3000;

/** 上游 JS_PATTERN（RequestObject.java:61）：<js>..</js> 与 @js: 到串尾，二选一。 */
const JS_PATTERN_SOURCE: string = '<js>([\\w\\W]*?)<\\/js>|@js:([\\w\\W]*)';
/** 上游 paramPattern（RequestObject.java:60）。 */
const OPTIONS_PATTERN_SOURCE: string = '\\s*,\\s*(?=\\{)';

export class HttpTtsRequestBuilder {
  /** 构造请求（纯函数：不读网络、不读设置；jsLib 由调用方在 JsEngineClient 侧预置）。 */
  static build(source: HttpTTS, ctx: HttpTtsSpeakContext): HttpTtsRequest {
    const request = new HttpTtsRequest();
    request.expectedContentType = source.contentType;
    const split: string[] = HttpTtsRequestBuilder.splitOptions(source.url);
    const optionsJson: string = split[1];
    let options: HttpTtsUrlOptions | null = null;
    if (optionsJson.length > 0) {
      options = HttpTtsRequestBuilder.parseOptions(optionsJson);
    }
    // 上游顺序：analyzeJs / replaceKeyJs 先跑（跑在**整条** ruleUrl 上，含选项段），再 analyzeUrl 切段。
    // 本端先切段再分别渲染 url / body，观察结果一致（选项段里的 {{}} 由 body 的渲染覆盖）。
    request.url = HttpTtsRequestBuilder.render(split[0], ctx).trim();
    request.headers = HttpTtsRequestBuilder.parseHeaders(source.header);
    if (options !== null) {
      const method: string | undefined = options.method;
      // 上游 :500：只有字面量 "POST" 是 POST，其余（含缺省/null）一律 GET。
      request.method = method === 'POST' ? 'POST' : 'GET';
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
      const charset: string | undefined = options.charset;
      // 上游 setCharset（:275-280）：null / 空白一律归 null；本端归一为 ''。
      request.charset = charset === undefined || charset.trim().length === 0 ? '' : charset.trim();
    }
    // 上游 :524-533：urlNoQuery = url；仅 GET 且含 '?' 时截断。POST 用 getUrlNoQuery()（:658-669）。
    let urlNoQuery: string = request.url;
    if (request.method === 'GET') {
      const q: number = request.url.indexOf('?');
      if (q >= 0) {
        urlNoQuery = request.url.substring(0, q);
      }
    }
    request.urlNoQuery = urlNoQuery;
    request.url = request.method === 'POST' ? urlNoQuery : request.url;
    return request;
  }

  /**
   * 按上游 paramPattern /\s*,\s*(?=\{)/ 切出 地址 / ',{...}' 选项段（RequestObject.java:60、:482-483）。
   *
   * #380 前用 indexOf(',{')，切不开 ', {'（上游正则允许逗号与花括号之间有空白）。
   */
  static splitOptions(rawUrl: string): string[] {
    const trimmed: string = rawUrl.trim();
    const pattern = new RegExp(OPTIONS_PATTERN_SOURCE);
    const m: RegExpExecArray | null = pattern.exec(trimmed);
    if (m === null) {
      return [trimmed, ''];
    }
    return [trimmed.substring(0, m.index).trim(), trimmed.substring(m.index + m[0].length)];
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
   * 渲染字符串：先 analyzeJs（<js> / @js: / @result），再 replaceKeyJs（{{...}}）。
   * 顺序取自上游 RequestObject 构造器（RequestObject.java:413-415）。
   */
  static render(template: string, ctx: HttpTtsSpeakContext): string {
    const afterJs: string = HttpTtsRequestBuilder.analyzeJs(template, ctx);
    return HttpTtsRequestBuilder.replaceKeyJs(afterJs, ctx);
  }

  /**
   * 上游 RequestObject.analyzeJs（:452-477）。
   *
   * 上游行为（逐行）：
   *  - JS_PATTERN 单趟扫描整条串（不是只认开头）：<js>..</js> 与 @js:到串尾 二选一；
   *  - 每命中一段，strReplace = String.valueOf(evalJS(group2 ?: group1))；
   *  - 循环结束后，只有**最后一段之后的尾巴**参与拼接：tail.trim().replace("@result", strReplace)；
   *  - 命中的段之前的文本（:456-462）只做了一次结果被丢弃的 replace（smali 实证：String.replace
   *    之后紧接 :cond_0，没有 move-result），是上游死码 —— 所以 __不是__「逐段拼接」。
   *    例："https://a?t=<js>speakText</js>" 的结果就是 speakText 的求值结果，前缀丢失（上游同形）。
   */
  private static analyzeJs(template: string, ctx: HttpTtsSpeakContext): string {
    const pattern = new RegExp(JS_PATTERN_SOURCE, 'g');
    let strReplace: string = template;
    let iEnd: number = 0;
    let m: RegExpExecArray | null = pattern.exec(template);
    while (m !== null) {
      const group: string = m[2] !== undefined ? m[2] : m[1];
      // 上游 String.valueOf(Object)：evalJS 抛异常返回 null → 字面量 "null"（:467、:598-605）。
      const evaluated: string | null = HttpTtsRequestBuilder.evalScript(group, ctx);
      strReplace = evaluated === null ? 'null' : evaluated;
      iEnd = m.index + m[0].length;
      m = pattern.exec(template);
    }
    if (template.length > iEnd) {
      const tail: string = template.substring(iEnd).trim();
      if (tail.length > 0) {
        strReplace = tail.split('@result').join(strReplace);
      }
    }
    return strReplace;
  }

  /**
   * 上游 RequestObject.replaceKeyJs（:570-596）+ RuleAnalyzer.innerRule(startStr, endStr, fr)
   * （legado-with-MD3 RuleAnalyzer.kt:339-365，MultiTTS 抽出件 RuleAnalyzer.java:389-419 同形）。
   *
   * 上游行为（逐行）：
   *  - 只有同时含 '{{' 与 '}}' 才进入；
   *  - consumeTo('{{') → 跳过 '{{' → consumeTo('}}') → fr(内层串)；fr 里 null 归 '';
   *  - 结束串找不到时 pos 停在 '{{' 之后，从那里继续找下一个 '{{'（不消费外层文本）；
   *  - startX == 0（一次都没成对）→ 返回原串；否则拼接 st + 剩余尾巴；
   *  - 回到 replaceKeyJs：结果为空串时不替换（:591-593，即整串就是一个求值为空的 {{...}} 时保留字面量）。
   */
  private static replaceKeyJs(text: string, ctx: HttpTtsSpeakContext): string {
    if (!(text.indexOf('{{') >= 0 && text.indexOf('}}') >= 0)) {
      return text;
    }
    const parts: string[] = [];
    let startX: number = 0;
    let pos: number = 0;
    while (true) {
      const open: number = text.indexOf('{{', pos);
      if (open < 0) {
        break;
      }
      pos = open + 2;
      const close: number = text.indexOf('}}', pos);
      if (close < 0) {
        continue;
      }
      let frv: string | null = HttpTtsRequestBuilder.evalScript(text.substring(pos, close), ctx);
      if (frv === null) {
        frv = '';
      }
      parts.push(text.substring(startX, pos - 2) + frv);
      pos = close + 2;
      startX = pos;
    }
    const joined: string = startX === 0 ? text : parts.join('') + text.substring(startX);
    return joined.length === 0 ? text : joined;
  }

  /**
   * 在带朗读变量的作用域里求值一段 JS。
   *
   * 上游把 5 个变量写进 Rhino bindings（RequestObject.java:404-408）；本端 bindings 形状固定
   * （result/baseUrl/src），所以用脚本前置声明把这些变量定义成同名全局，再求值表达式——
   * 语义等价，且不越界改 JS 引擎的 bindings 协议。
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

  /**
   * A 线 6 个 + B 线 3 个 binding 的前置声明。
   *
   * B 线（#380 补齐）：params / voiceCode / speakVolume（RequestObject.java:404-408）。
   * A 线保留：speakText / speakSpeed / currentToneID / currentSpeakerName / currentEmotionName /
   * currentEmotionTag（AnalyzeUrl.kt:387-392）。
   */
  private static prelude(ctx: HttpTtsSpeakContext): string {
    return 'var speakText=' + JSON.stringify(ctx.text) + ';' +
      'var speakSpeed=' + ctx.speed.toString() + ';' +
      'var currentToneID=' + JSON.stringify(ctx.toneId) + ';' +
      'var currentSpeakerName=' + JSON.stringify(ctx.speakerName) + ';' +
      'var currentEmotionName=' + JSON.stringify(ctx.emotionName) + ';' +
      'var currentEmotionTag=' + JSON.stringify(ctx.emotionTag) + ';' +
      'var params=' + JSON.stringify(ctx.params) + ';' +
      'var voiceCode=' + JSON.stringify(ctx.voiceCode) + ';' +
      'var speakVolume=' + ctx.volume.toString() + ';';
  }
}
