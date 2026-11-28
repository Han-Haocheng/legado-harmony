// chinese-line-breaker 的重放 harness：与 harness/Main.kt 逐场景、逐行同构。
// 驱动逻辑（切 cluster、钉死宽度、拼输出行）与 Main.kt 一一对应，被测逻辑只在 ./chineseLineBreaker.ts。
import { ChineseLineBreaker } from "./chineseLineBreaker.ts";

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function rec(scenario: string, row: string): void {
  for (const item of scenarios) {
    if (item.scenario === scenario) {
      item.pages.push({ text: row });
      return;
    }
  }
  scenarios.push({ scenario: scenario, pages: [{ text: row }] });
}

function hex4(value: number): string {
  const digits: string = "0123456789abcdef";
  return "" + digits[(value >> 12) & 0xf] + digits[(value >> 8) & 0xf] +
    digits[(value >> 4) & 0xf] + digits[value & 0xf];
}

function esc(s: string): string {
  let out: string = "";
  for (let i: number = 0; i < s.length; i = i + 1) {
    const code: number = s.charCodeAt(i);
    const c: string = s.charAt(i);
    if (c === "\"") out = out + "\\\"";
    else if (c === "\\") out = out + "\\\\";
    else if (code === 0x0a) out = out + "\\n";
    else if (code === 0x0d) out = out + "\\r";
    else if (code === 0x09) out = out + "\\t";
    else if (code < 0x20 || code === 0x7f) out = out + "\\u" + hex4(code);
    else out = out + c;
  }
  return out;
}

function isWide(codePoint: number): boolean {
  return (codePoint >= 0x4e00 && codePoint <= 0x9fff) || (codePoint >= 0x3400 && codePoint <= 0x4dbf) ||
    (codePoint >= 0xf900 && codePoint <= 0xfaff) || (codePoint >= 0x3000 && codePoint <= 0x303f) ||
    (codePoint >= 0xff00 && codePoint <= 0xffef) || (codePoint >= 0x2018 && codePoint <= 0x201d) ||
    codePoint === 0x2026 || codePoint === 0x2014;
}

function isWordSpaceLike(cluster: string): boolean {
  if (cluster.length === 0) return false;
  for (let i: number = 0; i < cluster.length; i = i + 1) {
    const code: number = cluster.charCodeAt(i);
    const spaceChar: boolean = /\p{Zs}|\p{Zl}|\p{Zp}/u.test(String.fromCharCode(code));
    const whitespace: boolean = code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d ||
      (code >= 0x1c && code <= 0x1f) ||
      (code !== 0x00a0 && code !== 0x2007 && code !== 0x202f && spaceChar);
    if (!whitespace && !spaceChar) return false;
  }
  return true;
}

function widthOf(cluster: string): number {
  if (isWordSpaceLike(cluster)) return 30;
  const codePoint: number = cluster.codePointAt(0) === undefined ? 0 : Number(cluster.codePointAt(0));
  if (isWide(codePoint)) return 100;
  if (/\p{Nd}/u.test(String.fromCodePoint(codePoint))) return 45;
  if ((codePoint >= 0x41 && codePoint <= 0x5a) || (codePoint >= 0x61 && codePoint <= 0x7a)) return 50;
  return 40;
}

function clustersOf(text: string): Array<string> {
  const out: Array<string> = [];
  let offset: number = 0;
  while (offset < text.length) {
    const codePoint: number = text.codePointAt(offset) === undefined ? 0 : Number(text.codePointAt(offset));
    const size: number = codePoint > 0xffff ? 2 : 1;
    out.push(text.substring(offset, offset + size));
    offset = offset + size;
  }
  return out;
}

function run(
  scenario: string,
  label: string,
  text: string,
  widthPx: number,
  ideographWidthPx: number = 100,
  letterSpacingPx: number = 0,
  indentCharacters: number = 0,
  firstLineWidthPx: number = 0,
): void {
  const firstWidth: number = firstLineWidthPx === 0 ? widthPx : firstLineWidthPx;
  const clusters: Array<string> = clustersOf(text);
  const widthsPx: Array<number> = [];
  for (let i: number = 0; i < clusters.length; i = i + 1) widthsPx.push(Math.fround(widthOf(clusters[i])));
  const breaker = new ChineseLineBreaker(
    clusters,
    widthsPx,
    indentCharacters,
    widthPx,
    ideographWidthPx,
    letterSpacingPx,
    firstWidth,
  );
  const ch: Array<number> = breaker.lineStarts;
  const cl: Array<number> = breaker.lineClusterStarts;
  const w: Array<number> = breaker.lineWidthsPx;
  const nonIntegral: Array<string> = [];
  for (let i: number = 0; i < w.length; i = i + 1) {
    if (w[i] !== Math.fround(Math.trunc(w[i]))) nonIntegral.push(String(i));
  }
  const widthCols: Array<string> = [];
  for (let i: number = 0; i < w.length; i = i + 1) widthCols.push(String(Math.trunc(w[i])));
  let forbidden: string = "";
  for (let i: number = 0; i < clusters.length; i = i + 1) {
    if (breaker.isForbiddenBreakAt(i)) forbidden = forbidden + (forbidden === "" ? "" : ",") + String(i);
  }
  rec(
    scenario,
    "case=" + esc(label) + " w=" + String(widthPx) + " fw=" + String(firstWidth) + " ind=" + String(indentCharacters) +
      " iw=" + String(ideographWidthPx) + " ls=" + String(letterSpacingPx) +
      " in=[" + esc(text) + "] n=" + String(breaker.lineCount) +
      " ch=" + ch.join(",") + " cl=" + cl.join(",") + " wpx=" + widthCols.join(",") +
      " nonint=" + nonIntegral.join(",") + " fb=" + forbidden,
  );
  for (let i: number = 0; i < breaker.lineCount; i = i + 1) {
    const start: number = cl[i];
    const end: number = i + 1 < cl.length ? cl[i + 1] : clusters.length;
    const inRange: boolean = start >= 0 && start <= end && end <= clusters.length;
    const body: string = inRange ? clusters.slice(start, end).join("") : "";
    const overlapped: string = inRange ? "" : " OVERLAP";
    const charEnd: number = i + 1 < ch.length ? ch[i + 1] : text.length;
    rec(
      scenario,
      "L" + String(i) + " cs=" + String(start) + " ce=" + String(end) + " ch=" + String(ch[i]) + " che=" + String(charEnd) +
        " w=" + String(Math.trunc(w[i])) + " t=[" + esc(body) + "]" + overlapped,
    );
  }
}

