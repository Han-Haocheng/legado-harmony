/**
 * 上游 data/repository/translation/GoogleTranslateClient.kt（46 行）的 1:1 落地。
 *
 * 只落请求构造与响应解析，**不发真网络**：HTTP 交给注入的 HttpTextPort（真实现由传输层提供）。
 *
 * 上游要点（逐条保留）：
 *  - 免费 gtx 端点，无 API key、无 id 对齐批量、会改写空白与标点 → 调用方必须「一次一段短文本」，自己维护对齐；
 *  - URL：client=gtx&sl=auto&tl=<目标语言>&dj=1&dt=t&ie=UTF-8&q=<URL 编码正文>；
 *  - 响应取 sentences[].trans 逐个拼接（null 跳过），空串视为失败「Empty translation result」；
 *  - HTTP 非 2xx → 失败 "HTTP <code>: <message>"。
 *
 * 自检（输入 → 期望，不含网络）：
 *  A. text="Hello 世界", target="zh" → URL 里 q=Hello%20%E4%B8%96%E7%95%8C（encodeURIComponent 口径）
 *  B. 响应 {"sentences":[{"trans":"你好"},{"trans":"世界"}]} → "你好世界"（顺序拼接、不插空格）
 *  C. 响应 {"sentences":[{"trans":"你好"},{}]}               → "你好"（缺 trans 的句子跳过）
 *  D. 响应 {"sentences":[]} / {"sentences":null}             → 抛 "Empty translation result"
 *  E. HTTP 429, message="Too Many Requests"                  → 抛 "HTTP 429: Too Many Requests"
 *  F. 响应体不是 JSON                                        → 抛解析错误（上游 runCatching 同样转失败）
 *
 * 已知差异（登记用）：
 *  - 上游 URLEncoder.encode(text, UTF-8) 把空格编成 '+'，本端 encodeURIComponent 编成 '%20'；
 *    Google 两种都接受，故不改写（若要逐字节一致，改成 encodeURIComponent(...).replace(/%20/g, '+')）。
 *  - 上游 GSON 反序列化到 data class；本端 JSON.parse 后按 DTO 接口取字段（结构相同）。
 */

/** 传输层响应（上游 okhttp Response 的最小面） */
export class HttpTextResponse {
  readonly successful: boolean;
  readonly code: number;
  readonly message: string;
  readonly body: string;

  constructor(successful: boolean, code: number, message: string, body: string) {
    this.successful = successful;
    this.code = code;
    this.message = message;
    this.body = body;
  }
}

/** 传输层端口：上游 okHttpClient.newCallStrResponse { url(...) } */
export interface HttpTextPort {
  getText(url: string): Promise<HttpTextResponse>;
}

interface GoogleSentenceDto {
  trans?: string | null;
}

interface GoogleTranslateResponseDto {
  sentences?: GoogleSentenceDto[] | null;
}

export class GoogleTranslateClient {
  static readonly AUTO: string = 'auto';

  private readonly http: HttpTextPort;

  constructor(http: HttpTextPort) {
    this.http = http;
  }

  async translate(text: string, targetLanguage: string): Promise<string> {
    const encoded: string = encodeURIComponent(text);
    const url: string = 'https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl='
      + targetLanguage + '&dj=1&dt=t&ie=UTF-8&q=' + encoded;
    const response: HttpTextResponse = await this.http.getText(url);
    if (!response.successful) {
      throw new Error('HTTP ' + response.code + ': ' + response.message);
    }
    let translated: string = '';
    const parsed: GoogleTranslateResponseDto = JSON.parse(response.body) as GoogleTranslateResponseDto;
    if (parsed !== null && parsed.sentences !== undefined && parsed.sentences !== null) {
      for (const sentence of parsed.sentences) {
        if (sentence.trans !== undefined && sentence.trans !== null) {
          translated += sentence.trans;
        }
      }
    }
    if (translated.length > 0) {
      return translated;
    }
    throw new Error('Empty translation result');
  }
}
