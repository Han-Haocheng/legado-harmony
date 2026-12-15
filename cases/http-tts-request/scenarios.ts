// 产品侧 actual：#380 HttpTTS 请求构造（模板求值顺序 / 选项段切分 / URL 形态 / binding 面）。
// golden 向量出处：MultiTTS 1.8.3 RequestObject.java（行号见 cases/http-tts-request/README.md §2）
// + legado AnalyzeUrl.kt:387-392（A 线 binding）。参照实现是反编译产物，golden 按行号人工推导。
import { HttpTTS } from './HttpTTS.ts';
import { HttpTtsSpeakContext, HttpTtsRequestBuilder } from './HttpTtsRequest.ts';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

function ctx(): HttpTtsSpeakContext {
  const c = new HttpTtsSpeakContext();
  c.text = 'ABC 你好';
  c.speed = 15;
  c.toneId = 'tone-1';
  c.speakerName = '小明';
  c.emotionName = 'happy';
  c.emotionTag = 'h';
  c.voiceCode = 'zh-CN-XiaoxiaoNeural';
  c.volume = 0.8;
  c.params = ['p0', 'p1'];
  return c;
}

function empty(s: string): string {
  return s === '' ? '<empty>' : s;
}

function sortedHeaders(h: Record<string, string>): string {
  return Object.keys(h).sort().map((k) => k + '=' + h[k]).join(';');
}

const groups: string[][] = [
  // s1 选项段切分：上游 paramPattern = /\s*,\s*(?=\{)/（RequestObject.java:60、:482-483）
  (() => {
    const tight = HttpTtsRequestBuilder.splitOptions('https://a/x,{"method":"POST"}');
    const spaced = HttpTtsRequestBuilder.splitOptions('https://a/x , {"method":"GET"}');
    const none = HttpTtsRequestBuilder.splitOptions('https://a/x');
    return [
      'split tight=' + tight[0] + '|' + tight[1],
      'split spaced=' + spaced[0] + '|' + spaced[1],
      'split none=' + none[0] + '|' + empty(none[1]),
    ];
  })(),
  // s2 <js> 段：上游只保留「最后一段之后的尾巴」，段前文本丢弃（:456-462 死码 + :470-475）
  (() => {
    return ['analyzeJs js-block=' + HttpTtsRequestBuilder.render('https://a?t=<js>speakText</js>', ctx())];
  })(),
  // s3 @js: 整条求值（JS_PATTERN 的第二个分支贪到串尾）
  (() => {
    return ['analyzeJs at-js=' + HttpTtsRequestBuilder.render('@js:"https://x/"+speakText', ctx())];
  })(),
  // s4 @result：尾巴里的 @result 被最后一段求值结果替换（:470-475）
  (() => {
    return ['analyzeJs result-tail=' + HttpTtsRequestBuilder.render('<js>speakText</js>@result&k=1', ctx())];
  })(),
  // s5 求值失败：上游 String.valueOf(evalJS(...)) → 字面量 "null"（:467、:598-605）
  (() => {
    return ['analyzeJs eval-fail=' + HttpTtsRequestBuilder.render('@js:notDefinedSymbol', ctx())];
  })(),
  // s6 {{}} 段间拼接：外层文本保留（RuleAnalyzer.innerRule，RuleAnalyzer.kt:339-365）
  (() => {
    return ['braces concat=' + HttpTtsRequestBuilder.render('https://a/{{speakText}}/x?n={{1+1}}', ctx())];
  })(),
  // s7 {{}} 求值为空串 → 整串不替换（replaceKeyJs :591-593）
  (() => {
    return ['braces empty-keeps=' + HttpTtsRequestBuilder.render("{{''}}", ctx())];
  })(),
  // s8 binding 面：B 线 voiceCode / speakVolume / params（:404-408）
  (() => {
    return ['bindings=' + HttpTtsRequestBuilder.render('{{voiceCode}}|{{speakVolume}}|{{params[0]}}|{{params[1]}}', ctx())];
  })(),
  // s9 {{}} 求值异常 → null 归空串（replaceKeyJs 的 fr 包装，:576-579）
  (() => {
    return ['braces fail-empty=' + HttpTtsRequestBuilder.render('https://a/{{nope()}}/x', ctx())];
  })(),
  // s10 POST 形态：选项段空白可切、method 只认字面量 POST、body 渲染、header 合并、url 用 urlNoQuery
  (() => {
    const post = new HttpTTS();
    post.url = 'https://api/x , {"method":"POST","headers":{"Content-Type":"audio/mpeg"},"body":"t={{speakText}}"}';
    post.header = '{"UA":"app"}';
    const r = HttpTtsRequestBuilder.build(post, ctx());
    return [
      'build POST method=' + r.method,
      'build POST url=' + r.url,
      'build POST urlNoQuery=' + r.urlNoQuery,
      'build POST body=' + String(r.body),
      'build POST headers=' + sortedHeaders(r.headers),
      'build POST charset=' + empty(r.charset),
    ];
  })(),
  // s11 GET 形态：url 保留 query，urlNoQuery 截到 '?'
  (() => {
    const get = new HttpTTS();
    get.url = 'https://api/y?t={{speakText}}';
    const r = HttpTtsRequestBuilder.build(get, ctx());
    return [
      'build GET method=' + r.method,
      'build GET url=' + r.url,
      'build GET urlNoQuery=' + r.urlNoQuery,
    ];
  })(),
];

const names = [
  's1-options-split',
  's2-analyzejs-js-block',
  's3-analyzejs-at-js',
  's4-analyzejs-result-tail',
  's5-analyzejs-eval-fail',
  's6-braces-concat',
  's7-braces-empty-keeps',
  's8-bindings',
  's9-braces-fail-empty',
  's10-build-post',
  's11-build-get',
];

const scenarioList = groups.map((rows: string[], i: number) => ({
  scenario: names[i],
  pages: rows.map((t: string) => ({ text: t })),
}));
const totalItems: number = groups.reduce((n: number, g: string[]) => n + g.length, 0);
const outDir = join(process.cwd(), 'out', 'http-tts-request');
mkdirSync(outDir, { recursive: true });
writeFileSync(join(outDir, 'actual.json'), JSON.stringify(scenarioList, null, 2) + '\n');
console.log('http-tts-request actual items=' + totalItems);
