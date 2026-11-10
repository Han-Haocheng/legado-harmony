// 场景数据单一来源：生成 src/Cases.kt（Kotlin golden harness）与 ts/Cases.ts（TS 重放）。
// 两侧读同一份记录，避免「Kotlin 场景与 TS 场景悄悄漂移」。
//
// 记录字段：kind/id/a/b/n/m/list。各 kind 用到的字段见 ts/ChapterLocator.ts 的 replay 分支。
// 运行：node data/gen-cases.mjs（在 batch1 目录下）

import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const caseRoot = join(here, '..');

const rec = (kind, id, a = '', b = '', n = 0, m = 0, list = []) => ({ kind, id, a, b, n, m, list });

const records = [];

// ---------------------------------------------------------------------------
// 语料
// ---------------------------------------------------------------------------

// 30 个 CJK 字符，用于构造 0.96 阈值边界（交集/并集 = 24/25、25/26、24/26 …）
const CJK30 = [...'甲乙丙丁戊己庚辛壬癸子丑寅卯辰巳午未申酉戌亥天地玄黄宇宙洪荒'];
const chars25 = CJK30.slice(0, 25).join('');
const chars26 = CJK30.slice(0, 26).join('');
const chars24 = CJK30.slice(0, 24).join('');

// n 章：第1章 标题1 … 第n章 标题n
const numToc = (n) => Array.from({ length: n }, (_, i) => '第' + (i + 1) + '章 标题' + (i + 1));
// n 章，正文名统一为 label（纯名相同 → Jaccard 1.0）。unrelated=true 时用互不相同的短名
const flatToc = (n, label) => Array.from({ length: n }, (_, i) => '第' + (i + 1) + '章 ' + label);

// ---------------------------------------------------------------------------
// locate：getDurChapter(Int, String?, List<BookChapter>, Int)
// ---------------------------------------------------------------------------

// 精确标题、章节数不变 → 同名同位置
records.push(rec('locate', 'l01_exact_same_size', '第6章 标题6', '', 5, 10, numToc(10)));

// 前面插入 2 章（无「第N章」前缀），标题精确命中后位置变成 7
records.push(rec('locate', 'l02_inserted_front', '第6章 标题6', '', 5, 10,
  ['序章 前言', '楔子 引子', ...numToc(10)]));

// 序号兜底：新目录纯名统一「完」，与旧纯名「少年」零相似 → 只能靠第 6 章
records.push(rec('locate', 'l03_number_fallback', '第6章 少年', '', 5, 12,
  Array.from({ length: 12 }, (_, i) => '第' + (i + 1) + '章 完')));

// 比例换算：旧 200 章 → 新 300 章。durIndex = 100*200/300 = 66，窗口 [56,110]，
// 纯名全为「少年」（Jaccard 1.0）→ 取窗口首个 56（不按比例会得到 90）
records.push(rec('locate', 'l04_ratio_window_shift', '第101章 少年', '', 100, 200, flatToc(300, '少年')));

// 比例换算 + 窗口右端收敛：179*200/300 = 119，窗口 [109,119] → 109
records.push(rec('locate', 'l05_ratio_clamp_end', '第180章 少年', '', 179, 200, flatToc(300, '少年')));

// 阈值边界：25/26 = 0.9615 > 0.96 → 命中（若实现做了两位四舍五入得 0.96 就会失败）
records.push(rec('locate', 'l06_jaccard_25of26', '第11章 ' + chars25, '', 10, 30,
  Array.from({ length: 30 }, (_, i) => '第' + (i + 1) + '章 ' + (i === 12 ? chars26 : '无关'))));

// 24/26 = 0.923 < 0.96 → 名称失败，退回序号兜底（第 11 章在 index 10）
records.push(rec('locate', 'l07_jaccard_below_then_number', '第11章 ' + chars24 + '宇宙', '', 10, 30,
  numToc(30)));

// 窗口外：精确标题在 index 30，但窗口 [0,12] → 忽略；序号 31 不在窗口内 → 回落到旧 index
records.push(rec('locate', 'l08_window_outside', '第31章 少年', '', 2, 40,
  Array.from({ length: 40 }, (_, i) => '第' + (i + 1) + '章 ' + (i === 30 ? '少年' : '无关'))));

// 窗口内：同一列表，旧 index 30 → 窗口 [20,40] 覆盖 index 30 → 精确命中
records.push(rec('locate', 'l09_window_inside', '第31章 少年', '', 30, 40,
  Array.from({ length: 40 }, (_, i) => '第' + (i + 1) + '章 ' + (i === 30 ? '少年' : '无关'))));

// 空标题：跳过名称与序号，回落 min(size-1, 5)
records.push(rec('locate', 'l10_empty_title', '', '', 5, 100, numToc(120)));

