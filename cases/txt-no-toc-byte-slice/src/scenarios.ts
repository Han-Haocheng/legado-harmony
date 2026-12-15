// cases/txt-no-toc-byte-slice/src/scenarios.ts
// 场景表（两侧共用）：只描述输入，不描述期望值（期望值在 oracle.mjs 与产品实现各自算）。
export interface Scenario {
  name: string;
  charset: string;
  text: string;
  bytes: Uint8Array;
  bom: boolean;
  window: number;
  maxChars: number;
  fileStart?: number;
  fileEnd?: number;
}

function utf8(s: string): Uint8Array { return new Uint8Array(Array.from(Buffer.from(s, 'utf8'))); }

function mk(name: string, charset: string, text: string, window = 8, maxChars = 1, bom = false, fileStart?: number, fileEnd?: number): Scenario {
  return { name, charset, text, bytes: utf8(text), bom, window, maxChars, fileStart, fileEnd };
}

// 语料都用 UTF-8 字节承载；charset 字段决定 decode 与 bytesPerChar（这正是被测的换算表）。
const A = 'aaaaaaaa\nbbbbbbbb\ncccccccc\ndddddddd\neeeeeeee\nffffffff\n';
const MIX = '第一章 开端\n正文甲乙丙丁戊己庚辛壬癸\n第二章 继续\n更多内容一二三四五六七八九十\n';
const NONL = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
const TAIL = 'tail' + '\n' + 'x'.repeat(20);

export const SCENARIOS: Scenario[] = [
  mk('s01_utf8_win3_multi', 'UTF-8', A, 8, 1),
  mk('s02_utf8_win10', 'UTF-8', A, 20, 1),
  mk('s03_utf8_large_max', 'UTF-8', A, 8, 1000),
  mk('s04_utf8_bom', 'UTF-8', A, 8, 1, true),
  mk('s05_utf8_no_newline', 'UTF-8', NONL, 8, 1),
  mk('s06_utf8_tail_over100', 'UTF-8', TAIL, 10, 1),
  mk('s07_utf8_tail_under100', 'UTF-8', TAIL, 10, 50),
  mk('s08_gbk_mixed', 'GBK', MIX, 8, 1),
  mk('s09_gbk_mixed_win20', 'GBK', MIX, 20, 1),
  mk('s10_utf16_conversion', 'UTF-16', A, 8, 1),
  mk('s11_utf8_window16', 'UTF-8', A, 16, 1),
  mk('s12_empty_file', 'UTF-8', '', 8, 1),
  mk('s13_range_sub', 'UTF-8', A, 8, 1, false, 2, 40),
  mk('s14_utf8_chinese_only', 'UTF-8', MIX, 8, 1),
  mk('s15_max_chars_2', 'UTF-8', A, 8, 2),
];
