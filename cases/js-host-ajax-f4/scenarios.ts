// 产品侧 actual：prelude 网络面路由 + JsSyncHttpClient registry 在 vm/模块层跑 6 个场景。
// golden 向量出处：上游 help/JsExtensions.kt L107-135/L180-218/L504-586 @ 2e2c63c（README §2）。
import { JS_PURE_PRELUDE } from './JsPurePrelude.ts';
import { installSyncHttpClient, currentSyncHttpClient, ajaxBodyOf, connectResponseOf, JsSyncHttpResponse } from './JsSyncHttpClient.ts';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import vm from 'node:vm';

type Call = [string, string];

function hostOf(calls: Call[]): unknown {
  return {
    __hostCall: (m: string, a: string) => {
      calls.push([m, a]);
      if (m === 'ajax') {
        const u = JSON.parse(a)[0];
        return JSON.stringify({ ok: true, v: 'body-of:' + u });
      }
      if (m === 'connect' || m === 'get' || m === 'post' || m === 'head') {
        const u = JSON.parse(a)[0];
        return JSON.stringify({ ok: true, v: { url: String(u), body: 'resp-of:' + String(u), status: 200 } });
      }
      return JSON.stringify({ ok: false, e: { n: 'JsL3UnsupportedError', m: 'L3 未实现: java.' + m } });
    },
    __hostStats: () => null,
    console: { log: () => undefined },
  };
}

function scenario(body: (java: any, calls: Call[]) => string[]): string[] {
  const calls: Call[] = [];
  const sandbox = hostOf(calls);
  const ctx = vm.createContext(sandbox);
  vm.runInContext(JS_PURE_PRELUDE, ctx, { timeout: 5000 });
  const java = (sandbox as { java?: any }).java;
  return body(java, calls);
}

const groups: string[][] = [
  // s1 ajax 返回 body 文本（上游 ajax(url): String? = getStrResponse().body）
  scenario((java, calls) => {
    const r = java.ajax('https://example.com/book');
    void calls;
    return ['java.ajax=' + String(r)];
  }),
  // s2 ajax 列表取首（上游 url is List → firstOrNull）
  scenario((java, _calls) => {
    const r = java.ajax(['https://a.example.com/x', 'https://b.example.com/y']);
    return ['java.ajax(list first)=' + String(r)];
  }),
  // s3 connect 返回 {url, body, status}（上游 StrResponse 字段访问形态）
  scenario((java, _calls) => {
    const r = java.connect('https://example.com/a', '{"UA":"x"}', 5000);
    return ['java.connect body=' + String(r.body) + '|status=' + String(r.status) + '|url=' + String(r.url)];
  }),
  // s4 post 参数序（上游 post(urlStr, body, headers)——body 在前）
  scenario((java, calls) => {
    java.post('https://example.com/p', 'q=1', { UA: 'y' });
    const postCall = calls.find((c: Call) => c[0] === 'post');
    const args = postCall ? JSON.parse(postCall[1]) : [];
    return ['post args body-first=' + String(args[1]) + '|headers-ua=' + String(args[2].UA)];
  }),
  // s5 未接线族显式路由（ajaxAll → 宿主 notWired 信封 → JS 抛同名错误）
  scenario((java, _calls) => {
    try {
      java.ajaxAll(['https://x']);
      return ['ajaxAll threw=NO-THROW'];
    } catch (e) {
      return ['ajaxAll threw name=' + String((e as Error).name)];
    }
  }),
  // s6 registry（install/current/null 往返 + 失败语义解包：transport 失败 → error 文本进 body）
  scenario((_java, _calls) => {
    installSyncHttpClient(null);
    const before = currentSyncHttpClient() === null;
    const fail = new JsSyncHttpResponse();
    fail.url = 'https://x';
    fail.transportOk = false;
    fail.error = 'stack-text';
    installSyncHttpClient({ request: () => fail });
    const resp = currentSyncHttpClient()!!.request('GET', 'https://x', null, null, null);
    const ajaxTxt = ajaxBodyOf(resp);
    const packed = connectResponseOf(resp);
    installSyncHttpClient(null);
    const after = currentSyncHttpClient() === null;
    return ['registry null-before=' + String(before) + '|null-after=' + String(after) + '|ajax-fail-text=' + ajaxTxt + '|connect-fail-body=' + packed.body];
  }),
];

const names = ['s1-ajax-body', 's2-ajax-list-first', 's3-connect-fields', 's4-post-arg-order', 's5-unwired-explicit', 's6-registry-fail-semantics'];
const evidence = {
  case: 'js-host-ajax-f4',
  totalItems: groups.reduce((n: number, g: string[]) => n + g.length, 0),
  scenarios: groups.map((rows: string[], i: number) => ({ scenario: names[i], pages: rows.map((t: string) => ({ text: t })) })),
};
writeFileSync(join(process.cwd(), 'out', 'js-host-ajax-f4', 'actual.json'), JSON.stringify(evidence.scenarios, null, 2) + '\n');
console.log('js-host-ajax-f4 actual items=' + evidence.totalItems);
