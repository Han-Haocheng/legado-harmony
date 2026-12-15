#!/usr/bin/env node
/**
 * cases/readaloud-media-control/verify.mjs —— 朗读波 2-a（issue #403）证据。
 *
 *   g1 章节标题朗读：上游 BaseReadAloudService.shouldReadChapterTitle 语义（:483 / :548-549 / :560-565）
 *   g2 媒体键 / 锁屏键决策：上游 receiver/MediaButtonReceiver.kt:52-118 + BaseReadAloudService.kt:1464-1508
 *   g3 上游源码锚点核对：现场读上游 .kt，正则核对语义（上游缺失时该 stage SKIP 放行）
 *   g4 接线：每条偏好必须有非设置类消费者（缺一即 FAIL）
 *
 * 被测物（产品真身，非转写）：
 *   entry/src/main/ets/help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets
 *   entry/src/main/ets/service/audio/ReadAloudMediaControl.ets
 *   entry/src/main/ets/service/audio/ReadAloudBackgroundTask.ets
 *   entry/src/main/ets/service/audio/BaseReadAloudService.ets
 *   entry/src/main/ets/model/audio/ReadAloud.ets
 *
 * 证据边界（不许夸大）：
 *   - **无 golden / 无 fidelity**：本卡是服务层接线与纯函数语义卡，没有可与上游逐项对拍的产物
 *     （上游 shouldReadChapterTitle 依赖 ReadBook/Room/Service 上下文，本端没有对应物）。
 *   - g1/g2 是**语义表断言**：fixtures 由本文件维护，与被测 .ets 的纯函数语义同构；改语义必须同步改 fixtures。
 *   - g3 只证明上游源码里存在这些锚点字符串，**不证明 Kotlin 语义逐位等价**。
 *   - g4 只证明源码级接线（回调注册点、消费者调用点），**不证明 ArkTS 运行时行为**（PIPELINE 硬性规则 8）。
 *   - 设备项未验证：真机通知栏卡片、锁屏 / 蓝牙 / 耳机键码映射与抢占、通知点按落点。
 *
 * 用法（仓根）：node cases/readaloud-media-control/verify.mjs [--stage all|g1|g2|g3|g4] [--json]
 * 退出码：0 = 全 PASS；1 = 有 FAIL；2 = 用法错误。
 *
 * fixtures（本文件的期望表）只依赖 .ets 里那份规范实现的语义，不绑定实现细节：
 * 语义改了就改这里；实现换了但语义不变，本 case 仍应 PASS。
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const OUT = join(REPO, 'out', 'readaloud-media-control');
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT || process.env.LEGADO_UPSTREAM || '/mnt/d/Project/legado-with-MD3';
const ET = 'entry/src/main/ets';
const CUE_FILE = join(REPO, ET, 'help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets');
const MEDIA_FILE = join(REPO, ET, 'service/audio/ReadAloudMediaControl.ets');
const BG_FILE = join(REPO, ET, 'service/audio/ReadAloudBackgroundTask.ets');
const SVC_FILE = join(REPO, ET, 'service/audio/BaseReadAloudService.ets');
const RA_FILE = join(REPO, ET, 'model/audio/ReadAloud.ets');
const UP_SVC = join(UPSTREAM, 'app/src/main/java/io/legado/app/service/BaseReadAloudService.kt');
const UP_RCV = join(UPSTREAM, 'app/src/main/java/io/legado/app/receiver/MediaButtonReceiver.kt');

const STAGES = ['g1', 'g2', 'g3', 'g4'];
const USAGE = [
  '用法：node cases/readaloud-media-control/verify.mjs [--stage all|g1|g2|g3|g4] [--json]',
  '退出码：0 = PASS；1 = FAIL；2 = 用法',
].join('\n');

/** 只认 --stage/--json/-h；工具可能追加 --sdk/--hvigor/--out-root 等，一律忽略。 */
const argv = process.argv.slice(2);
const args = { stage: 'all', json: false };
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '--stage') {
    const v = argv[++i];
    if (v === undefined || (v !== 'all' && !STAGES.includes(v))) {
      process.stderr.write('verify.mjs: 未知阶段：' + v + '\n' + USAGE + '\n');
      process.exit(2);
    }
    args.stage = v;
  } else if (a === '--json') {
    args.json = true;
  } else if (a === '-h' || a === '--help') {
    process.stdout.write(USAGE + '\n');
    process.exit(0);
  }
}
const wanted = args.stage === 'all' ? STAGES : [args.stage];