// oldDurChapterIndex <= 0 → 直接 0（哪怕标题精确命中）
records.push(rec('locate', 'l11_zero_index', '第1章 标题1', '', 0, 10, numToc(10)));
records.push(rec('locate', 'l12_negative_index', '第1章 标题1', '', -3, 10, numToc(10)));

// 新目录为空 → 原样返回旧 index
records.push(rec('locate', 'l13_empty_list', '第8章 标题8', '', 7, 100, []));

// 纯数字标题：getChapterNum 无 第N章/分隔符 → -1，名称也匹配不上 → 回落
records.push(rec('locate', 'l14_pure_numeric_title', '12', '', 6, 20, numToc(20)));
records.push(rec('locate', 'l15_fullwidth_numeric_title', '１２', '', 6, 20, numToc(20)));

// 中文数字章节号：旧标题「第十二章」纯名保留（结尾保护），序号 12 → index 11
records.push(rec('locate', 'l16_chinese_num_title', '第十二章', '', 4, 30, flatToc(30, '无关')));

// 旧标题被剥成空串（第1章. → 纯名 ""）：跳过名称循环，只走序号 → index 0
records.push(rec('locate', 'l17_strip_to_empty', '第1章.', '', 4, 30, flatToc(30, '无关')));

// 重复标题：index 3 与 8 同名，窗口内取第一个（严格 > 才替换）
records.push(rec('locate', 'l18_duplicate_titles', '第4章 重复', '', 5, 20,
  numToc(20).map((t, i) => (i === 3 || i === 8) ? '第4章 重复' : t)));

// 相似度择优：index 0 只有 0.52，index 6 是 1.0 → 取 6
records.push(rec('locate', 'l19_best_sim_not_first', '第4章 ' + chars25, '', 3, 10,
  Array.from({ length: 10 }, (_, i) => '第' + (i + 1) + '章 ' +
    (i === 0 ? CJK30.slice(0, 13).join('') : i === 6 ? chars25 : '无关'))));

// oldChapterListSize == 0 → durIndex 直接取旧 index（不做比例换算）
records.push(rec('locate', 'l20_old_size_zero', '第51章 标题51', '', 50, 0, numToc(120)));

// 比例换算整除截断：99*100/120 = 82（不是 82.5），窗口 [72,109] 内精确命中 index 99
records.push(rec('locate', 'l21_ratio_int_division', '第100章 标题100', '', 99, 100, numToc(120)));

// 阈值边界：24/25 = 0.96 恰好不满足 > 0.96 → 名称失败，序号 11 兜底 → index 10
records.push(rec('locate', 'l22_threshold_exactly_096', '第11章 ' + chars24, '', 10, 30, numToc(30)));

// 中文数字旧标题 + 阿拉伯新目录：纯名都是「标题60」→ Jaccard 1.0 → index 59
records.push(rec('locate', 'l23_chinese_old_arabic_new', '第六十章 标题60', '', 55, 100, numToc(100)));

// 旧标题为 null（Kotlin 可空形参）
records.push(rec('locate_null', 'l24_null_title', '', '', 5, 100, numToc(120)));

// ---------------------------------------------------------------------------
// book：getDurChapter(Book, List<BookChapter>) 重载
// ---------------------------------------------------------------------------
records.push(rec('book', 'b01_normal', '第6章 标题6', '', 5, 10, numToc(10)));
records.push(rec('book', 'b02_zero_index', '第1章 标题1', '', 0, 10, numToc(10)));
records.push(rec('book', 'b03_null_title', '', '', 5, 10, numToc(10)));

// ---------------------------------------------------------------------------
// name：formatBookName
// ---------------------------------------------------------------------------
const names = [
  '书名 作者：张三',
  '书名作者张三',
  '书名 作 者:张三',
  '书名 某某 著',
  '书名 作者：张三 著',
  '书名 张三 著 ',
  '书名\u00A0作者：张三',
  '书名\u3000作者：张三',
  '  书名  ',
  '书名\u001F',
  '书名\u007F',
  '书名\u00A0',
  '书名 某某著',
  '作者：张三',
  'A 作 者 B',
  '书名（全本） 作者：张三',
  '书名 著',
  '',
  '  ',
  '书名 作者',
];
names.forEach((v, i) => records.push(rec('name', 'n' + String(i + 1).padStart(2, '0') + '_name', v)));

// ---------------------------------------------------------------------------
// author：formatBookAuthor
// ---------------------------------------------------------------------------
const authors = [
  '作者：张三',
  '作 者 : 张三',
  '张三 著',
  '张三著',
  '作者：张三 著',
  '  作者：张三',
  'ABC',
  '作者：',
  '作者',
  '张三\u00A0著',
  '',
  '作者：张三（著）',
];
authors.forEach((v, i) => records.push(rec('author', 'a' + String(i + 1).padStart(2, '0') + '_author', v)));

