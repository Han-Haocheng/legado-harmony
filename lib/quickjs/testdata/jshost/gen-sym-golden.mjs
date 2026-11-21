import { readFileSync, writeFileSync } from 'node:fs';
const golden = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const sym = golden.filter((c) => c.fn === 'sym');
const body = JSON.stringify(sym);
const out = '/** 由 golden.json 生成（JDK oracle）：C 类对称加密的真机比对用例。 */\n' +
  "export const SYM_GOLDEN_JSON: string = '" + body.replace(/\\/g, '\\\\').replace(/'/g, "\\'") + "';\n";
writeFileSync(process.argv[3], out);
console.log('sym cases=' + sym.length + ' bytes=' + out.length);