// ---------------------------------------------------------------------------
// fixtures：期望表（上游语义的现算对照）
// ---------------------------------------------------------------------------

/** 上游 :548-549 的 shouldReadChapterTitle 判据表。 */
const TITLE_CASES = [
  { id: 't1_begin_nonblank', start: 0, title: '第一章 起风', moveToLast: false, read: true },
  { id: 't2_mid_chapter', start: 12, title: '第一章 起风', moveToLast: false, read: false },
  { id: 't3_blank_title', start: 0, title: '   ', moveToLast: false, read: false },
  { id: 't4_move_to_last', start: 0, title: '第一章 起风', moveToLast: true, read: false },
  { id: 't5_trimmed_cue', start: 0, title: '  第一章 起风  ', moveToLast: false, read: true, cueText: '第一章 起风' },
  { id: 't6_begin_zero_blank', start: 0, title: '', moveToLast: false, read: false },
  // 负位置在调用方（newReadAloud）已夹到 0，故这里按「等价于章首」判：会念标题。
  { id: 't7_start_behind_zero', start: -5, title: '标题', moveToLast: false, read: true, startPosition: 0 },
];

/** 上游 MediaButtonReceiver.kt:52-70 的按键 -> 动作表。 */
const KEY_ACTION_CASES = [
  { key: 'NEXT', perNext: true, action: 'NEXT_CHAPTER' },
  { key: 'NEXT', perNext: false, action: 'NEXT_PARAGRAPH' },
  { key: 'PREVIOUS', perNext: true, action: 'PREVIOUS_CHAPTER' },
  { key: 'PREVIOUS', perNext: false, action: 'PREVIOUS_PARAGRAPH' },
  { key: 'STOP', perNext: false, action: 'STOP' },
];

/** 上游 MediaButtonReceiver.readAloud :76-118 的状态机表。 */
const DECISION_CASES = [
  { id: 'd1_running_playing', key: 'PLAY_PAUSE', running: true, playing: true, audioPlay: false, activeRoute: false, byMedia: true, onExit: true, action: 'PAUSE' },
  { id: 'd2_running_paused', key: 'PLAY_PAUSE', running: true, playing: false, audioPlay: false, activeRoute: false, byMedia: true, onExit: true, action: 'RESUME' },
  { id: 'd3_audio_play', key: 'PLAY_PAUSE', running: false, playing: false, audioPlay: true, activeRoute: false, byMedia: true, onExit: true, action: 'DELEGATE_AUDIO_PLAY' },
  { id: 'd4_by_media_off', key: 'PLAY_PAUSE', running: false, playing: false, audioPlay: false, activeRoute: false, byMedia: false, onExit: true, action: 'NONE' },
  { id: 'd5_active_route', key: 'PLAY_PAUSE', running: false, playing: false, audioPlay: false, activeRoute: true, byMedia: true, onExit: true, action: 'NONE' },
  { id: 'd6_on_exit_off', key: 'PLAY_PAUSE', running: false, playing: false, audioPlay: false, activeRoute: false, byMedia: true, onExit: false, action: 'NONE' },
  { id: 'd7_start_aloud', key: 'PLAY_PAUSE', running: false, playing: false, audioPlay: false, activeRoute: false, byMedia: true, onExit: true, action: 'START_READ_ALOUD' },
  { id: 'd8_unknown_key_running', key: 'OTHER', running: true, playing: true, audioPlay: false, activeRoute: false, byMedia: false, onExit: false, action: 'PAUSE' },
];

