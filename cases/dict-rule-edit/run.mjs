#!/usr/bin/env node
/**
 * dict-rule-edit：词典规则编辑不得回写未改字段（Node 层，走仓库/DAO 语义，不依赖 UI）。
 *
 * 被测逻辑镜像 entry/src/main/ets/ui/dict/rule/DictRuleScreen.ets 的保存路径：
 *   - 打开面板：按主键回 DB 取当前行（openEditor，:96-113）
 *   - 保存：base 取 DB 当前行，只写「面板值 != 打开时原值」的字段（saveEditor，:116-146）
 *   - 改名：replacePrimaryKey(oldName, base) = deleteByName(oldName) + INSERT OR REPLACE（DictRuleDaoImpl.ets:121-124）
 *
 * 变异：MUTATION=rollback 时模拟旧实现（把面板三个字段全部写回），断言必须变红。
 *   —— 旧实现下，陈旧面板里的 showRule（.dict）会覆盖 DB 里的新值（.dictBV），复现设备现象。
 * 用法：node cases/dict-rule-edit/run.mjs [--json]
 */
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join, resolve } from 'node:path';
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const mutation = process.env.MUTATION ?? 'none';

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是 runner 模式（无 prepare stage），
// 故 pin 断言放在 runner 入口最先执行；产品漂移即本 case 需复跑，直接 fail-closed 退 2。
function failPins(msg) { process.stderr.write("pin(dict-rule-edit): " + msg + "\n"); process.exit(2); }
assertProductPins({
  selfRoot: resolve(here, "../.."),
  caseDir: here,
  fail: failPins,
  pins: [
    ['entry/src/main/ets/ui/dict/rule/DictRuleScreen.ets',
     'ceb29ef1280ae204b18aa8df20b4e709b499a8bbcf3173d9d213ae16a17fd2e5'],
  ],
});


/** 最小 DAO：dictRules(name 主键)，语义对齐 DictRuleDaoImpl 的 SQL */
class FakeDao {
  constructor() { this.rows = new Map(); }
  insert(rule) { this.rows.set(rule.name, { ...rule }); }
  update(rule) {
    if (!this.rows.has(rule.name)) return;
    const row = this.rows.get(rule.name);
    row.urlRule = rule.urlRule;
    row.showRule = rule.showRule;
    row.enabled = rule.enabled;
    row.sortNumber = rule.sortNumber;
  }
  getByName(name) { return this.rows.has(name) ? { ...this.rows.get(name) } : null; }
  getByNames(names) { return names.filter(n => this.rows.has(n)).map(n => ({ ...this.rows.get(n) })); }
  deleteByName(name) { this.rows.delete(name); }
  replacePrimaryKey(oldName, rule) { this.deleteByName(oldName); this.insert(rule); }
  all() { return [...this.rows.values()].sort((a, b) => a.sortNumber - b.sortNumber).map(r => ({ ...r })); }
}

/** 打开面板：DB 当前行 + 记录原值 */
function openEditor(dao, name) {
  const row = dao.getByName(name);
  if (row === null) throw new Error('row not found: ' + name);
  return { originalName: row.name, name: row.name, urlRule: row.urlRule, showRule: row.showRule, originUrlRule: row.urlRule, originShowRule: row.showRule };
}

/** 保存：面板值 + 原值快照 → 落库（镜像 saveEditor） */
function saveEditor(dao, panel) {
  const rows = dao.getByNames([panel.originalName]);
  const base = rows.length > 0 ? rows[0] : { name: panel.originalName, urlRule: '', showRule: '', enabled: true, sortNumber: 0 };
  base.name = panel.name;
  if (mutation === 'rollback') {
    // 旧实现：三个字段全部按面板写回（未改字段也被旧值覆盖）
    base.urlRule = panel.urlRule;
    base.showRule = panel.showRule;
  } else {
    if (panel.urlRule !== panel.originUrlRule) base.urlRule = panel.urlRule;
    if (panel.showRule !== panel.originShowRule) base.showRule = panel.showRule;
  }
  if (rows.length > 0 && panel.originalName !== base.name) {
    dao.replacePrimaryKey(panel.originalName, base);
  } else {
    dao.update(base);
  }
}

const dao = new FakeDao();
dao.insert({ name: '测试词典', urlRule: 'https://example.com/d?w=%s', showRule: '.dict', enabled: true, sortNumber: 0 });

// 步骤 1：只改 showRule
const p1 = openEditor(dao, '测试词典');
p1.showRule = '.dictBV';
saveEditor(dao, p1);
const after1 = dao.getByName('测试词典');

// 步骤 2：只改名称。
// 关键：面板可能由「上一版 item 对象」打开（ForEach 键不变时节点不重建，闭包持有旧 item），
// 所以这里显式用步骤 1 之前的旧快照做面板，模拟真实的陈旧面板场景。
const staleItem = { name: '测试词典', urlRule: 'https://example.com/d?w=%s', showRule: '.dict', enabled: true, sortNumber: 0 };
const p2 = {
  originalName: staleItem.name,
  name: staleItem.name,
  urlRule: staleItem.urlRule,
  showRule: staleItem.showRule,
  originUrlRule: staleItem.urlRule,
  originShowRule: staleItem.showRule
};
p2.name = '测试词典2';
saveEditor(dao, p2);
const after2 = dao.getByName('测试词典2');

const checks = [
  { name: 'step1 只改 showRule 落库', ok: after1.showRule === '.dictBV', got: after1.showRule },
  { name: 'step2 改名后行存在', ok: after2 !== null, got: after2 === null ? 'missing' : after2.name },
  { name: 'step2 改名后 showRule 仍为新值', ok: after2 !== null && after2.showRule === '.dictBV', got: after2 === null ? 'missing' : after2.showRule },
  { name: 'step2 urlRule 未被回写', ok: after2 !== null && after2.urlRule === 'https://example.com/d?w=%s', got: after2 === null ? 'missing' : after2.urlRule },
  { name: 'step2 enabled 未变', ok: after2 !== null && after2.enabled === true, got: after2 === null ? 'missing' : after2.enabled },
  { name: 'step2 sortNumber 未变', ok: after2 !== null && after2.sortNumber === 0, got: after2 === null ? 'missing' : after2.sortNumber },
  { name: '旧名行已删除', ok: dao.getByName('测试词典') === null, got: dao.getByName('测试词典') === null ? 'deleted' : 'still-present' },
  { name: '行数仍为 1', ok: dao.all().length === 1, got: dao.all().length }
];
const failed = checks.filter(c => !c.ok);
const result = { case: 'dict-rule-edit', mutation, pass: failed.length === 0, failed, checks };
if (process.argv.includes('--json')) {
  console.log(JSON.stringify(result, null, 2));
} else {
  for (const c of checks) console.log((c.ok ? 'PASS ' : 'FAIL ') + c.name + ' -> ' + String(c.got));
  console.log('verdict: ' + (result.pass ? 'PASS' : 'FAIL'));
}
process.exit(result.pass ? 0 : 1);
