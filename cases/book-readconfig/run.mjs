#!/usr/bin/env node
/**
 * case: book-readconfig —— Book 成员访问器与 ReadConfig 懒建（上游 Book.kt:179-383）
 *
 * 机制：把产品 Book.ets 及其 5 个依赖复制成 .ts 后由 Node 执行（只证明 ETS 语义等价）。
 * @kit.ArkTS 是平台模块：Charsets.ets 只在函数体内用 util.TextDecoder，这里给一个空壳 stub，
 * 断言不触发解码路径 —— 属本 case 的受限替身（可证：Book/ReadConfig 语义；失效：任何真实解码调用）。
 *
 * 用法：node cases/book-readconfig/run.mjs [--json] [--update]
 */
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = join(here, '..', '..');
const tmp = join(here, '.tmp');
const outDir = join(repoRoot, 'out', 'book-readconfig');
const args = process.argv.slice(2);
const asJson = args.includes('--json');
const update = args.includes('--update');

const STAGE = [
  ['entry/src/main/ets/data/entities/Book.ets', 'Book.ts', [
    ["'../../common/Constants'", "'./Constants.ts'"],
    ["'../../constant/BookType'", "'./BookType.ts'"],
    ["'../../constant/PageAnim'", "'./PageAnim.ts'"],
    ["'../../utils/Charsets'", "'./Charsets.ts'"],
    ["'../../utils/MD5Utils'", "'./MD5Utils.ts'"]
  ]],
  ['entry/src/main/ets/common/Constants.ets', 'Constants.ts', []],
  ['entry/src/main/ets/constant/BookType.ets', 'BookType.ts', []],
  ['entry/src/main/ets/constant/PageAnim.ets', 'PageAnim.ts', []],
  ['entry/src/main/ets/utils/Charsets.ets', 'Charsets.ts', [["'@kit.ArkTS'", "'./kitArkTs.ts'"]]],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'MD5Utils.ts', []]
];

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是 runner 模式（无 prepare stage），
// 故 pin 断言放在 runner 入口最先执行；产品漂移即本 case 需复跑，直接 fail-closed 退 2。
function failPins(msg) { process.stderr.write("pin(book-readconfig): " + msg + "\n"); process.exit(2); }
assertProductPins({
  selfRoot: repoRoot,
  caseDir: here,
  fail: failPins,
  pins: [
    ['entry/src/main/ets/data/entities/Book.ets',
     'a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581'],
    ['entry/src/main/ets/common/Constants.ets',
     'a5f1168a08cf8670f574c6c31d7af0626d517bad8a789c9ce35acbd5a2a15933'],
    ['entry/src/main/ets/constant/BookType.ets',
     'f853a801d14dcd60d014e4dbb4def6523b98b2e1370ca226a38e50d57526332b'],
    ['entry/src/main/ets/constant/PageAnim.ets',
     '0b557b05864d8915f71362067bd2f5df6a6a2c315ee1fe3272dff243cb7e3f40'],
    ['entry/src/main/ets/utils/Charsets.ets',
     'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/utils/MD5Utils.ets',
     'a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54'],
  ],
});

/** strip-only 模式不支持 enum（node v26 ERR_UNSUPPORTED_TYPESCRIPT_SYNTAX），这里把纯数值 enum 展开成常量对象 */
function deEnum(text) {
  return text.replace(/export enum (\w+) \{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//'))
      .map((line) => {
        const parts = line.split('=').map((part) => part.trim());
        return parts[0] + ': ' + (parts.length > 1 ? parts[1] : 'undefined');
      });
    return 'export const ' + name + ' = { ' + entries.join(', ') + ' };';
  });
}

function stage() {
  rmSync(tmp, { recursive: true, force: true });
  mkdirSync(tmp, { recursive: true });
  for (const [rel, name, rewrites] of STAGE) {
    let text = readFileSync(join(repoRoot, rel), 'utf8');
    for (const [from, to] of rewrites) text = text.split(from).join(to);
    if (text.includes('export enum ')) text = deEnum(text);
    writeFileSync(join(tmp, name), text);
  }
  writeFileSync(join(tmp, 'kitArkTs.ts'), 'export const util: any = {};\n');
}

const items = [];
function item(id, actual, expected) {
  items.push({ id, ok: JSON.stringify(actual) === JSON.stringify(expected), actual, expected });
}

/**
 * 形态断言：期望值本身随时间/宿主环境变化，无法写成 golden 固定值。
 * 仍记为 item 并参与 ok/failed 判定（该路径不得静默丢弃），但因带 form 标记不进 expectedItems，
 * 因此既不写入 golden.json、也不参与 drift 比对。
 */
function formItem(id, actual, pattern) {
  items.push({ id, ok: pattern.test(String(actual)), actual, form: pattern.source });
}

function todayString() {
  const now = new Date();
  const pad = (v) => (v < 10 ? '0' + v : '' + v);
  return pad(now.getFullYear()) + '-' + pad(now.getMonth() + 1) + '-' + pad(now.getDate());
}