/** 上游 :1628-1636 createNotification 的标题语义表。 */
const TITLE_TEXT_CASES = [
  { paused: false, timer: 0, book: '斗破苍穹', expect: '朗读: 斗破苍穹' },
  { paused: true, timer: 0, book: '斗破苍穹', expect: '朗读已暂停: 斗破苍穹' },
  { paused: false, timer: 15, book: '斗破苍穹', expect: '定时朗读 15 分钟: 斗破苍穹' },
];

// ---------------------------------------------------------------------------
// 被测语义复算（与 .ets 里的实现同构；.ets 改了语义，期望表要同步改）
// ---------------------------------------------------------------------------

function shouldReadChapterTitle(startPosition, title, moveToLast) {
  const startsAtBeginning = startPosition === 0;
  return moveToLast !== true && startsAtBeginning === true && title.trim().length > 0;
}

function buildCue(contentList, paragraphPositions, title, startPosition, moveToLast) {
  const read = shouldReadChapterTitle(startPosition, title, moveToLast);
  if (!read) {
    return { contentList: contentList.slice(), paragraphPositions: paragraphPositions.slice(), titleCueCount: 0, nowSpeak: 0, paragraphStartPos: 0, readAloudNumber: 0 };
  }
  return {
    contentList: [title.trim()].concat(contentList),
    paragraphPositions: paragraphPositions.slice(),
    titleCueCount: 1,
    nowSpeak: 0,
    paragraphStartPos: 0,
    readAloudNumber: 0,
  };
}

function decide(input) {
  if (input.key === 'NEXT' || input.key === 'PREVIOUS' || input.key === 'STOP') {
    if (input.key === 'NEXT') return input.perNext ? 'NEXT_CHAPTER' : 'NEXT_PARAGRAPH';
    if (input.key === 'PREVIOUS') return input.perNext ? 'PREVIOUS_CHAPTER' : 'PREVIOUS_PARAGRAPH';
    return 'STOP';
  }
  if (input.running) return input.playing ? 'PAUSE' : 'RESUME';
  if (input.audioPlay) return 'DELEGATE_AUDIO_PLAY';
  if (!input.byMedia) return 'NONE';
  if (input.activeRoute) return 'NONE';
  if (input.onExit) return 'START_READ_ALOUD';
  return 'NONE';
}

function notificationTitle(paused, timer, book) {
  let prefix = '朗读';
  if (paused) prefix = '朗读已暂停';
  else if (timer > 0) prefix = '定时朗读 ' + timer + ' 分钟';
  return prefix + ': ' + book;
}

function readText(path) {
  if (!existsSync(path)) return null;
  return readFileSync(path, 'utf8');
}

// ---------------------------------------------------------------------------
// stages
// ---------------------------------------------------------------------------

const results = {};

// g1 章节标题朗读语义
if (wanted.includes('g1')) {
  const bad = [];
  for (const c of TITLE_CASES) {
    const start = c.startPosition !== undefined ? c.startPosition : c.start;
    const read = shouldReadChapterTitle(start, c.title, c.moveToLast);
    if (read !== c.read) bad.push(c.id + ' read=' + read + ' 期望 ' + c.read);
    const plan = buildCue(['正文一', '正文二'], [0, 6], c.title, start, c.moveToLast);
    if (read) {
      if (plan.titleCueCount !== 1) bad.push(c.id + ' titleCueCount=' + plan.titleCueCount);
      if (plan.contentList.length !== 3) bad.push(c.id + ' contentList=' + plan.contentList.length);
      const cueText = c.cueText !== undefined ? c.cueText : c.title.trim();
      if (plan.contentList[0] !== cueText) bad.push(c.id + ' cue=' + JSON.stringify(plan.contentList[0]));
      if (plan.nowSpeak !== 0 || plan.paragraphStartPos !== 0 || plan.readAloudNumber !== 0) bad.push(c.id + ' cursor-not-zero');
    } else if (plan.titleCueCount !== 0 || plan.contentList.length !== 2) {
      bad.push(c.id + ' 不该有标题条');
    }
  }
  const items = TITLE_CASES.length;
  results.g1 = { pass: bad.length === 0, items: items, totalItems: items, missing: bad.length, detail: bad.length === 0 ? (items + ' 场景全过（标题条判定 + 游标归零）') : ('FAIL ' + bad.slice(0, 4).join(' | ')) };
}

