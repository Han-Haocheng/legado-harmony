import { createHash } from 'node:crypto';
import { writeFileSync } from 'node:fs';

function canonical(o) {
  if (o === null || typeof o !== 'object') return JSON.stringify(o);
  if (Array.isArray(o)) return '[' + o.map(canonical).join(',') + ']';
  return '{' + Object.keys(o).sort().map((k) => JSON.stringify(k) + ':' + canonical(o[k])).join(',') + '}';
}
const layout = {
  note: '分页门禁的布局输入锁：任何影响分页结果的常量改动都必须同步改这里并重算 signature；signature 不符 = 夹具被改过。',
  defaults: {
    chapterTitle: '标题',
    viewportWidthPx: 40, viewportHeightPx: 45,
    paddingLeftPx: 0, paddingTopPx: 0, paddingRightPx: 0, paddingBottomPx: 5,
    lineHeightPx: 20, baselineOffsetPx: 15,
    paragraphSpacingPx: 0, columnCount: 1,
    fontSizePx: 10, uniformTextWidthPx: 20,
    enWordWidthPx: 8, enSpaceWidthPx: 5,
  },
  scenarios: {
    s1_cn_basic: { text: '一二三四五六七八九十', overrides: {} },
    s2_cn_punct: { text: '天地玄黄，宇宙洪荒。日月盈昃，辰宿列张。', overrides: {} },
    s3_en_words: { text: 'the quick brown fox jumps over lazy dog', widthKind: 'en', overrides: {} },
    s4_para_spacing: { text: '第一段文字内容比较长一些', blocks: 2, overrides: { paragraphSpacingPx: 6 } },
    s5_indent: { text: '缩进测试文字内容一二三四五六', indent: 2, overrides: {} },
    s6_center: { text: '居中对齐的文字内容', alignment: 'CENTER', overrides: {} },
    s7_columns2: { text: '双栏排版测试文字内容一二三四五六七八', overrides: { viewportWidthPx: 80, columnCount: 2 } },
    s8_letter_spacing: { text: '字间距测试文字内容', letterSpacingPx: 1.5, overrides: {} },
    s9_blocks: { text: '块一文字', blocks: 2, blankLine: true, overrides: {} },
    s10_exact_fit: { text: '一二三四五六七八', overrides: {} },
    s11_stress_phone: { stress: true, big: { widthPx: 360, heightPx: 640, lineHeightPx: 30, columnCount: 1, paddingPx: 20 } },
    s12_stress_pad: { stress: true, big: { widthPx: 1080, heightPx: 2400, lineHeightPx: 56, columnCount: 1, paddingPx: 40 } },
    s13_stress_2col: { stress: true, big: { widthPx: 800, heightPx: 1200, lineHeightPx: 40, columnCount: 2, paddingPx: 24 } },
    s14_stress_tiny: { stress: true, big: { widthPx: 200, heightPx: 300, lineHeightPx: 24, columnCount: 1, paddingPx: 10 } },
    s15_stress_paras: { paras: true, big: { widthPx: 360, heightPx: 640, lineHeightPx: 30, columnCount: 1, paddingPx: 20 } },
    s16_stress_punct: { punct: true, big: { widthPx: 360, heightPx: 640, lineHeightPx: 30, columnCount: 1, paddingPx: 20 } },
  },
  stress: {
    alphabet: '天地玄黄宇宙洪荒日月盈昃辰宿列张寒来暑往秋收冬藏',
    bigLength: 2000, paraCount: 12, paraLength: 180, punctBaseLength: 600, punctEvery: 7,
    widthFormula: '8 + ((i * 37) % 13)',
  },
};
const sig = 'sha256:' + createHash('sha256').update(canonical(layout)).digest('hex');
writeFileSync(import.meta.dirname + '/layout.json', JSON.stringify({ signature: sig, ...layout }, null, 1) + '\n');
console.log('layout.json signature=' + sig);
