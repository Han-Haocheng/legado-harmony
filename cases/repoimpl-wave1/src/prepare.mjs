#!/usr/bin/env node
// cases/repoimpl-wave1/src/prepare.mjs —— stages[0]：把被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 复制集/替换规则与 README「证据边界」一致：真身 8 Impl + 2 小件 + DAO 契约 + 实体 + 领域模型；
// AppDatabase 落 case 替身（顺序语义）；import 无扩展名补 .ts；enum 机械展开。
// fail-closed：任一被测文件缺失 exit 2。
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const COPY_SET = [
  ['entry/src/main/ets/data/dao/BookmarkDao.ets', 'entry/src/main/ets/data/dao/BookmarkDao.ts'],
  ['entry/src/main/ets/data/dao/TxtTocRuleDao.ets', 'entry/src/main/ets/data/dao/TxtTocRuleDao.ts'],
  ['entry/src/main/ets/data/dao/ReplaceRuleDao.ets', 'entry/src/main/ets/data/dao/ReplaceRuleDao.ts'],
  ['entry/src/main/ets/data/dao/TagGroupRuleDao.ets', 'entry/src/main/ets/data/dao/TagGroupRuleDao.ts'],
  ['entry/src/main/ets/data/dao/DictRuleDao.ets', 'entry/src/main/ets/data/dao/DictRuleDao.ts'],
  ['entry/src/main/ets/data/dao/RuleSubDao.ets', 'entry/src/main/ets/data/dao/RuleSubDao.ts'],
  ['entry/src/main/ets/data/dao/ReadAloudVoiceDao.ets', 'entry/src/main/ets/data/dao/ReadAloudVoiceDao.ts'],
  ['entry/src/main/ets/data/dao/HttpTTSDao.ets', 'entry/src/main/ets/data/dao/HttpTTSDao.ts'],
  ['entry/src/main/ets/data/entities/Bookmark.ets', 'entry/src/main/ets/data/entities/Bookmark.ts'],
  ['entry/src/main/ets/data/entities/TxtTocRule.ets', 'entry/src/main/ets/data/entities/TxtTocRule.ts'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets', 'entry/src/main/ets/data/entities/ReplaceRule.ts'],
  ['entry/src/main/ets/data/entities/TagGroupRule.ets', 'entry/src/main/ets/data/entities/TagGroupRule.ts'],
  ['entry/src/main/ets/data/entities/DictRule.ets', 'entry/src/main/ets/data/entities/DictRule.ts'],
  ['entry/src/main/ets/data/entities/RuleSub.ets', 'entry/src/main/ets/data/entities/RuleSub.ts'],
  ['entry/src/main/ets/data/entities/HttpTTS.ets', 'entry/src/main/ets/data/entities/HttpTTS.ts'],
  ['entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ets', 'entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ts'],
  ['entry/src/main/ets/data/entities/BookVoiceBindingEntity.ets', 'entry/src/main/ets/data/entities/BookVoiceBindingEntity.ts'],
  ['entry/src/main/ets/data/repository/BookmarkRepository.ets', 'entry/src/main/ets/data/repository/BookmarkRepository.ts'],
  ['entry/src/main/ets/data/repository/TxtTocRuleRepository.ets', 'entry/src/main/ets/data/repository/TxtTocRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/ReplaceRuleRepository.ets', 'entry/src/main/ets/data/repository/ReplaceRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/TagGroupRuleRepository.ets', 'entry/src/main/ets/data/repository/TagGroupRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/DictRuleRepository.ets', 'entry/src/main/ets/data/repository/DictRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/RuleSubscriptionRepository.ets', 'entry/src/main/ets/data/repository/RuleSubscriptionRepository.ts'],
  ['entry/src/main/ets/data/repository/ReadAloudVoiceRepository.ets', 'entry/src/main/ets/data/repository/ReadAloudVoiceRepository.ts'],
  ['entry/src/main/ets/data/repository/HttpTtsRepository.ets', 'entry/src/main/ets/data/repository/HttpTtsRepository.ts'],
  ['entry/src/main/ets/data/repository/BookmarkRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookmarkRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/TxtTocRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/TxtTocRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/ReplaceRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/ReplaceRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/TagGroupRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/TagGroupRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/DictRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/DictRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/RuleSubscriptionRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RuleSubscriptionRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/ReadAloudVoiceRepositoryImpl.ets', 'entry/src/main/ets/data/repository/ReadAloudVoiceRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/HttpTtsRepositoryImpl.ets', 'entry/src/main/ets/data/repository/HttpTtsRepositoryImpl.ts'],
  ['entry/src/main/ets/utils/JavaRegexCompat.ets', 'entry/src/main/ets/utils/JavaRegexCompat.ts'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', 'entry/src/main/ets/help/config/settings/SettingsEnums.ts'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', 'entry/src/main/ets/model/audio/ReadAloudTypes.ts'],
  ['entry/src/main/ets/domain/model/readaloud/BookVoiceBinding.ets', 'entry/src/main/ets/domain/model/readaloud/BookVoiceBinding.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechHash.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechHash.ts'],
  ['entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ets', 'entry/src/main/ets/domain/usecase/SyncReadAloudVoicesUseCase.ts'],
  ['entry/src/main/ets/domain/usecase/SyncHttpTtsCatalogUseCase.ets', 'entry/src/main/ets/domain/usecase/SyncHttpTtsCatalogUseCase.ts'],
  ['entry/src/main/ets/help/readaloud/speech/HttpTtsCatalogExporter.ets', 'entry/src/main/ets/help/readaloud/speech/HttpTtsCatalogExporter.ts'],
];

/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象 */
function deEnum(text) {
  return text.replace(/export enum (\w+) \{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq < 0) return null;
        const key = line.slice(0, eq).trim();
        let value = line.slice(eq + 1).trim().replace(/,$/, '');
        if (/^'(.*)'$/.test(value)) value = JSON.stringify(value.slice(1, -1));
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}

/** import 后缀 .ets → .ts；无扩展名相对导入补 .ts；enum 展开 */
function toRunnable(text) {
  const swapped = text.replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const extended = swapped.replace(/(from\s+)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  return deEnum(extended);
}

function fail(message) {
  process.stderr.write('prepare(repoimpl-wave1): ' + message + '\n');
  process.exit(2);
}

// 第一遍：读源 + 收集全部 export interface 名（strip-types 擦接口 → import 它们必须写 import type）
const rendered = new Map();
const ifaceNames = new Set();
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  rendered.set(dst, toRunnable(readFileSync(from, 'utf8')));
  for (const m of rendered.get(dst).matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
}
// 第二遍：拆 import——绑定名落在接口集里的移进 import type
const splitImports = (text) => text.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"])/g, (m, bindings, fromPart) => {
  const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
  const types = names.filter((n) => ifaceNames.has(n));
  const values = names.filter((n) => !ifaceNames.has(n));
  const parts = [];
  if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
  if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
  return parts.join('\n');
});

rmSync(join(HERE, '..', '.tmp'), { recursive: true, force: true });
for (const [, dst] of COPY_SET) {
  const to = join(TREE, dst);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, splitImports(rendered.get(dst)));
}
// 替身：AppDatabase.withTransaction（顺序语义；真身的嵌套去重/回滚不在本 case 证明内，见 README 证据边界）
mkdirSync(join(TREE, 'entry/src/main/ets/data'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/data/AppDatabase.ts'),
  'export class AppDatabase {\n' +
  '  static async withTransaction<T>(fn: () => Promise<T>): Promise<T> { return await fn(); }\n' +
  '}\n');
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
