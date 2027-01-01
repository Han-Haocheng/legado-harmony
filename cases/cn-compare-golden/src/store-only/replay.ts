// cn-compare-golden 的重放 harness：与 harness/Main.kt 逐场景同构（行形状 cmp|… / sorted|… 一致）。
// 被测逻辑 = 产品 canonical 实现 entry/src/main/ets/utils/StringExtensions.ets#cnCompare
// （U4 落地后 BookshelfRepositoryImpl.ets 已改为复用该出口；prepare.mjs 把产品真身复制进 .tmp/tree 并钉 sha），
// 与上游 cnCompare 的「zh 拼音序 Collator」语义对应；比较结果按 sign 归一（-1/0/1）。
// 场景矩阵与 harness/Main.kt 同源（gen.scenarios.mjs），勿单边手改。
import { cnCompare } from '../.tmp/tree/entry/src/main/ets/utils/StringExtensions.ts';

interface Row {
  scenario: string;
  text: string;
}

const rows: Row[] = [];

function push(scenario: string, text: string): void {
  rows.push({ scenario: scenario, text: text });
}

function signOf(x: number): string {
  return x < 0 ? "-1" : x > 0 ? "1" : "0";
}

function esc(s: string): string {
  let out: string = "";
  for (const ch of s) {
    const cp: number = ch.codePointAt(0) === undefined ? 0 : Number(ch.codePointAt(0));
    if (cp < 0x80) out = out + ch;
    else out = out + "\\u" + cp.toString(16).padStart(4, "0");
  }
  return out;
}

function pair(scenario: string, left: string, right: string): void {
  const c: number = cnCompare(left, right);
  push(scenario, esc("cmp|[" + left + "]vs[" + right + "]|" + signOf(c)));
}

function sortedList(scenario: string, items: string[]): void {
  const sorted: string[] = items.slice().sort((x: string, y: string): number => cnCompare(x, y));
  push(scenario, esc("sorted|" + sorted.join(">")));
}


function main(): void {
        pair("s01_empty", "", "");
        pair("s02_empty_vs_char", "", "阿");
        pair("s04_polyphone_ca", "长安", "长期");
        pair("s05_polyphone_yl", "音乐", "快乐");
        pair("s06_polyphone_hang", "行长", "银行");
        pair("s07_fw_latin_A", "Ａ", "A");
        pair("s08_fw_latin_a", "ａ", "a");
        pair("s09_fw_digit", "１", "1");
        pair("s10_fw_at", "＠", "@");
        pair("s11_digit_vs_han", "1", "一");
        pair("s12_ts_chuan", "传", "傳");
        pair("s13_ts_guo", "国", "國");
        pair("s14_ts_mian", "面", "麵");
        pair("s15_ts_fu", "复", "復");
        pair("s16_ts_yu", "于", "於");
        pair("s17_ts_chou", "丑", "醜");
        pair("s18_ts_hou", "后", "後");
        pair("s19_ts_li", "里", "裡");
        pair("s23_tone_ma1", "妈", "麻");
        pair("s24_tone_ma2", "麻", "马");
        pair("s25_tone_ma3", "马", "骂");
        pair("s27_mid_dot", "书·名", "书名");
        pair("s28_guillemet", "《书名》", "书名");
        pair("s29_case", "abc", "ABC");
        pair("s30_ch_num", "第1章", "第10章");
        pair("s31_ch_num2", "第10章", "第2章");
        pair("s32_pinyin_bj_cd", "北京", "成都");
        pair("s33_polyphone_cd_cq", "成都", "重庆");
        pair("s35_initial_z", "张三", "赵四");
        pair("s36_initial_z2", "赵四", "周五");
        pair("s37_initial_z3", "周五", "郑六");
        pair("s38_full_punct", "：", ":");
        pair("s39_polyphone_du", "成都", "全都");
        pair("s40_polyphone_shi", "什么", "什锦");
        pair("s41_polyphone_chu", "处理", "到处");
        sortedList("L2_z_initial", ["张三", "赵四", "周五", "郑六"]);
        sortedList("L3_tone_seq", ["妈", "麻", "马", "骂"]);
}

interface Group {
  scenario: string;
  pages: { text: string }[];
}

function render(): string {
  const groups: Group[] = [];
  for (const row of rows) {
    let group: Group | null = null;
    for (const g of groups) {
      if (g.scenario === row.scenario) { group = g; break; }
    }
    if (group === null) {
      group = { scenario: row.scenario, pages: [] };
      groups.push(group);
    }
    group.pages.push({ text: row.text });
  }
  return JSON.stringify(groups);
}

main();
console.log(render());