// s01 空输入
run("s01_empty", "empty", "", 300);
// s02 单字符
run("s02_single", "single_cjk_exact", "中", 100);
run("s02_single", "single_cjk_roomy", "中", 300);
run("s02_single", "single_latin", "a", 300);
run("s02_single", "single_space", " ", 300);
// s03 单字符超宽
run("s03_overflow_single", "single_cjk_overflow", "中", 99);
// s04 纯中文
run("s04_cjk_exact", "cjk8_w300", "中文断行测试用例", 300);
run("s04_cjk_exact", "cjk8_w250", "中文断行测试用例", 250);
run("s04_cjk_exact", "cjk8_w101", "中文断行测试用例", 101);
// s05 中英混排
run("s05_mixed", "mixed_w300", "这是一段mixed中英文text混排的例子", 300);
run("s05_mixed", "mixed_w180", "这是一段mixed中英文text混排的例子", 180);
// s06 标点避头尾
run("s06_punct", "punct_w250", "你好，世界。再见！", 250);
run("s06_punct", "punct_w300", "你好，世界。再见！", 300);
run("s06_punct", "ascii_punct", "你好,world.再见", 250);
// s07 开引号不留行尾
run("s07_opening", "opening_w250", "他说“你好”然后走了", 250);
run("s07_opening", "opening_w200", "他说“（你好）”然后走了", 200);
// s08 超长不可断 token
run("s08_long_token", "long_latin", "这是一个UnbreakableLongTokenHere结束", 300);
run("s08_long_token", "long_digits", "编号12345678901234567890结束", 300);
// s09 拉丁整词回退与开标点
run("s09_latin_word", "bracket_w250", "嗯[Energy]很大", 250);
run("s09_latin_word", "bracket_at_line_start", "[Energy]", 150);
run("s09_latin_word", "quote_word", "\"Hi,\" she said. \"Bye.\"", 150);
// s10 撇号留在单词里
run("s10_apostrophe", "apostrophe_w150", "don't stop, it's fine", 150);
run("s10_apostrophe", "apostrophe_w110", "don't stop", 110);
// s11 词间空格
run("s11_space", "space_w110", "one two three four", 110);
run("s11_space", "space_w60", "a b c", 60);
// s12 首行缩进
run("s12_indent", "indent2_w300_fw200", "中文断行测试用例", 300, 100, 0, 2, 200);
run("s12_indent", "indent0_w300_fw200", "中文断行测试用例", 300, 100, 0, 0, 200);
// s13 字距
run("s13_letter_spacing", "ls10_w300", "中文断行测试用例", 300, 100, 10, 0, 0);
run("s13_letter_spacing", "ls10_w290", "中文断行测试用例", 290, 100, 10, 0, 0);
// s14 悬挂
run("s14_hang", "hang_double_open", "中（（中", 200);
run("s14_hang", "hang_close_pair", "中好好）好", 200);
// s15 回退
run("s15_rewind", "rewind_quote", "中文“引”", 350);
run("s15_rewind", "rewind_ascii", "中文\"引\"", 350);
// s16 多段文本连续断行
run("s16_multi_paragraph", "p1_cjk", "第一段文字。", 200);
run("s16_multi_paragraph", "p2_latin", "Second paragraph here.", 200);
run("s16_multi_paragraph", "p3_mixed", "混排mixed段落。", 200);
// s17 禁断点位图
run("s17_forbidden", "fb_quotes", "“a，b”", 400);
run("s17_forbidden", "fb_consecutive_close", "a！！！！", 400);
// s18 代理对
run("s18_surrogate", "emoji_w250", "中文😀测试", 250);
run("s18_surrogate", "emoji_w150", "中文😀测试", 150);
// s19 极窄行宽
run("s19_narrow", "narrow_w100", "中文断行", 100);

process.stdout.write(JSON.stringify(scenarios));
