// 产品侧 actual：AnalyzeByJSonPath 最小 JSONPath 子集重放（12 向量）。
// golden 向量出处：上游 jsonpath 库语义 + Goal #183 P2 排期（README §2）。
import { AnalyzeByJSonPath } from './AnalyzeByJSonPath.ts';
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';

const doc = { a: { b: ['v0', 'v1'] }, num: 42, flag: true, list: [1, 2],
  strs: ['a', 'b'], mixed: [1, { x: 2 }], arr: ['x', 'y'], obj: { k: 'v' }, 'quoted key': 'qk' };

function rows(): string[][] {
  const p = new AnalyzeByJSonPath(doc as Object);
  const s1 = ['$.a.b[0]=' + String(p.getString('$.a.b[0]'))];
  const s2 = ['$.x.y.missing=' + JSON.stringify(p.getString('$.x.y.missing'))];
  const s3 = ['whole doc=' + String(p.getString('$') !== null)];
  const s4 = ['$[\'quoted key\']="' + String(p.getString("$['quoted key']")) + '"'];
  const s5 = ['$.num=' + String(p.getString('$.num')) + '|$.flag=' + String(p.getString('$.flag'))];
  const s6 = ['$.list=' + String(p.getString('$.list'))];
  const s7 = ['getStringList strs=' + JSON.stringify(p.getStringList('$.strs')) + '|mixed=' + JSON.stringify(p.getStringList('$.mixed'))];
  const s8 = ['getList arr len=' + String(p.getList('$.arr').length)];
  const s9 = ['getObject obj=' + JSON.stringify(p.getObject('$.obj'))];
  const s10: string[] = [];
  try {
    p.getString('$.a..b');
    s10.push('unsupported threw=NO-THROW');
  } catch (e) {
    s10.push('unsupported threw name=' + String((e as Error).name));
  }
  return [s1, s2, s3, s4, s5, s6, s7, s8, s9, s10];
}

const names = ['s1-index', 's2-missing-null', 's3-root-doc', 's4-quoted-key', 's5-scalar-stringify',
  's6-list-as-json', 's7-string-list', 's8-get-list', 's9-get-object', 's10-unsupported'];
const groups: string[][] = rows();
const evidence = {
  case: 'js-jsonpath-p2',
  totalItems: groups.reduce((n: number, g: string[]) => n + g.length, 0),
  scenarios: groups.map((r: string[], i: number) => ({ scenario: names[i], pages: r.map((t: string) => ({ text: t })) })),
};
writeFileSync(join(process.cwd(), 'out', 'js-jsonpath-p2', 'actual.json'), JSON.stringify(evidence.scenarios, null, 2) + '\n');
console.log('js-jsonpath-p2 actual items=' + evidence.totalItems);
