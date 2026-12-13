// 产品侧 actual：CacheManager.ets 在 shim 环境里跑 6 个场景，输出 [{scenario,pages}]。
// golden 向量出处：上游 help/CacheManager.kt @ 2e2c63c 人工推导（README §2）。
import { CacheManager, AppCacheManager, WebCacheManager, installCacheRoot } from './CacheManager.ts';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const MB = 1024 * 1024;
installCacheRoot(join(process.cwd(), 'out', 'js-host-cache-f1', 'filecache'));
mkdirSync(join(process.cwd(), 'out', 'js-host-cache-f1', 'filecache'), { recursive: true });

function run(): string[][] {
  const rows: string[] = [];
  // s1 memory roundtrip（上游 CacheManager.kt L15-22/L89-99）
  CacheManager.putMemory('k1', 'v1');
  rows.push('getFromMemory(k1)=' + CacheManager.getFromMemory('k1'));
  rows.push('getFromMemory(missing)=' + CacheManager.getFromMemory('missing'));
  CacheManager.deleteMemory('k1');
  rows.push('after deleteMemory(k1)=' + CacheManager.getFromMemory('k1'));
  WebCacheManager.putMemory('k1', 'v2');
  rows.push('facade.putMemory/getFromMemory=' + CacheManager.getFromMemory('k1'));
  // s2 put/get/delete（上游 L52-71/L102-131/L196-200）
  CacheManager.put('k2', 'hello');
  rows.push('get(k2)=' + CacheManager.get('k2'));
  rows.push('memory hit after put=' + CacheManager.getFromMemory('k2'));
  rows.push('get(missing2)=' + CacheManager.get('missing2'));
  CacheManager.delete('k2');
  rows.push('delete(k2) then get=' + CacheManager.get('k2'));
  WebCacheManager.put('k3', 'world');
  rows.push('facade.put/get=' + WebCacheManager.get('k3'));
  // s3 typed getters（上游 L152-186；JS 可达面值恒为字符串 → 解析语义）
  CacheManager.put('cm_n', '42');
  rows.push("getInt('42')=" + CacheManager.getInt('cm_n'));
  CacheManager.put('cm_a', 'abc');
  rows.push("getInt('abc')=" + CacheManager.getInt('cm_a'));
  rows.push('getInt(missing)=' + CacheManager.getInt('cm_missing'));
  CacheManager.put('cm_l', '9007199254740993');
  rows.push("getLong('9007199254740993')=" + CacheManager.getLong('cm_l'));
  CacheManager.put('cm_lx', 'x');
  rows.push("getLong('x')=" + CacheManager.getLong('cm_lx'));
  CacheManager.put('cm_d', '3.14');
  rows.push("getDouble('3.14')=" + CacheManager.getDouble('cm_d'));
  CacheManager.put('cm_dn', 'nan');
  rows.push("getDouble('nan')=" + CacheManager.getDouble('cm_dn'));
  CacheManager.put('cm_f', '2.5');
  rows.push("getFloat('2.5')=" + CacheManager.getFloat('cm_f'));
  CacheManager.put('cm_n', '43');
  rows.push('overwrite put 42->43 getInt=' + CacheManager.getInt('cm_n'));
  // s4 file cache（上游 L188-195 → ACache 段）
  CacheManager.putFile('fk1', 'content-1', 0);
  rows.push('putFile/getFile=' + CacheManager.getFile('fk1'));
  CacheManager.putFile('fk1', 'content-2', 0);
  rows.push('putFile overwrite=' + CacheManager.getFile('fk1'));
  rows.push('getByteArray(filekey)=' + CacheManager.getByteArray('fk1'));
  rows.push('getFile(missing)=' + CacheManager.getFile('fk_missing'));
  CacheManager.putFile('fkdel', 'x', 0);
  CacheManager.delete('fkdel');
  rows.push('delete clears file: getFile(' + CacheManager.getFile('fkdel') + ')');
  // s5 clearSourceVariables（上游 AppCacheManager L27-35，前缀逐字）
  CacheManager.putMemory('v_x', '1');
  CacheManager.putMemory('userInfo_y', '2');
  CacheManager.putMemory('loginHeader_z', '3');
  CacheManager.putMemory('sourceVariable_w', '4');
  CacheManager.putMemory('other', 'yes');
  AppCacheManager.clearSourceVariables();
  rows.push('kept(other)=' + CacheManager.getFromMemory('other'));
  rows.push('v_x cleared=' + (CacheManager.getFromMemory('v_x') === null));
  rows.push('userInfo_y cleared=' + (CacheManager.getFromMemory('userInfo_y') === null));
  rows.push('loginHeader_z cleared=' + (CacheManager.getFromMemory('loginHeader_z') === null));
  rows.push('sourceVariable_w cleared=' + (CacheManager.getFromMemory('sourceVariable_w') === null));
  // s6 LRU 淘汰（上游 L15-22 LruCache(50MB) 访问序）
  const big1 = 'a'.repeat(30 * MB);
  const big2 = 'b'.repeat(30 * MB);
  CacheManager.putMemory('big1', big1);
  CacheManager.putMemory('a', 'a1');
  CacheManager.putMemory('big2', big2);
  rows.push('big1 evicted after big2 pushes over 50MB=' + (CacheManager.getFromMemory('big1') === null));
  rows.push('big2 retained=' + (CacheManager.getFromMemory('big2') === big2));
  rows.push('putMemory refreshes recency: a retained=' + (CacheManager.getFromMemory('a') === 'a1'));
  const cuts = [4, 9, 18, 23, 28];
  const names = ['s1-memory-roundtrip', 's2-put-get-delete', 's3-typed-getters', 's4-file-cache', 's5-clear-source-variables', 's6-lru-eviction'];
  const out: string[][] = [];
  let start = 0;
  for (let i = 0; i < names.length; i++) {
    const end = i < cuts.length ? cuts[i] : rows.length;
    out.push(rows.slice(start, end));
    start = end;
  }
  return out;
}

const groups = run();
const evidence = {
  case: 'js-host-cache-f1',
  totalItems: groups.reduce((n, g) => n + g.length, 0),
  scenarios: groups.map((rows, i) => ({ scenario: ['s1-memory-roundtrip', 's2-put-get-delete', 's3-typed-getters', 's4-file-cache', 's5-clear-source-variables', 's6-lru-eviction'][i], pages: rows.map((t) => ({ text: t })) })),
};
writeFileSync(join(process.cwd(), 'out', 'js-host-cache-f1', 'actual.json'), JSON.stringify(evidence.scenarios, null, 2) + '\n');
console.log('js-host-cache-f1 actual items=' + evidence.totalItems);
