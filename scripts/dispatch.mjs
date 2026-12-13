#!/usr/bin/env node
'use strict';
/**
 * scripts/dispatch.mjs —— 调度脚本化（#193 治理续批）
 *
 * 定位：GitHub 事实（open PR / open issue / Project 板）是调度状态的唯一真源，
 *       Project 板只是投影；调度真值以本脚本输出为准，不以 Lead 会话记忆为准。
 *
 * 子命令：
 *   state          从 GitHub 事实推导真值表并与 Project 板对照；漂移>0 退出码 1（可做 CI）
 *   plan           按 Goal 归组（正文 Goal: #N）+ type 标签给派工建议清单
 *                  优先级：type:bug > 阻塞解锁项(status:blocked) > type:task > 其他；In Progress / 待用户点测不重复建议
 *   sync [--apply] 把真值写回 Project 板（project item-edit 移 Status 列）；默认 dry-run，--apply 才写
 *   log <message>  调度动作留痕：追加 .tmp-work/dispatch-log.md（时间戳+动作）；不自动发 issue/PR 评论
 *
 * 真值规则（对 open issue）：
 *   有 open PR（其标题/正文含 Refs|Fixes|Closes|Resolves|Goal #N）= In Progress
 *   open 无 PR = Todo；issue 已关闭（板上有项但不在 open 列）= Done；
 *   带 status:user-test 标签 = 待用户点测；带 status:blocked 标签 = 阻塞。
 *   「待用户点测 / 阻塞」在板上没有对应列选项：只披露，不计入漂移。
 *
 * 全局参数：--repo OWNER/NAME（默认从 origin 解析）、--owner LOGIN（默认取 repo owner）、
 *           --project N（默认 3）、--json、--apply（仅 sync）、--help
 * 退出码：0 = 通过/零漂移；1 = 漂移>0 或 --apply 有失败；2 = 用法或 gh 前置错误
 * 依赖：gh CLI + git + node 内置模块；无外部 npm 依赖。
 */
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs, argFail } from './_args.mjs';
import { helpText, EXIT_OK, EXIT_FAIL, EXIT_USAGE } from './_cli.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const LOG_PATH = path.join(HERE, '..', '.tmp-work', 'dispatch-log.md');
const COLUMN_TRUTH = new Set(['Todo', 'In Progress', 'Done']);
const SPECIAL_LABEL_TRUTH = { 'status:user-test': '待用户点测', 'status:blocked': '阻塞' };
const PRIORITY = [
  { rank: 1, name: 'type:bug', test: (labels) => labels.includes('bug') },
  { rank: 2, name: '阻塞解锁项', test: (labels) => labels.includes('status:blocked') },
  { rank: 3, name: 'type:task', test: (labels) => labels.includes('type:task') },
  { rank: 4, name: '其他', test: () => true },
];