async function main() {
  stage();
  const { Book, ReadConfig } = await import(pathToFileURL(join(tmp, 'Book.ts')).href);

  // S1 懒建：null backing 上 setPlayMode(1) 后 readConfig 非空且 getPlayMode()===1（上游 Book.kt:197-204 + :225-231）
  {
    const book = new Book();
    item('S1:backing-null', book.readConfig, null);
    book.setPlayMode(1);
    item('S1:backing-created', book.readConfig instanceof ReadConfig, true);
    item('S1:roundtrip', book.getPlayMode(), 1);
    item('S1:other-default', book.getAudioGain(), 0);
  }

  // S2 音频四件套（:207-241）
  {
    const book = new Book();
    book.setOpenCredits(5);
    book.setCloseCredits(6);
    book.setAudioGain(-300);
    item('S2:credits', [book.getOpenCredits(), book.getCloseCredits()], [5, 6]);
    item('S2:gain', book.getAudioGain(), -300);
  }

  // S3 阅读配置组（:242-273）
  {
    const book = new Book();
    book.setReverseToc(true);
    book.setUseReplaceRule(false);
    book.setReSegment(true);
    item('S3:trio', [book.getReverseToc(), book.getUseReplaceRule(true), book.getReSegment()], [true, false, true]);
  }

  // S4 pageAnim（:274-293）：null → 文本书全局 0；自定义 → 原值；负值 → 回落 0；图片书 → 3(scrollPageAnim)
  {
    const a = new Book();
    item('S4:default-text', a.getPageAnim(), 0);
    a.setPageAnim(7);
    item('S4:set', a.getPageAnim(), 7);
    a.setPageAnim(-2);
    item('S4:negative', a.getPageAnim(), 0);
    const b = new Book();
    b.type = 0b1000000;
    item('S4:image-scroll', b.getPageAnim(), 3);
    const c = new Book();
    c.setImageStyle('crop');
    c.setTtsEngine('sys');
    item('S4:style-tts', [c.getImageStyle(), c.getTtsEngine()], ['crop', 'sys']);
  }

  // S5 模拟阅读组（:312-362）
  {
    const book = new Book();
    book.totalChapterNum = 100;
    book.durChapterIndex = 10;
    item('S5:not-sim-start-chapter', book.getStartChapter(), 10);
    item('S5:not-sim-simulated', book.simulatedTotalChapterNum(), 100);
    book.setReadSimulating(true);
    book.setStartChapter(0);
    book.setDailyChapters(3);
    // today 分支：宿主当天日期会变（旧 golden 曾冻结成 2026-12-03 随后逐日漂移），
    // 日期值不进 golden，只做形态断言；该路径仍被断言到（不静默丢弃）。
    book.setStartDate(todayString());
    item('S5:simulated-today', book.simulatedTotalChapterNum(), 3);
    formItem('S5:today-form', book.getStartDate(), /^\d{4}-\d{2}-\d{2}$/);
    // 确定性落点：起始日期固定后 getStartDate() 不随宿主日期漂移。
    book.setStartDate('2020-01-01');
    item('S5:start-date', book.getStartDate(), '2020-01-01');
    book.totalChapterNum = 5;
    item('S5:clamp', book.simulatedTotalChapterNum(), 5);
    book.setTranslationMode(true);
    item('S5:translation', book.getTranslationMode(), true);
  }

  // S6 unread / delTag / display / realAuthor / folderName（:179-185、:364-383）
  {
    const book = new Book();
    book.totalChapterNum = 10;
    book.durChapterIndex = 4;
    item('S6:unread', book.getUnreadChapterNum(), 5);
    book.config.delTag = 3;
    item('S6:deltag-hit', book.getDelTag(2), true);
    item('S6:deltag-miss', book.getDelTag(4), false);
    book.author = '作者：张三';
    item('S6:real-author', book.getRealAuthor(), '张三');
    book.coverUrl = 'c1';
    item('S6:cover-fallback', book.getDisplayCover(), 'c1');
    book.customCoverUrl = 'c2';
    item('S6:cover-custom', book.getDisplayCover(), 'c2');
    book.intro = 'i1';
    item('S6:intro-fallback', book.getDisplayIntro(), 'i1');
    book.name = '很长的书名0123456789';
    const folder = book.getFolderName();
    item('S6:folder-len', folder.length, 25);
    item('S6:folder-prefix', folder.substring(0, 9), '很长的书名0123');
    item('S6:folder-cached', book.getFolderName() === folder, true);
  }

  const goldenPath = join(here, 'golden.json');
  const expectedItems = items.filter((i) => i.form === undefined).map(({ id, expected }) => ({ id, expected }));
  if (update) {
    writeFileSync(goldenPath, JSON.stringify(expectedItems, null, 2) + '\n');
  } else if (!existsSync(goldenPath)) {
    // fail-closed：golden 缺失一律显式报错退 2，禁止静默重冻（否则噪声会被当成基线）。
    process.stderr.write('golden missing: ' + goldenPath + '\n' +
      'reason: 本 case 不静默重冻；确认要冻结基线请显式跑 --update\n');
    process.exit(2);
  }
  const golden = JSON.parse(readFileSync(goldenPath, 'utf8'));
  const goldenMap = new Map(golden.map((e) => [e.id, e.expected]));
  const drift = [];
  for (const e of expectedItems) {
    if (!goldenMap.has(e.id)) drift.push('golden missing ' + e.id);
    else if (JSON.stringify(goldenMap.get(e.id)) !== JSON.stringify(e.expected)) drift.push('golden drift ' + e.id);
  }
  mkdirSync(outDir, { recursive: true });
  writeFileSync(join(outDir, 'actual.json'), JSON.stringify(items, null, 2) + '\n');
  const failed = items.filter((i) => !i.ok);
  const pass = failed.length === 0 && drift.length === 0;
  const summary = {
    pass,
    counts: { ran: items.length, pass: items.length - failed.length, fail: failed.length, drift: drift.length },
    evidence: join(outDir, 'actual.json'),
    failures: failed.slice(0, 10),
    drift: drift.slice(0, 10)
  };
  writeFileSync(join(outDir, 'evidence.json'), JSON.stringify(summary, null, 2) + '\n');
  console.log(asJson ? JSON.stringify(summary, null, 2) : (pass ? 'PASS ' + items.length : 'FAIL'));
  process.exit(pass ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(2);
});