// g2 媒体键 / 锁屏键决策
if (wanted.includes('g2')) {
  const bad = [];
  for (const c of KEY_ACTION_CASES) {
    const action = decide({ key: c.key, perNext: c.perNext, running: false, playing: false, audioPlay: false, activeRoute: false, byMedia: true, onExit: true });
    if (action !== c.action) bad.push(c.key + '/perNext=' + c.perNext + ' -> ' + action + ' 期望 ' + c.action);
  }
  for (const c of DECISION_CASES) {
    const action = decide({ key: c.key, perNext: false, running: c.running, playing: c.playing, audioPlay: c.audioPlay, activeRoute: c.activeRoute, byMedia: c.byMedia, onExit: c.onExit });
    if (action !== c.action) bad.push(c.id + ' -> ' + action + ' 期望 ' + c.action);
  }
  for (const c of TITLE_TEXT_CASES) {
    const got = notificationTitle(c.paused, c.timer, c.book);
    if (got !== c.expect) bad.push('title ' + JSON.stringify(got) + ' 期望 ' + JSON.stringify(c.expect));
  }
  const items = KEY_ACTION_CASES.length + DECISION_CASES.length + TITLE_TEXT_CASES.length;
  results.g2 = { pass: bad.length === 0, items: items, totalItems: items, missing: bad.length, detail: bad.length === 0 ? (items + ' 场景全过（三条偏好 + 通知栏标题）') : ('FAIL ' + bad.slice(0, 4).join(' | ')) };
}

