// 产品侧 actual：把 entry/src/main/ets/help/RuleComplete.ets 转成 .ts 后跑同一批输入，输出 [{scenario,pages}]
import { RuleComplete } from './RuleComplete.ts';

const rows: string[] = [];
function add(id: string, rules: string | null, pre: string | null, type: number): void {
  const result = RuleComplete.autoComplete(rules, pre, type);
  rows.push(id + '=' + (result === null ? 'null' : result));
}
add('c01', null, null, 1);
add('c02', '', null, 1);
add('c03', 'text', null, 1);
add('c04', 'text##tail', null, 1);
add('c05', 'text##tail##more', null, 1);
add('c06', '@js:var a=1', null, 1);
add('c07', '{{x}}', null, 1);
add('c08', '##abc', null, 1);
add('c09', '//div[@id=1]', null, 1);
add('c10', '//div[@id=1]', null, 2);
add('c11', '//div[@id=1]', null, 3);
add('c12', 'img@text', null, 1);
add('c13', '@css:img@text', null, 1);
add('c14', "//img[@class='a']/@text", null, 1);
add('c15', 'text', '@js:x', 1);
add('c16', 'text', '{{pre}}', 1);
add('c17', 'text', null, 9);
add('c18', 'text,{"a":1}', null, 1);
add('c19', 'class.name.0@href', null, 2);
const out = [{ scenario: 'autoComplete', pages: rows.map((text) => ({ text })) }];
process.stdout.write(JSON.stringify(out) + '\n');
