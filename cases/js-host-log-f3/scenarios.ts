// 产品侧 actual：JsPurePrelude 的 JS 路由层在 vm 沙箱里跑 5 个场景（mock __hostCall 记录宿主协议），
// 输出 [{scenario,pages}]。golden 向量出处：上游 help/JsExtensions.kt L1128-1146 @ 2e2c63c（README §2）。
import { JS_PURE_PRELUDE } from './JsPurePrelude.ts';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import vm from 'node:vm';

type Call = [string, string];

function scenario(body: (java: any, calls: Call[]) => string[]): string[] {
  const calls: Call[] = [];
  const sandbox: Record<string, unknown> = {
    __hostCall: (m: string, a: string) => {
      calls.push([m, a]);
      const v: unknown = m === 'log' ? (JSON.parse(a)[0] ?? null) : null;
      return JSON.stringify({ ok: true, v });
    },
    __hostStats: () => null,
    console: { log: () => undefined },
  };
  const ctx = vm.createContext(sandbox);
  vm.runInContext(JS_PURE_PRELUDE, ctx, { timeout: 5000 });
  const java = (sandbox as { java?: any }).java;
  const rows = body(java, calls);
  return rows.concat(calls.map((c: Call) => c[0] + ' argsJson=' + c[1]));
}

const groups: string[][] = [
  // s1 log 返回原值（上游 log(msg): Any? = msg，JsExtensions.kt L1128-1138）
  scenario((java, _calls) => {
    const r = java.log('x');
    return ['java.log("x")=' + JSON.stringify(r)];
  }),
  // s2 log 保型：number 原值返回（上游 Any? 透传）
  scenario((java, _calls) => {
    const r = java.log(123);
    return ['java.log(123)=' + String(r)];
  }),
  // s3 logType 非空：返回 undefined（上游 void）+ 路由 log(typeof any)——typeof 替身（C 类，README §3）
  scenario((java, _calls) => {
    const r = java.logType('s');
    return ['java.logType("s")=' + String(r)];
  }),
  // s4 logType null：log("null")（上游 L1142）
  scenario((java, _calls) => {
    const r = java.logType(null);
    return ['java.logType(null)=' + String(r)];
  }),
  // s5 toast/longToast 路由（上游 L1112-1126；UI 面 Worker 无 UI → hilog，缺口 README §3）
  scenario((java, _calls) => {
    java.toast('hi');
    java.longToast('hey');
    return [];
  }),
];

const names = ['s1-log-string', 's2-log-number', 's3-logtype-string', 's4-logtype-null', 's5-toast-longtoast'];
const evidence = {
  case: 'js-host-log-f3',
  totalItems: groups.reduce((n: number, g: string[]) => n + g.length, 0),
  scenarios: groups.map((rows: string[], i: number) => ({ scenario: names[i], pages: rows.map((t: string) => ({ text: t })) })),
};
writeFileSync(join(process.cwd(), 'out', 'js-host-log-f3', 'actual.json'), JSON.stringify(evidence.scenarios, null, 2) + '\n');
console.log('js-host-log-f3 actual items=' + evidence.totalItems);
