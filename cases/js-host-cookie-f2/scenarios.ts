// 产品侧 actual：CookieStore.ets 同步面在 shim 环境里跑 8 个场景，输出 [{scenario,pages}]。
// golden 向量出处：上游 help/http/CookieStore.kt + help/JsExtensions.kt L428-435 @ 2e2c63c（README §2）。
import { CookieStore } from './CookieStore.ts';
import { cookieMemoryCache } from './MemoryCache.ts';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';

const URL = 'https://www.example.com/book';
const URL2 = 'https://trim.example.net/book';
// getSubDomain 返回 eTLD+1（example.com），会话键必须与之同形（上游 CookieManager.getSessionCookie 同键形）
const DOM = 'example.com';

async function build(): Promise<string[][]> {
  const store: CookieStore = CookieStore.instance();
  const s1: string[] = [];
  s1.push('cold getCookieSync=' + JSON.stringify(store.getCookieSync(URL)));
  const s2: string[] = [];
  store.replaceCookieSync(URL, 'k=v1');
  s2.push('replaceCookieSync cold: getCookieSync=' + store.getCookieSync(URL));
  const s3: string[] = [];
  store.replaceCookieSync(URL, 'k2=v2');
  s3.push('replaceCookieSync merge: getCookieSync=' + store.getCookieSync(URL));
  const s4: string[] = [];
  store.replaceCookieSync(URL2, 'big=' + 'x'.repeat(4300));
  s4.push('trimmed-single=' + JSON.stringify(store.getCookieSync(URL2)));
  const s5: string[] = [];
  store.replaceCookieSync(URL, 'sk=persist');
  cookieMemoryCache.putMemory(DOM + '_session_cookie', 'sk=session');
  s5.push('session precedence: sk=' + (store.getCookieSync(URL).split('; ').find((p: string) => p.startsWith('sk=')) ?? ''));
  const s6: string[] = [];
  store.replaceCookieSync(URL, 'gk=gv');
  s6.push("getKeySync(gk)=" + JSON.stringify(store.getKeySync(URL, 'gk')));
  s6.push("getKeySync(missing)=" + JSON.stringify(store.getKeySync(URL, 'missing')));
  const s7: string[] = [];
  store.replaceCookieSync(URL, '');
  s7.push("replaceCookieSync empty no-op: getKeySync(gk)=" + JSON.stringify(store.getKeySync(URL, 'gk')));
  const s8: string[] = [];
  store.replaceCookieSync(URL, 'pf=pv');
  s8.push('persistence via getCookieNoSession: contains pf=pv=' + ((await store.getCookieNoSession(URL)).indexOf('pf=pv') >= 0));
  return [s1, s2, s3, s4, s5, s6, s7, s8];
}

const names = ['s1-cold-empty', 's2-replace-cold', 's3-replace-merge', 's4-trim-4096',
  's5-session-precedence', 's6-get-key', 's7-empty-noop', 's8-persistence'];
const groups: string[][] = await build();
const evidence = {
  case: 'js-host-cookie-f2',
  totalItems: groups.reduce((n: number, g: string[]) => n + g.length, 0),
  scenarios: groups.map((rows: string[], i: number) => ({ scenario: names[i], pages: rows.map((t: string) => ({ text: t })) })),
};
writeFileSync(join(process.cwd(), 'out', 'js-host-cookie-f2', 'actual.json'), JSON.stringify(evidence.scenarios, null, 2) + '\n');
console.log('js-host-cookie-f2 actual items=' + evidence.totalItems);
