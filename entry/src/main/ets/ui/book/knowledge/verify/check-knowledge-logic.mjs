#!/usr/bin/env node
/**
 * 知识模块纯逻辑冒烟（不依赖 HarmonyOS SDK）。
 *
 * 覆盖 KnowledgeModels.ets 里从上游搬过来的纯函数语义：
 *   - 别名文本 <-> JSON（上游 String.toAliasesJson / toAliasesText：按 , ， 换行 切分、去空、去重）
 *   - 标签 / 关键词 JSON 数组读写（上游 GSON.fromJsonArray / toJson）
 *   - toIntOrNull（上游 String.toIntOrNull：空串与非数字都回 null，用于章节范围"不限"）
 *   - coerceLimit（上游 limit.coerceIn：搜索人物 1..30 等）
 *   - CharacterRole.order（上游 ROLE_ORDER：男主0 女主1 男配2 女配3 其它99）
 *   - KnowledgeType.label / VoiceGender.label / VoiceAgeBand.label 的中文标签
 *   - randomUuid 形状
 *
 * 用法：node harmony/entry/src/main/ets/ui/book/knowledge/verify/check-knowledge-logic.mjs
 * 退出码：0 全绿；1 有差异。
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ETS = path.resolve(HERE, '../../../..');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'w6-knowledge-'));

const source = fs.readFileSync(path.join(ETS, 'ui/book/knowledge/KnowledgeModels.ets'), 'utf8');
const runnable = source
  .replace(/import\s+type\s*\{[\s\S]*?\}\s*from\s*'[^']*';\n?/g, '')
  .replace(/import\s*\{[\s\S]*?\}\s*from\s*'[^']*';\n?/g, '')
  .replace(/from '(\.[^']*)'/g, (m, spec) => spec.endsWith('.ts') ? m : "from '" + spec + ".ts'");
fs.writeFileSync(path.join(tmp, 'KnowledgeModels.ts'), runnable);

const models = await import(pathToFileURL(path.join(tmp, 'KnowledgeModels.ts')).href);
const problems = [];
function check(name, condition, detail) {
  if (!condition) {
    problems.push(name + (detail ? '：' + detail : ''));
  }
}

/* 别名文本 <-> JSON */
check('别名 JSON -> 文本', models.KnowledgeJson.aliasesToText('["a","b"]') === 'a, b');
check('别名文本 -> JSON（逗号/中文逗号/换行）',
  models.KnowledgeJson.aliasesFromText('a, b，c\nd, a') === '["a","b","c","d"]',
  models.KnowledgeJson.aliasesFromText('a, b，c\nd, a'));
check('空别名', models.KnowledgeJson.aliasesFromText('') === '[]');
check('非法 JSON 回空数组', models.KnowledgeJson.toStringList('not json').length === 0);
check('null JSON 回空数组', models.KnowledgeJson.toStringList(null).length === 0);

/* 标签数组 */
check('标签去重', models.KnowledgeJson.fromStringList(['x', 'y', 'x']) === '["x","y"]');

/* toIntOrNull */
check('空串 -> null', models.toIntOrNull('') === null);
check('空白串 -> null', models.toIntOrNull('   ') === null);
check('非数字 -> null', models.toIntOrNull('abc') === null);
check('数字', models.toIntOrNull('12') === 12);
check('负数', models.toIntOrNull('-3') === -3);

/* coerceLimit */
check('limit 下限', models.coerceLimit(0, 1, 30) === 1);
check('limit 上限', models.coerceLimit(999, 1, 500) === 500);
check('limit 区间内', models.coerceLimit(50, 1, 80) === 50);

/* 角色排序 */
check('男主排最前', models.CharacterRole.order('male_lead') === 0);
check('女配第三', models.CharacterRole.order('female_supporting') === 3);
check('未分类最后', models.CharacterRole.order('') === 99);

/* 中文标签 */
check('知识类型标签', models.KnowledgeType.label('world_rule') === '世界规则');
check('声音性别标签', models.VoiceGender.label('female') === '女声');
check('声音池标签', models.VoiceAgeBand.label('young_adult') === '青年');
check('角色标签', models.CharacterRole.label('male_lead') === '男主');

/* uuid 形状 */
check('uuid 非空', models.randomUuid().length > 10);
check('uuid 唯一', models.randomUuid() !== models.randomUuid());

fs.rmSync(tmp, { recursive: true, force: true });
if (problems.length === 0) {
  console.log('知识模块逻辑冒烟：通过（别名/标签/关键词 JSON、toIntOrNull、limit 夹取、角色排序、中文标签、uuid）');
  process.exit(0);
}
console.log('知识模块逻辑冒烟：' + problems.length + ' 项失败');
for (const problem of problems) {
  console.log('  - ' + problem);
}
process.exit(1);