function ghOut(args) {
  const r = spawnSync('gh', args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024, env: { ...process.env, GH_PAGER: '' } });
  if (r.error) throw new Error('gh 不可执行：' + r.error.message);
  if (r.status !== 0) {
    throw new Error('gh ' + args.join(' ') + ' 失败（rc=' + r.status + '）：' + String(r.stderr || '').trim().slice(0, 400));
  }
  return String(r.stdout || '');
}
function ghJson(args) {
  const out = ghOut(args);
  try { return JSON.parse(out); } catch (e) {
    throw new Error('gh 输出不是 JSON（' + args[0] + ' ' + (args[1] || '') + '）：' + out.slice(0, 200));
  }
}
function repoSlug(opts) {
  if (opts['--repo']) return String(opts['--repo']);
  const r = spawnSync('git', ['remote', 'get-url', 'origin'], { encoding: 'utf8' });
  if (r.error || r.status !== 0) throw new Error('git remote get-url origin 失败：' + String(r.stderr || r.error || '').trim().slice(0, 200));
  const url = String(r.stdout || '').trim();
  const m = url.match(/github\.com[/:]([\w.-]+)\/([\w.-]+?)(?:\.git)?\/?$/i);
  if (!m) throw new Error('origin 不是 GitHub 远端（' + url + '）：用 --repo OWNER/NAME 指定');
  return m[1] + '/' + m[2];
}
function issueRefNums(text) {
  const out = new Set();
  const re = /\b(?:Refs|Fixes|Closes|Resolves|Goal)\s*[:：]?\s*#(\d+)/gi;
  let m;
  while ((m = re.exec(String(text || '')))) out.add(Number(m[1]));
  return out;
}
function labelsOf(issue) { return (issue.labels || []).map((l) => l.name); }
function boardStatus(item) {
  if (typeof item.status === 'string') return item.status;
  const fv = item.fieldValues || [];
  for (const v of fv) {
    const fn = (v.field && v.field.name) || v.fieldName;
    if (fn === 'Status') return v.name || (v.option && v.option.name);
  }
  return null;
}
function collect(opts) {
  const slug = repoSlug(opts);
  if (!/^[\w.-]+\/[\w.-]+$/.test(slug)) throw new Error('repo 形如 OWNER/NAME 才能用：得到「' + slug + '」，用 --repo OWNER/NAME 指定');
  const owner = String(opts['--owner'] || slug.split('/')[0]);
  const proj = String(opts['--project'] || 3);
  const prs = ghJson(['pr', 'list', '--repo', slug, '--state', 'open', '--limit', '300', '--json', 'number,title,body,headRefName,isDraft,url']);
  const issues = ghJson(['issue', 'list', '--repo', slug, '--state', 'open', '--limit', '300', '--json', 'number,title,labels,body,url']);
  const itemsRaw = ghJson(['project', 'item-list', proj, '--owner', owner, '--limit', '300', '--format', 'json']);
  const fieldsRaw = ghJson(['project', 'field-list', proj, '--owner', owner, '--format', 'json']);
  const view = ghJson(['project', 'view', proj, '--owner', owner, '--format', 'json']);
  const items = Array.isArray(itemsRaw) ? itemsRaw : (itemsRaw.items || []);
  const statusField = ((fieldsRaw && fieldsRaw.fields) || []).find((f) => f && f.name === 'Status') || null;
  const prByIssue = new Map();
  for (const pr of prs) {
    for (const n of issueRefNums((pr.title || '') + '\n' + (pr.body || ''))) {
      if (!prByIssue.has(n)) prByIssue.set(n, []);
      prByIssue.get(n).push({ number: pr.number, title: pr.title, isDraft: !!pr.isDraft, url: pr.url });
    }
  }
  const openByNum = new Map(issues.map((i) => [i.number, i]));
  const boardRows = items
    .filter((it) => it && it.content && it.content.type !== 'PULL_REQUEST' && typeof it.content.number === 'number')
    .map((it) => ({ itemId: it.id, number: it.content.number, title: it.content.title || '', board: boardStatus(it) }));
  const boardNums = new Set(boardRows.map((r) => r.number));
  return {
    slug, owner, proj, projectId: view && view.id, prs, issues, openByNum, prByIssue, boardRows, boardNums, statusField,
  };
}
function truthOf(number, ctx) {
  const issue = ctx.openByNum.get(number);
  if (!issue) return 'Done';
  const labels = labelsOf(issue);
  for (const [label, truth] of Object.entries(SPECIAL_LABEL_TRUTH)) if (labels.includes(label)) return truth;
  if ((ctx.prByIssue.get(number) || []).length) return 'In Progress';
  return 'Todo';
}
function buildRows(ctx) {
  const rows = ctx.boardRows.map((r) => {
    const truth = truthOf(r.number, ctx);
    return {
      number: r.number, title: r.title, truth, board: r.board, itemId: r.itemId,
      comparable: COLUMN_TRUTH.has(truth),
      drift: COLUMN_TRUTH.has(truth) && r.board !== truth,
    };
  });
  const offBoard = ctx.issues
    .filter((i) => !ctx.boardNums.has(i.number))
    .map((i) => ({ number: i.number, title: i.title, truth: truthOf(i.number, ctx), url: i.url }));
  const driftCount = rows.filter((r) => r.drift).length + offBoard.length;
  const special = rows.filter((r) => !COLUMN_TRUTH.has(r.truth)).map((r) => ({ number: r.number, truth: r.truth, board: r.board }));
  return { rows, offBoard, special, driftCount };
}
function cmdState(ctx, json) {
  const { rows, offBoard, special, driftCount } = buildRows(ctx);
  const env = {
    cmd: 'state', repo: ctx.slug, project: Number(ctx.proj), generatedAt: new Date().toISOString(),
    summary: {
      openIssues: ctx.issues.length, boardItems: ctx.boardRows.length, openPrs: ctx.prs.length,
      drift: driftCount, offBoard: offBoard.length, specialOnBoard: special.length,
    },
    drifts: rows.filter((r) => r.drift),
    offBoard, special,
    rows, prs: ctx.prs.map((p) => ({ number: p.number, title: p.title, isDraft: p.isDraft, issues: [...issueRefNums((p.title || '') + '\n' + (p.body || ''))] })),
  };
  if (json) { process.stdout.write(JSON.stringify(env, null, 1) + '\n'); return driftCount > 0 ? EXIT_FAIL : EXIT_OK; }
  const s = env.summary;
  process.stdout.write(
    '调度状态真值表（GitHub 事实 → Project #投影对照）\n' +
    'repo=' + ctx.slug + ' project=' + ctx.proj + ' 生成于=' + env.generatedAt + '\n' +
    'openIssues=' + s.openIssues + ' boardItems=' + s.boardItems + ' openPRs=' + s.openPrs + '\n' +
    '漂移=' + s.drift + ' 板外缺项=' + s.offBoard + ' 披露（无对应列）=' + s.specialOnBoard + '\n\n'
  );
  if (env.drifts.length) {
    process.stdout.write('漂移明细（truth != board）：\n');
    for (const d of env.drifts) process.stdout.write('  #' + d.number + ' 真值=' + d.truth + ' 板=' + (d.board ?? '∅') + '  ' + d.title + '\n');
  }
  if (offBoard.length) {
    process.stdout.write('板外缺项（open issue 不在 Project 板）：\n');
    for (const o of offBoard) process.stdout.write('  #' + o.number + ' 真值=' + o.truth + '  ' + o.title + '\n');
  }
  if (special.length) {
    process.stdout.write('披露（真值无对应板列，不计漂移）：\n');
    for (const p of special) process.stdout.write('  #' + p.number + ' 真值=' + p.truth + ' 板=' + (p.board ?? '∅') + '\n');
  }
  process.stdout.write(driftCount > 0 ? '\n结论：漂移>0，退出码 1（跑 sync 修正；默认 dry-run）\n' : '\n结论：零漂移\n');
  return driftCount > 0 ? EXIT_FAIL : EXIT_OK;
}
function cmdPlan(ctx, json) {
  const groups = new Map();
  let inProgress = 0; let waitingUser = 0;
  for (const issue of ctx.issues) {
    const truth = truthOf(issue.number, ctx);
    if (truth === 'In Progress') { inProgress++; continue; }
    if (truth === '待用户点测') { waitingUser++; continue; }
    const gm = String(issue.body || '').match(/Goal\s*[:：]\s*#(\d+)/i);
    const goal = gm ? Number(gm[1]) : 0;
    const labels = labelsOf(issue);
    const p = PRIORITY.find((x) => x.test(labels));
    if (!groups.has(goal)) groups.set(goal, []);
    groups.get(goal).push({ number: issue.number, title: issue.title, labels, priority: p.rank, priorityName: p.name, truth, url: issue.url });
  }
  const groupList = [...groups.entries()].map(([goal, items]) => ({
    goal,
    goalTitle: goal ? (ctx.openByNum.get(goal) ? ctx.openByNum.get(goal).title : '#' + goal + '（已关闭或不存在）') : '（无 Goal）',
    items,
  })).sort((a, b) => a.goal - b.goal);
  for (const g of groupList) g.items.sort((a, b) => a.priority - b.priority || a.number - b.number);
  const all = groupList.flatMap((g) => g.items);
  const env = {
    cmd: 'plan', repo: ctx.slug, generatedAt: new Date().toISOString(),
    summary: { suggestions: all.length, inProgressSkipped: inProgress, waitingUserSkipped: waitingUser, groups: groupList.length },
    groups: groupList,
  };
  if (json) { process.stdout.write(JSON.stringify(env, null, 1) + '\n'); return EXIT_OK; }
  process.stdout.write(
    '派工建议清单（type:bug > 阻塞解锁项 > type:task > 其他；In Progress ' + inProgress +
    ' 条、待用户点测 ' + waitingUser + ' 条不重复建议）\n'
  );
  for (const g of groupList) {
    process.stdout.write('\n== ' + (g.goal ? 'Goal #' + g.goal : '== 无 Goal') + ' ' + g.goalTitle + '\n');
    if (!g.items.length) { process.stdout.write('  （本组无可派项）\n'); continue; }
    for (const it of g.items) {
      process.stdout.write('  P' + it.priority + ' #' + it.number + ' [' + it.priorityName + (it.truth === '阻塞' ? '·阻塞中' : '') + '] ' + it.title + '\n');
    }
  }
  process.stdout.write('\n建议合计=' + all.length + '\n');
  return EXIT_OK;
}
function cmdSync(ctx, apply, json) {
  if (!ctx.statusField) throw new Error('Project ' + ctx.proj + ' 上没有名为 Status 的单选列');
  if (!ctx.projectId) throw new Error('取不到 project id（PVT_…）');
  const optByName = new Map((ctx.statusField.options || []).map((o) => [o.name, o.id]));
  const { rows, offBoard, driftCount } = buildRows(ctx);
  const actions = [];
  for (const r of rows) {
    if (!r.drift || !COLUMN_TRUTH.has(r.truth) || !optByName.has(r.truth)) continue;
    actions.push({
      kind: 'edit', number: r.number, to: r.truth, title: r.title,
      argv: ['project', 'item-edit', '--id', r.itemId, '--project-id', ctx.projectId, '--field-id', ctx.statusField.id, '--single-select-option-id', optByName.get(r.truth)],
    });
  }
  for (const o of offBoard) {
    if (!COLUMN_TRUTH.has(o.truth) || !optByName.has(o.truth)) continue;
    actions.push({ kind: 'add+edit', number: o.number, to: o.truth, title: o.title, url: o.url, argv: ['project', 'item-add', ctx.proj, '--owner', ctx.owner, '--url', o.url] });
  }
  const env = {
    cmd: 'sync', repo: ctx.slug, project: Number(ctx.proj), apply: !!apply, generatedAt: new Date().toISOString(),
    summary: { drift: driftCount, actions: actions.length },
    actions: actions.map((a) => ({ kind: a.kind, number: a.number, to: a.to, cmd: 'gh ' + a.argv.join(' ') })),
  };
  if (json) process.stdout.write(JSON.stringify(env, null, 1) + '\n');
  process.stdout.write(
    (apply ? 'sync --apply：把真值写回 Project ' + ctx.proj + '\n' : 'sync（dry-run 默认：加 --apply 才写板）\n') +
    '漂移=' + driftCount + ' 待执行动作=' + actions.length + '\n\n'
  );
  for (const a of actions) process.stdout.write('  ' + a.kind + ' #' + a.number + ' → ' + a.to + '\n    ' + env.actions.find((x) => x.number === a.number && x.to === a.to).cmd + '\n');
  if (!actions.length) { if (!json) process.stdout.write('无可执行动作（零漂移）。\n'); return EXIT_OK; }
  if (!apply) { process.stdout.write('\ndry-run 结束：以上命令未执行。\n'); return EXIT_OK; }
  const results = [];
  for (const a of actions) {
    if (a.kind === 'add+edit') {
      let added = null;
      try {
        added = ghJson([...a.argv, '--format', 'json']);
      } catch (e) { results.push({ number: a.number, to: a.to, ok: false, err: String(e.message || e).slice(0, 300) }); continue; }
      const newId = added && added.id;
      if (!newId) { results.push({ number: a.number, to: a.to, ok: false, err: 'item-add 未返回 item id' }); continue; }
      try {
        ghOut(['project', 'item-edit', '--id', newId, '--project-id', ctx.projectId, '--field-id', ctx.statusField.id, '--single-select-option-id', optByName.get(a.to)]);
        results.push({ number: a.number, to: a.to, ok: true });
      } catch (e) { results.push({ number: a.number, to: a.to, ok: false, err: String(e.message || e).slice(0, 300) }); }
    } else {
      try { ghOut(a.argv); results.push({ number: a.number, to: a.to, ok: true }); }
      catch (e) { results.push({ number: a.number, to: a.to, ok: false, err: String(e.message || e).slice(0, 300) }); }
    }
  }
  const failed = results.filter((r) => !r.ok);
  if (json) process.stdout.write(JSON.stringify({ cmd: 'sync', apply: true, results }, null, 1) + '\n');
  else {
    process.stdout.write('\n--apply 结果：\n');
    for (const r of results) process.stdout.write('  #' + r.number + ' → ' + r.to + '  ' + (r.ok ? 'OK' : 'FAIL: ' + r.err) + '\n');
  }
  return failed.length ? EXIT_FAIL : EXIT_OK;
}
function cmdLog(message, json) {
  if (!message) { process.stderr.write('用法：dispatch log <message>（message 不能为空）\n'); return EXIT_USAGE; }
  fs.mkdirSync(path.dirname(LOG_PATH), { recursive: true });
  if (!fs.existsSync(LOG_PATH)) {
    fs.writeFileSync(LOG_PATH, '# dispatch log\n\n调度动作留痕（scripts/dispatch.mjs log）。不入库（.tmp-work/ 被 .gitignore 覆盖）。\n\n', 'utf8');
  }
  const line = '- [' + new Date().toISOString() + '] ' + message + '\n';
  fs.appendFileSync(LOG_PATH, line, 'utf8');
  if (json) { process.stdout.write(JSON.stringify({ cmd: 'log', file: LOG_PATH, appended: line.trim() }, null, 1) + '\n'); return EXIT_OK; }
  process.stdout.write('已留痕 → ' + LOG_PATH + '\n' + line);
  return EXIT_OK;
}
export function main() {
  const parsed = parseArgs(process.argv.slice(2), {
    flags: { '--json': 'boolean', '--apply': 'boolean', '--owner': 'string', '--repo': 'string', '--project': 'number', '--help': 'boolean' },
    unknown: 'error', positional: 'collect',
  });
  if (!parsed.ok) return argFail(parsed.errors, parsed.warnings);
  const v = parsed.values;
  const sub = parsed.positional[0];
  if (!sub || sub === 'help' || v['--help']) { process.stdout.write(helpText(import.meta.url) + '\n'); return EXIT_OK; }
  if (!['state', 'plan', 'sync', 'log'].includes(sub)) {
    process.stderr.write('未知子命令：' + sub + '（可用：state / plan / sync / log）\n');
    return EXIT_USAGE;
  }
  try {
    if (sub === 'log') return cmdLog(parsed.positional.slice(1).join(' ').trim(), !!v['--json']);
    const ctx = collect(v);
    if (sub === 'state') return cmdState(ctx, !!v['--json']);
    if (sub === 'plan') return cmdPlan(ctx, !!v['--json']);
    return cmdSync(ctx, !!v['--apply'], !!v['--json']);
  } catch (e) {
    process.stderr.write('前置错误：' + (e && e.message ? e.message : String(e)) + '\n');
    return EXIT_USAGE;
  }
}
if (import.meta.url === 'file://' + process.argv[1] || process.argv[1] === fileURLToPath(import.meta.url)) {
  process.exit(main());
}

