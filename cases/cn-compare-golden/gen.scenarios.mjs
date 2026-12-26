#!/usr/bin/env node
/**
 * gen.scenarios.mjs —— cnCompare golden 场景矩阵单源（37 场景）。
 *
 * harness/Main.kt 的场景块与 src/replay.ts 都由本文件的 SCENARIOS 派生；
 * 提交物里两边内联同一致矩阵，本脚本用于再生成与对账（node gen.scenarios.mjs --kt / --check）。
 *
 * 矩阵口径（issue #544）：多音字（读音不变式对：长安/长期、音乐/快乐、行长/银行、成都/重庆、
 * 成都/全都、什么/什锦、处理/到处）、全半角（Ａａ１＠ vs Aa1@）、繁简（傳國麵復於醜後裡），
 * 外加拼音核/声调序/中英混排/章节号/标点。引擎分歧样本（重庆vs重量、拉丁vs汉字、空格权重、
 * L1 城市表、L4 书架表）不入矩阵——双引擎实测不同号，属 C 类偏差失效范围，README 记录实测。
 */
export const SCENARIOS = [
  {
    "id": "s01_empty",
    "type": "pair",
    "a": "",
    "b": ""
  },
  {
    "id": "s02_empty_vs_char",
    "type": "pair",
    "a": "",
    "b": "阿"
  },
  {
    "id": "s04_polyphone_ca",
    "type": "pair",
    "a": "长安",
    "b": "长期"
  },
  {
    "id": "s05_polyphone_yl",
    "type": "pair",
    "a": "音乐",
    "b": "快乐"
  },
  {
    "id": "s06_polyphone_hang",
    "type": "pair",
    "a": "行长",
    "b": "银行"
  },
  {
    "id": "s07_fw_latin_A",
    "type": "pair",
    "a": "Ａ",
    "b": "A"
  },
  {
    "id": "s08_fw_latin_a",
    "type": "pair",
    "a": "ａ",
    "b": "a"
  },
  {
    "id": "s09_fw_digit",
    "type": "pair",
    "a": "１",
    "b": "1"
  },
  {
    "id": "s10_fw_at",
    "type": "pair",
    "a": "＠",
    "b": "@"
  },
  {
    "id": "s11_digit_vs_han",
    "type": "pair",
    "a": "1",
    "b": "一"
  },
  {
    "id": "s12_ts_chuan",
    "type": "pair",
    "a": "传",
    "b": "傳"
  },
  {
    "id": "s13_ts_guo",
    "type": "pair",
    "a": "国",
    "b": "國"
  },
  {
    "id": "s14_ts_mian",
    "type": "pair",
    "a": "面",
    "b": "麵"
  },
  {
    "id": "s15_ts_fu",
    "type": "pair",
    "a": "复",
    "b": "復"
  },
  {
    "id": "s16_ts_yu",
    "type": "pair",
    "a": "于",
    "b": "於"
  },
  {
    "id": "s17_ts_chou",
    "type": "pair",
    "a": "丑",
    "b": "醜"
  },
  {
    "id": "s18_ts_hou",
    "type": "pair",
    "a": "后",
    "b": "後"
  },
  {
    "id": "s19_ts_li",
    "type": "pair",
    "a": "里",
    "b": "裡"
  },
  {
    "id": "s23_tone_ma1",
    "type": "pair",
    "a": "妈",
    "b": "麻"
  },
  {
    "id": "s24_tone_ma2",
    "type": "pair",
    "a": "麻",
    "b": "马"
  },
  {
    "id": "s25_tone_ma3",
    "type": "pair",
    "a": "马",
    "b": "骂"
  },
  {
    "id": "s27_mid_dot",
    "type": "pair",
    "a": "书·名",
    "b": "书名"
  },
  {
    "id": "s28_guillemet",
    "type": "pair",
    "a": "《书名》",
    "b": "书名"
  },
  {
    "id": "s29_case",
    "type": "pair",
    "a": "abc",
    "b": "ABC"
  },
  {
    "id": "s30_ch_num",
    "type": "pair",
    "a": "第1章",
    "b": "第10章"
  },
  {
    "id": "s31_ch_num2",
    "type": "pair",
    "a": "第10章",
    "b": "第2章"
  },
  {
    "id": "s32_pinyin_bj_cd",
    "type": "pair",
    "a": "北京",
    "b": "成都"
  },
  {
    "id": "s33_polyphone_cd_cq",
    "type": "pair",
    "a": "成都",
    "b": "重庆"
  },
  {
    "id": "s35_initial_z",
    "type": "pair",
    "a": "张三",
    "b": "赵四"
  },
  {
    "id": "s36_initial_z2",
    "type": "pair",
    "a": "赵四",
    "b": "周五"
  },
  {
    "id": "s37_initial_z3",
    "type": "pair",
    "a": "周五",
    "b": "郑六"
  },
  {
    "id": "s38_full_punct",
    "type": "pair",
    "a": "：",
    "b": ":"
  },
  {
    "id": "s39_polyphone_du",
    "type": "pair",
    "a": "成都",
    "b": "全都"
  },
  {
    "id": "s40_polyphone_shi",
    "type": "pair",
    "a": "什么",
    "b": "什锦"
  },
  {
    "id": "s41_polyphone_chu",
    "type": "pair",
    "a": "处理",
    "b": "到处"
  },
  {
    "id": "L2_z_initial",
    "type": "list",
    "items": [
      "张三",
      "赵四",
      "周五",
      "郑六"
    ]
  },
  {
    "id": "L3_tone_seq",
    "type": "list",
    "items": [
      "妈",
      "麻",
      "马",
      "骂"
    ]
  }
];

function ktEscape(s) {
  let out = "";
  for (const ch of s) {
    if (ch === '"') out += '\\"';
    else if (ch === '\\') out += '\\\\';
    else out += ch;
  }
  return out;
}

export function ktLines() {
  const lines = [];
  for (const s of SCENARIOS) {
    if (s.type === "pair") {
      lines.push('        pair("' + s.id + '", "' + ktEscape(s.a) + '", "' + ktEscape(s.b) + '")');
    } else {
      lines.push('        sortedList("' + s.id + '", listOf(' + s.items.map((x) => '"' + ktEscape(x) + '"').join(", ") + '))');
    }
  }
  return lines.join("\n");
}

export function replayRows() {
  const rows = [];
  for (const s of SCENARIOS) {
    if (s.type === "pair") rows.push({ scenario: s.id, label: "cmp|[" + s.a + "]vs[" + s.b + "]" });
    else rows.push({ scenario: s.id, label: "sorted|" + s.items.join(">") });
  }
  return rows;
}

const argv = process.argv.slice(2);
if (argv.includes("--kt")) {
  process.stdout.write(ktLines() + "\n");
} else if (argv.includes("--check")) {
  process.stdout.write("scenarios=" + SCENARIOS.length + "\n");
}