// ---------------------------------------------------------------------------
// chapnum：getChapterNum
// ---------------------------------------------------------------------------
const chapnums = [
  '第一章', '第1章', '第１２章', '第 1 章', '第\u00A0一章', '第\u3000一章',
  '第两百零五章', '第壹佰贰拾回', '第〇章', '第一百章', '第一千零一章',
  '1. 少年', '1.少年', '1.5 少年', '10、11、12 少年', '12、13',
  '第12话', '第12集', '第12篇', '第12节', '序章', '第99999999999章', '第-1章',
  '第1.5章', '第十二卷', '第贰拾回', '第万章', '第十百章', '　第1章　',
  '第１章', '第1章 ', '第十二章 少年', '第0012章', '第１２３４５６７８９０章',
  '\uFEFF第3章', '第3章节', '第一百二十三章', '第两章', '第廿章', '第1章 少年',
];
chapnums.forEach((v, i) => records.push(rec('chapnum', 'c' + String(i + 1).padStart(2, '0') + '_num', v)));
records.push(rec('chapnum_null', 'c_null_num'));

// ---------------------------------------------------------------------------
// pure：getPureChapterName
// ---------------------------------------------------------------------------
const pures = [
  '第一章 少年', '第1章少年', '第一章', '【第一章 少年】', '第一章【少年】',
  '第一章 （上）', '1. 少年', '12 少年', '第一章 少年！', '第一章 少年A_B',
  '第一章 少年 12', '第一章 𠀀𠀁', '第一章 😀', '第一章 \u9FEF', '第一章 \u9FF0',
  '第一章 \u3400', '第一章 \u2A6DF', '第一章 \u2A6E0', '第一章 \u200B少年',
  '第一章\u200B', '第3卷 少年', '第三部 少年', '（全本）第一章 少年',
  '第一章 少年（完）', '〖第一章 少年〗', '〔第一章 少年〕', '《第一章 少年》',
  '[第一章 少年]', '(第一章 少年)', '{第一章 少年}', '', '　', '第12章',
  '第12章 少年 第13章', '少年 第一章', '1、少年', '第1章 ',
];
pures.forEach((v, i) => records.push(rec('pure', 'p' + String(i + 1).padStart(2, '0') + '_pure', v)));
records.push(rec('pure_null', 'p_null_pure'));

// ---------------------------------------------------------------------------
// f2h：fullToHalf
// ---------------------------------------------------------------------------
const f2h = [
  'ＡＢＣ１２３', '　', '～', '！', 'ａｚＺ', '日本語ＡＢ', '𠀀', '', '０',
  '\uFF61', '\uFF5E', '\u3000a\u3000', 'ｶﾀｶﾅ',
];
f2h.forEach((v, i) => records.push(rec('f2h', 'f' + String(i + 1).padStart(2, '0') + '_f2h', v)));

// ---------------------------------------------------------------------------
// chn：chineseNumToInt
// ---------------------------------------------------------------------------
const chns = [
  '一', '十', '一零二五', '一千零二十五', '一千二', '一万零一', '两', '两百', '十二',
  '三千五', '九亿', '十亿', 'abc', '一百二十三', '壹佰贰拾叁', '〇', '零', '万', '亿',
  '一万亿', '9', '', '一二三', '一千二百万', '二十', '百', '千万',
  '一万二千三百四十五', '两亿三千万', '一千零一',
];
chns.forEach((v, i) => records.push(rec('chn', 'h' + String(i + 1).padStart(2, '0') + '_chn', v)));

// ---------------------------------------------------------------------------
// s2i：stringToInt
// ---------------------------------------------------------------------------
const s2i = [
  '123', ' 12 ', '１２３', 'abc', '2147483648', '第1章', '12\u00A0', '12\u3000',
  '', '+5', '-5', '0', '007', '1e3', '１２', '9999999999999999999999', '12 34',
];
s2i.forEach((v, i) => records.push(rec('s2i', 's' + String(i + 1).padStart(2, '0') + '_s2i', v)));
records.push(rec('s2i_null', 's_null_s2i'));

