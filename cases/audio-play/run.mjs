#!/usr/bin/env node
/**
 * case: audio-play —— 听书队列数据面（AudioPlay.kt 的纯逻辑子集）
 *
 * 机制：cases/audio-play/src/audio-play-queue.ts 是上游 model/AudioPlay.kt 的纯函数转写，
 * 由 Node 直接执行（enum 需 --experimental-transform-types）。平台副作用（stopPlay/loadPlayUrl/saveRead/随机源）
 * 全部注入，因此队列推进可逐项断言。只证明 ETS 语义等价，不是 ArkTS 运行时等价（AGENTS §7）。
 *
 * 期望值来自上游逐行阅读（行号写在每个 scenario 的注释里），不抄实现输出；golden.json 是期望值快照。
 * 用法：node cases/audio-play/run.mjs [--json] [--update]
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = join(here, '..', '..');
const outDir = join(repoRoot, 'out', 'audio-play');
const args = process.argv.slice(2);
const asJson = args.includes('--json');
const update = args.includes('--update');

const items = [];
function item(id, actual, expected) {
  items.push({ id, ok: JSON.stringify(actual) === JSON.stringify(expected), actual, expected });
}

function makeQueue(mod, opts = {}) {
  const q = new mod.AudioPlayQueue();
  q.playMode = opts.playMode === undefined ? mod.PlayMode.LIST_END_STOP : mod.PlayMode[opts.playMode];
  q.simulatedChapterSize = opts.size === undefined ? 5 : opts.size;
  q.durChapterIndex = opts.index === undefined ? 0 : opts.index;
  q.durChapterPos = opts.pos === undefined ? 0 : opts.pos;
  q.durAudioSize = opts.audioSize === undefined ? 0 : opts.audioSize;
  q.durPlayUrl = opts.url === undefined ? 'old' : opts.url;
  const log = { stop: 0, load: 0, save: 0 };
  q.stopPlay = () => { log.stop += 1; };
  q.loadPlayUrl = () => { log.load += 1; };
  q.saveRead = () => { log.save += 1; };
  if (opts.random) q.random = opts.random;
  return { q, log };
}

async function main() {
  const mod = await import(pathToFileURL(join(here, 'src', 'audio-play-queue.ts')).href);

  // S1 上游 :48-55 PlayMode.next() 四态环
  item('S1:cycle', [
    mod.nextPlayMode(mod.PlayMode.LIST_END_STOP),
    mod.nextPlayMode(mod.PlayMode.SINGLE_LOOP),
    mod.nextPlayMode(mod.PlayMode.RANDOM),
    mod.nextPlayMode(mod.PlayMode.LIST_LOOP)
  ], [1, 2, 3, 0]);
  item('S1:ordinals', [mod.PlayMode.LIST_END_STOP, mod.PlayMode.SINGLE_LOOP, mod.PlayMode.RANDOM,
    mod.PlayMode.LIST_LOOP], [0, 1, 2, 3]);

  // S2 上游 :340-350 LIST_END_STOP 中间章：index+1、pos=0、url 清空、saveRead+loadPlayUrl、先 stopPlay
  {
    const { q, log } = makeQueue(mod, { playMode: 'LIST_END_STOP', size: 5, index: 3, pos: 1234, url: 'u1' });
    const r = q.next();
    item('S2:index', r.index, 4);
    item('S2:pos', r.pos, 0);
    item('S2:url', r.url, '');
    item('S2:log', log, { stop: 1, load: 1, save: 1 });
  }

  // S3 上游 :340-345 末章：不动、不 load，但 stopPlay 已发生
  {
    const { q, log } = makeQueue(mod, { playMode: 'LIST_END_STOP', size: 5, index: 4, pos: 99, url: 'u2' });
    const r = q.next();
    item('S3:index', r.index, 4);
    item('S3:pos', r.pos, 99);
    item('S3:url', r.url, 'u2');
    item('S3:log', log, { stop: 1, load: 0, save: 0 });
  }

  // S4 上游 :352-358 SINGLE_LOOP：同一章、pos=0、url 清空、重载
  {
    const { q, log } = makeQueue(mod, { playMode: 'SINGLE_LOOP', size: 5, index: 2, pos: 88, url: 'u3' });
    const r = q.next();
    item('S4:index', r.index, 2);
    item('S4:pos', r.pos, 0);
    item('S4:url', r.url, '');
    item('S4:log', log, { stop: 1, load: 1, save: 1 });
  }

  // S5 上游 :360-367 LIST_LOOP：(index+1) % size，末章回 0
  {
    const a = makeQueue(mod, { playMode: 'LIST_LOOP', size: 5, index: 4, pos: 5, url: 'x' });
    item('S5:wrap', a.q.next().index, 0);
    const b = makeQueue(mod, { playMode: 'LIST_LOOP', size: 5, index: 2, pos: 0, url: 'x' });
    item('S5:mid', b.q.next().index, 3);
  }

  // S6 上游 :368-376 RANDOM：范围 [0,size)，pos=0；size<=0 抛异常（与上游 until/random 同）
  {
    let min = 99;
    let max = -1;
    for (let i = 0; i < 40; i++) {
      const { q } = makeQueue(mod, { playMode: 'RANDOM', size: 5, index: 1, pos: 7 });
      const r = q.next();
      min = Math.min(min, r.index);
      max = Math.max(max, r.index);
      if (r.pos !== 0) item('S6:pos:' + i, r.pos, 0);
    }
    item('S6:range', [min >= 0, max <= 4, min, max], [true, true, 0, 4]);
    const { q } = makeQueue(mod, { playMode: 'RANDOM', size: 0, index: 0 });
    let threw = false;
    try { q.next(); } catch (e) { threw = true; }
    item('S6:empty-throws', threw, true);
  }

  // S7 上游 :322-334 prev()：index>0 后退；index=0 只停不动
  {
    const a = makeQueue(mod, { size: 5, index: 3, pos: 55, url: 'u4' });
    const r = a.q.prev();
    item('S7:back', [r.index, r.pos, r.url, a.log.load], [2, 0, '', 1]);
    const b = makeQueue(mod, { size: 5, index: 0, pos: 55, url: 'u5' });
    const r2 = b.q.prev();
    item('S7:first', [r2.index, r2.pos, r2.url, b.log.load, b.log.stop], [0, 55, 'u5', 0, 1]);
  }

  // S8 上游 :307-320 skipTo()：0..<simulatedChapterSize 才跳；越界只停
  {
    const a = makeQueue(mod, { size: 5, index: 0, pos: 11, url: 'u6' });
    const ra = a.q.skipTo(4);
    item('S8:ok', [ra.index, ra.pos, ra.url, a.log.load], [4, 0, '', 1]);
    const b = makeQueue(mod, { size: 5, index: 2, pos: 11, url: 'u7' });
    const rb = b.q.skipTo(5);
    item('S8:over', [rb.index, rb.pos, rb.url, b.log.load], [2, 11, 'u7', 0]);
    const c = makeQueue(mod, { size: 5, index: 2, pos: 11, url: 'u8' });
    const rc = c.q.skipTo(-1);
    item('S8:negative', [rc.index, rc.pos, rc.url, c.log.load], [2, 11, 'u8', 0]);
    const d = makeQueue(mod, { size: 5, index: 2, pos: 11 });
    const rd = d.q.skipTo(2);
    item('S8:same-index', [rd.moved, rd.pos], [true, 0]);
  }

  // S9 上游 :372-376 isPlayToEnd()：末章 && pos==audioSize（含 size=1/pos=0/audio=0 的上游怪值）
  item('S9:end', mod.isPlayToEnd(4, 100, 5, 100), true);
  item('S9:pos-short', mod.isPlayToEnd(4, 99, 5, 100), false);
  item('S9:not-last', mod.isPlayToEnd(3, 100, 5, 100), false);
  // B 类照抄：上游怪行为（单章 + 空音频被判「播完」→ playNew），不修，断言保留
  item('S9:empty-audio-B', mod.isPlayToEnd(0, 0, 1, 0), true);

  // S10 上游 :128-141 加载集合：重复加载返回 false，取消后可再加
  {
    const { q } = makeQueue(mod, {});
    item('S10:first', q.addLoading(7), true);
    item('S10:dup', q.addLoading(7), false);
    item('S10:set', q.loadingChapters, [7]);
    q.removeLoading(7);
    item('S10:removed', q.loadingChapters, []);
    item('S10:again', q.addLoading(7), true);
    q.removeLoading(99);
    item('S10:remove-missing', q.loadingChapters, [7]);
  }

  // S11 上游 :167-176 upData(book)：simulated 取决于 readSimulating；书内进度变化才重置
  {
    const a = makeQueue(mod, { size: 0, index: 0, pos: 0, url: '' });
    a.q.upData(0, 0, 10, false, 7);
    item('S11:chapterSize', a.q.simulatedChapterSize, 10);
    const b = makeQueue(mod, { size: 0, index: 0 });
    b.q.upData(0, 0, 10, true, 7);
    item('S11:simulated', b.q.simulatedChapterSize, 7);
    const c = makeQueue(mod, { size: 9, index: 2, pos: 500, url: 'keep', audioSize: 900 });
    c.q.upData(2, 500, 9, false, 0);
    item('S11:same', [c.q.durChapterPos, c.q.durPlayUrl, c.q.durAudioSize, c.log.stop], [500, 'keep', 900, 0]);
    const d = makeQueue(mod, { size: 9, index: 2, pos: 500, url: 'drop', audioSize: 900 });
    d.q.upData(3, 42, 9, false, 0);
    item('S11:changed', [d.q.durChapterIndex, d.q.durChapterPos, d.q.durPlayUrl, d.q.durAudioSize, d.log.stop],
      [3, 42, '', 0, 1]);
  }

  // S12 上游 :196-201 resetData 的模式恢复：ordinal 越界保持当前
  {
    const a = makeQueue(mod, { playMode: 'LIST_END_STOP' });
    item('S12:radom-ordinal', a.q.resetPlayMode(2), 2);
    const b = makeQueue(mod, { playMode: 'LIST_END_STOP' });
    item('S12:over', b.q.resetPlayMode(9), 0);
    const c = makeQueue(mod, { playMode: 'SINGLE_LOOP' });
    item('S12:negative', c.q.resetPlayMode(-1), 1);
    const d = makeQueue(mod, { playMode: 'LIST_LOOP' });
    item('S12:three', d.q.resetPlayMode(3), 3);
  }

  // S13 上游 :85-90 changePlayMode + :399-425 saveRead 字段算术
  {
    const { q } = makeQueue(mod, { playMode: 'LIST_END_STOP' });
    item('S13:change', q.changePlayMode(), 1);
    const b = makeQueue(mod, { index: 4, pos: 10 });
    const effect = b.q.saveReadFieldMath(3, 0, 1700000000000);
    item('S13:changed-flag', effect.chapterChanged, true);
    item('S13:fields', [effect.lastCheckCount, effect.durChapterTime, effect.bookDurChapterIndex,
      effect.bookDurChapterPos], [0, 1700000000000, 4, 10]);
    const c = makeQueue(mod, { index: 4, pos: 10 });
    item('S13:same-flag', c.q.saveReadFieldMath(4, 0, 1).chapterChanged, false);
  }

  // S14 上游 :219-225 upPlayUrl：播完走 playNew
  {
    const a = makeQueue(mod, { size: 5, index: 4, pos: 100, audioSize: 100 });
    item('S14:end', a.q.playToEnd(), true);
    const b = makeQueue(mod, { size: 5, index: 4, pos: 99, audioSize: 100 });
    item('S14:not-end', b.q.playToEnd(), false);
  }

  const goldenPath = join(here, 'golden.json');
  const expectedItems = items.map(({ id, expected }) => ({ id, expected }));
  if (update || !existsSync(goldenPath)) {
    writeFileSync(goldenPath, JSON.stringify(expectedItems, null, 2) + '\n');
  }
  const golden = JSON.parse(readFileSync(goldenPath, 'utf8'));
  const goldenMap = new Map(golden.map((entry) => [entry.id, entry.expected]));
  const drift = [];
  if (golden.length !== expectedItems.length) drift.push('golden length ' + golden.length + ' -> ' + expectedItems.length);
  for (const entry of expectedItems) {
    if (!goldenMap.has(entry.id)) drift.push('golden missing item ' + entry.id);
    else if (JSON.stringify(goldenMap.get(entry.id)) !== JSON.stringify(entry.expected)) drift.push('golden drift ' + entry.id);
  }

  mkdirSync(outDir, { recursive: true });
  writeFileSync(join(outDir, 'actual.json'), JSON.stringify(items, null, 2) + '\n');
  const failed = items.filter((entry) => !entry.ok);
  const pass = failed.length === 0 && drift.length === 0;
  const summary = {
    pass,
    counts: { ran: items.length, pass: items.length - failed.length, fail: failed.length, drift: drift.length },
    evidence: join(outDir, 'actual.json'),
    failures: failed.slice(0, 10).map((entry) => ({ id: entry.id, actual: entry.actual, expected: entry.expected })),
    drift: drift.slice(0, 10)
  };
  writeFileSync(join(outDir, 'evidence.json'), JSON.stringify(summary, null, 2) + '\n');
  if (asJson) console.log(JSON.stringify(summary, null, 2));
  else console.log(pass ? 'PASS ' + items.length + ' items' : 'FAIL ' + failed.length + '/' + items.length);
  process.exit(pass ? 0 : 1);
}

main().catch((error) => {
  console.error(error);
  process.exit(2);
});
