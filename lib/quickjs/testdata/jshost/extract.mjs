#!/usr/bin/env node
/** 从 JsPurePrelude.ets 抽出模板字符串里的 JS，写到 prelude.js 供 host qjs 跑。 */
import { readFileSync, writeFileSync } from 'node:fs';
const ets = process.argv[2];
const out = process.argv[3];
const src = readFileSync(ets, 'utf8');
const marker = 'export const JS_PURE_PRELUDE: string = ';
const at = src.indexOf(marker);
if (at < 0) { console.error('marker not found'); process.exit(2); }
const BT = String.fromCharCode(96);
const start = src.indexOf(BT, at + marker.length);
const end = src.lastIndexOf(BT + ';');
if (start < 0 || end < 0) { console.error('template literal not found'); process.exit(2); }
const literal = src.slice(start, end + 1);
const js = eval(literal);
writeFileSync(out, js);
console.log('prelude.js bytes=' + js.length);
