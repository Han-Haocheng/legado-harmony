// 产品侧 actual：SourceScopeBindings 纯函数 + vm 沙箱 source-scope 语义跑 7 个场景。
// golden 向量出处：上游 BaseSource.kt L333-343 + SharedJsScope.kt + BookSourceExtensions.kt @ 2e2c63c（README §2）。
import { bindingsJson, exploreKindsKey, sourceScopeKey, extractExploreJsStr, isJsonObjectText } from './SourceScopeBindings.ts';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import vm from 'node:vm';

function sandbox(bindingsText: string): any {
  return vm.createContext(JSON.parse(bindingsText));
}

const groups: string[][] = [
  // s1 bindings 键形/内容（上游 BaseSource.evalJS bindings：baseUrl 标量 + infoMap 对象）
  [
    'bindingsJson=' + bindingsJson('https://src', '{"sourceUrl":"https://src","cat":"x"}', null),
  ],
  // s2 extra 合并（上游 bindingsConfig 等价位：result/page/key）
  [
    'bindingsJson extra=' + bindingsJson('u', null, '{"key":"kw","page":3,"result":"rv"}'),
  ],
  // s3 exploreKindsKey 稳定性（上游 md5(bookSourceUrl+exploreUrl) 的等价内容寻址）
  [
    'exploreKindsKey stable=' + String(exploreKindsKey('u1', 'e1') === exploreKindsKey('u1', 'e1')),
    'exploreKindsKey distinct=' + String(exploreKindsKey('u1', 'e1') !== exploreKindsKey('u1', 'e2')),
  ],
  // s4 sourceScopeKey：jsLib null → null（上游 getScope jsLib 空返回 null）；非空 → 8 位 hex
  [
    'sourceScopeKey(null)=' + String(sourceScopeKey(null)),
    'sourceScopeKey(js)=' + String(sourceScopeKey('var a=1')).length + '-hex',
  ],
  // s5 jsStr 提取（上游 L74-79）
  [
    'extract @js:abc=' + JSON.stringify(extractExploreJsStr('@js:abc')),
    'extract <js>abc</js>=' + JSON.stringify(extractExploreJsStr('<js>abc</js>')),
  ],
  // s6 isJsonObjectText（上游 SharedJsScope L46 jsLib JSON 形态判定）
  [
    'isJsonObject=' + String(isJsonObjectText('{"a":1}')) + '|arr=' + String(isJsonObjectText('[1]')) + '|text=' + String(isJsonObjectText('x')),
  ],
  // s7 共享 scope 语义（上游 getShareScope 复用：两次 eval 共享全局）+ bindings 注入读取
  [
    (() => {
      const b = bindingsJson('https://src', '{"cat":"x"}', null);
      const ctx = sandbox(b);
      vm.runInContext('var ssA = 41;', ctx);
      const persisted = vm.runInContext('String(ssA + 1);', ctx);
      const injected = vm.runInContext('String(this.baseUrl) + "|" + String(this.infoMap.cat);', ctx);
      return 'shared persisted=' + String(persisted) + '|injected=' + String(injected);
    })(),
  ],
];

const names = ['s1-bindings-shape', 's2-bindings-extra', 's3-explore-key', 's4-scope-key', 's5-extract-js', 's6-isjson', 's7-shared-scope'];
const evidence = {
  case: 'js-host-source-scope-a3',
  totalItems: groups.reduce((n: number, g: string[]) => n + g.length, 0),
  scenarios: groups.map((rows: string[], i: number) => ({ scenario: names[i], pages: rows.map((t: string) => ({ text: t })) })),
};
writeFileSync(join(process.cwd(), 'out', 'js-host-source-scope-a3', 'actual.json'), JSON.stringify(evidence.scenarios, null, 2) + '\n');
console.log('js-host-source-scope-a3 actual items=' + evidence.totalItems);