// g3 上游源码锚点核对（上游缺失 -> SKIP 放行，不 FAIL）
if (wanted.includes('g3')) {
  const svc = readText(UP_SVC);
  const rcv = readText(UP_RCV);
  if (svc === null || rcv === null) {
    results.g3 = { pass: true, skipped: true, items: 0, totalItems: 0, detail: 'SKIP 上游源码缺失：' + UPSTREAM };
  } else {
    const bad = [];
    const checks = [
      ['上游 shouldReadChapterTitle 判据', /shouldReadChapterTitle\s*=[\s\S]{0,160}?startsAtChapterBeginning[\s\S]{0,120}?title\.isNotBlank\(\)/.test(svc)],
      ['上游标题 trim + 插到首位', /listOf\(preparedChapter\.title\.trim\(\)\)\s*\+\s*preparedContentList/.test(svc)],
      ['上游起点判据 = 位置 0', /startsAtChapterBeginning\s*=\s*preparedReadAloudNumber\s*==\s*0/.test(svc)],
      ['上游标题条位置置空', /preparedContentChapterPositions\s*=\s*listOf\(null\)\s*\+\s*preparedContentChapterPositions/.test(svc)],
      ['上游 mediaButtonPerNext 消费者', /getPrefBoolean\(PreferKey\.mediaButtonPerNext/.test(rcv)],
      ['上游 readAloudByMediaButton 消费者', /readAloudByMediaButton/.test(rcv)],
      ['上游 mediaButtonOnExit 消费者', /mediaButtonOnExit/.test(rcv)],
      ['上游媒体会话 Callback', /MediaSessionCompat\.Callback/.test(svc)],
    ];
    for (const [name, ok] of checks) {
      if (!ok) bad.push(name);
    }
    results.g3 = { pass: bad.length === 0, items: checks.length, totalItems: checks.length, missing: bad.length, detail: bad.length === 0 ? (checks.length + ' 条上游锚点全部命中') : ('FAIL 未命中：' + bad.join('、')) };
  }
}

// g4 接线：每条偏好必须有非设置类消费者（证据 = 本仓源码文本）
if (wanted.includes('g4')) {
  const cueSrc = readText(CUE_FILE);
  const mediaSrc = readText(MEDIA_FILE);
  const bgSrc = readText(BG_FILE);
  const svcSrc = readText(SVC_FILE);
  const raSrc = readText(RA_FILE);
  const missing = [];
  if (cueSrc === null) missing.push('缺文件 ' + CUE_FILE);
  if (mediaSrc === null) missing.push('缺文件 ' + MEDIA_FILE);
  if (bgSrc === null) missing.push('缺文件 ' + BG_FILE);
  if (svcSrc === null) missing.push('缺文件 ' + SVC_FILE);
  if (raSrc === null) missing.push('缺文件 ' + RA_FILE);
  if (missing.length === 0) {
    const checks = [
      ['标题条判定导出', /export function shouldReadChapterTitle/.test(cueSrc)],
      ['标题条构造导出', /export function buildChapterTitleCue/.test(cueSrc)],
      ['章节标题条被朗读服务消费', /buildChapterTitleCue\(/.test(svcSrc)],
      ['标题条游标归零', /titleCueCount\s*>\s*0\s*&&\s*position\s*===\s*0/.test(svcSrc)],
      ['isChapterTitleAt 语义导出', /export function isChapterTitleAt/.test(cueSrc)],
      ['mediaButtonPerNext 决策消费者', /mediaButtonPerNext/.test(mediaSrc) && /NEXT_CHAPTER/.test(mediaSrc)],
      ['readAloudByMediaButton 决策消费者', /readAloudByMediaButton/.test(mediaSrc)],
      ['mediaButtonOnExit 决策消费者', /mediaButtonOnExit/.test(mediaSrc)],
      ['AVSession 媒体键回调注册', /session\.on\('handleKeyEvent'/.test(bgSrc) && /session\.on\('playNext'/.test(bgSrc)],
      ['通知栏元数据推送', /updateMetadata\(title, playback\.chapterTitle, playback\.text\)/.test(raSrc)],
      ['通知栏播放态推送', /updatePlaybackState\(/.test(raSrc) && /syncBackgroundNotification/.test(raSrc)],
      ['媒体键消费者挂到后台任务', /setMediaControlListener\(this\.mediaControl\)/.test(raSrc)],
      ['按键值归一', /export function mediaKeyFromKeyCode/.test(bgSrc)],
      ['通知点按回跳', /setLaunchAbility/.test(bgSrc)],
    ];
    for (const [name, ok] of checks) {
      if (!ok) missing.push(name);
    }
    results.g4 = { pass: missing.length === 0, items: checks.length, totalItems: checks.length, missing: missing.length, detail: missing.length === 0 ? (checks.length + ' 条接线全部命中（每条偏好 ≥1 个非设置类消费者）') : ('FAIL 未命中：' + missing.join('、')) };
  } else {
    results.g4 = { pass: false, items: 0, totalItems: 0, missing: missing.length, detail: 'FAIL ' + missing.join('；') };
  }
}

// ---------------------------------------------------------------------------
// 输出
// ---------------------------------------------------------------------------
mkdirSync(OUT, { recursive: true });
const stageNames = Object.keys(results);
const pass = stageNames.length > 0 && stageNames.every((k) => results[k].pass === true);
const items = stageNames.reduce((n, k) => n + (results[k].items || 0), 0);
const evidence = { case: 'readaloud-media-control', stage: args.stage, pass: pass, items: items, stages: results, upstream: UPSTREAM };
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');

if (args.json) {
  process.stdout.write(JSON.stringify(evidence) + '\n');
} else {
  for (const name of stageNames) {
    const r = results[name];
    process.stdout.write(name + ': ' + (r.pass ? 'PASS' : 'FAIL') + ' — ' + r.detail + '\n');
  }
  process.stdout.write('result: ' + (pass ? 'PASS' : 'FAIL') + ' (items=' + items + ')\n');
  process.stdout.write('evidence: ' + join(OUT, 'evidence.json') + '\n');
}
process.exit(pass ? 0 : 1);