// ---------------------------------------------------------------------------
// jac：JaccardSimilarity（直接对拍，含 0.96 边界与 UTF-16 语义）
// ---------------------------------------------------------------------------
const jacs = [
  ['', ''],
  ['', 'a'],
  ['a', ''],
  ['abc', 'abd'],
  [chars25, chars26],          // 25/26 = 0.9615…
  [chars24, chars26],          // 24/26 = 0.923…
  [chars24, chars25],          // 24/25 = 0.96 恰好
  ['aab', 'ab'],
  ['\uD835\uDD4F', '\uD835\uDD50'],
  [' ', '\u00A0'],
  ['第一章少年', '第二章少年'],
  ['少年', '少年'],
  ['甲乙丙丁', '甲丙'],
  ['𠀀', '𝐀'],
  ['\uD835\uDD4F', '\uD835'],
  ['少年', '少女'],
  ['一二三', '三二一'],
  ['', '\uD840'],
  ['😀', '😁'],
  ['abcabc', 'abc'],
  ['甲乙丙丁戊', '甲乙丙丁戊己庚辛'],
];
jacs.forEach((pair, i) => records.push(rec('jac', 'j' + String(i + 1).padStart(2, '0') + '_jac', pair[0], pair[1])));

// ---------------------------------------------------------------------------
// 输出
// ---------------------------------------------------------------------------

// Kotlin 源码字面量：全部非 ASCII 与特殊字符都转成 \\uXXXX，生成文件保持纯 ASCII。
function ktStr(s) {
  let out = '"';
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c === 0x22) out += '\\"';
    else if (c === 0x5c) out += '\\\\';
    else if (c === 0x24) out += '\\$';
    else if (c === 0x0a) out += '\\n';
    else if (c === 0x0d) out += '\\r';
    else if (c === 0x09) out += '\\t';
    else if (c >= 0x20 && c <= 0x7e) out += s.charAt(i);
    else out += '\\u' + c.toString(16).toUpperCase().padStart(4, '0');
  }
  return out + '"';
}

function ktList(list) {
  return list.length === 0 ? 'emptyList()' : 'listOf(' + list.map(ktStr).join(', ') + ')';
}

const ktLines = [];
ktLines.push('// 由 data/gen-cases.mjs 生成，勿手改。');
ktLines.push('package bookhelpcase');
ktLines.push('');
ktLines.push('object Cases {');
ktLines.push('    class Rec(');
ktLines.push('        val kind: String,');
ktLines.push('        val id: String,');
ktLines.push('        val a: String,');
ktLines.push('        val b: String,');
ktLines.push('        val n: Int,');
ktLines.push('        val m: Int,');
ktLines.push('        val list: List<String>');
ktLines.push('    )');
ktLines.push('');
ktLines.push('    val records: List<Rec> = listOf(');
for (const r of records) {
  ktLines.push('        Rec(' + [ktStr(r.kind), ktStr(r.id), ktStr(r.a), ktStr(r.b), String(r.n), String(r.m), ktList(r.list)].join(', ') + '),');
}
ktLines.push('    )');
ktLines.push('}');
ktLines.push('');
writeFileSync(join(caseRoot, 'src', 'Cases.kt'), ktLines.join('\n'), 'utf8');

const tsLines = [];
tsLines.push('// 由 data/gen-cases.mjs 生成，勿手改。');
tsLines.push('');
tsLines.push('export class Rec {');
tsLines.push('  kind: string = \'\';');
tsLines.push('  id: string = \'\';');
tsLines.push('  a: string = \'\';');
tsLines.push('  b: string = \'\';');
tsLines.push('  n: number = 0;');
tsLines.push('  m: number = 0;');
tsLines.push('  list: string[] = [];');
tsLines.push('}');
tsLines.push('');
tsLines.push('function rec(kind: string, id: string, a: string, b: string, n: number, m: number, list: string[]): Rec {');
tsLines.push('  const r: Rec = new Rec();');
tsLines.push('  r.kind = kind;');
tsLines.push('  r.id = id;');
tsLines.push('  r.a = a;');
tsLines.push('  r.b = b;');
tsLines.push('  r.n = n;');
tsLines.push('  r.m = m;');
tsLines.push('  r.list = list;');
tsLines.push('  return r;');
tsLines.push('}');
tsLines.push('');
tsLines.push('export const records: Rec[] = [');
for (const r of records) {
  tsLines.push('  rec(' + [JSON.stringify(r.kind), JSON.stringify(r.id), JSON.stringify(r.a), JSON.stringify(r.b), String(r.n), String(r.m), '[' + r.list.map((s) => JSON.stringify(s)).join(', ') + ']'].join(', ') + '),');
}
tsLines.push('];');
tsLines.push('');
writeFileSync(join(caseRoot, 'ts', 'Cases.ts'), tsLines.join('\n'), 'utf8');

console.log('records=' + records.length);
const byKind = new Map();
for (const r of records) byKind.set(r.kind, (byKind.get(r.kind) ?? 0) + 1);
for (const [k, v] of [...byKind.entries()].sort()) console.log('  ' + k + '=' + v);
