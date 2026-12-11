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
  // ---- 第二波（BookGroup/Bookshelf/RssArticle/RssFavorite/RssReadRecord/HighlightTagRule/ChapterSpeech/HomepageModules/DatabaseMaintenance） ----
  ['entry/src/main/ets/data/BookGroupRepository.ets', 'entry/src/main/ets/data/BookGroupRepository.ts'],
  ['entry/src/main/ets/data/dao/BookGroupDao.ets', 'entry/src/main/ets/data/dao/BookGroupDao.ts'],
  ['entry/src/main/ets/data/entities/BookGroup.ets', 'entry/src/main/ets/data/entities/BookGroup.ts'],
  ['entry/src/main/ets/data/repository/BookGroupRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookGroupRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/BookshelfRepository.ets', 'entry/src/main/ets/data/repository/BookshelfRepository.ts'],
  ['entry/src/main/ets/data/entities/BookShelfItem.ets', 'entry/src/main/ets/data/entities/BookShelfItem.ts'],
  ['entry/src/main/ets/data/repository/BookshelfRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookshelfRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/RssArticleDao.ets', 'entry/src/main/ets/data/dao/RssArticleDao.ts'],
  ['entry/src/main/ets/data/entities/RssArticle.ets', 'entry/src/main/ets/data/entities/RssArticle.ts'],
  ['entry/src/main/ets/data/repository/RssArticleRepository.ets', 'entry/src/main/ets/data/repository/RssArticleRepository.ts'],
  ['entry/src/main/ets/data/repository/RssArticleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RssArticleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/RssStarDao.ets', 'entry/src/main/ets/data/dao/RssStarDao.ts'],
  ['entry/src/main/ets/data/entities/RssStar.ets', 'entry/src/main/ets/data/entities/RssStar.ts'],
  ['entry/src/main/ets/data/repository/RssFavoriteRepository.ets', 'entry/src/main/ets/data/repository/RssFavoriteRepository.ts'],
  ['entry/src/main/ets/data/repository/RssFavoriteRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RssFavoriteRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/RssReadRecordDao.ets', 'entry/src/main/ets/data/dao/RssReadRecordDao.ts'],
  ['entry/src/main/ets/data/entities/RssReadRecord.ets', 'entry/src/main/ets/data/entities/RssReadRecord.ts'],
  ['entry/src/main/ets/data/repository/RssReadRecordRepository.ets', 'entry/src/main/ets/data/repository/RssReadRecordRepository.ts'],
  ['entry/src/main/ets/data/repository/RssReadRecordRepositoryImpl.ets', 'entry/src/main/ets/data/repository/RssReadRecordRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/HighlightTagRuleDao.ets', 'entry/src/main/ets/data/dao/HighlightTagRuleDao.ts'],
  ['entry/src/main/ets/data/entities/HighlightTagRule.ets', 'entry/src/main/ets/data/entities/HighlightTagRule.ts'],
  ['entry/src/main/ets/data/repository/HighlightTagRuleRepository.ets', 'entry/src/main/ets/data/repository/HighlightTagRuleRepository.ts'],
  ['entry/src/main/ets/data/repository/HighlightTagRuleRepositoryImpl.ets', 'entry/src/main/ets/data/repository/HighlightTagRuleRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/ChapterSpeechDao.ets', 'entry/src/main/ets/data/dao/ChapterSpeechDao.ts'],
  ['entry/src/main/ets/data/entities/ChapterSpeechAnalysisEntity.ets', 'entry/src/main/ets/data/entities/ChapterSpeechAnalysisEntity.ts'],
  ['entry/src/main/ets/data/entities/ChapterSpeechSegmentEntity.ets', 'entry/src/main/ets/data/entities/ChapterSpeechSegmentEntity.ts'],
  ['entry/src/main/ets/data/repository/ChapterSpeechRepository.ets', 'entry/src/main/ets/data/repository/ChapterSpeechRepository.ts'],
  ['entry/src/main/ets/data/repository/ChapterSpeechRepositoryImpl.ets', 'entry/src/main/ets/data/repository/ChapterSpeechRepositoryImpl.ts'],
  ['entry/src/main/ets/data/dao/HomepageModuleDao.ets', 'entry/src/main/ets/data/dao/HomepageModuleDao.ts'],
  ['entry/src/main/ets/data/dao/HomepageCustomSetDao.ets', 'entry/src/main/ets/data/dao/HomepageCustomSetDao.ts'],
  ['entry/src/main/ets/data/entities/HomepageModule.ets', 'entry/src/main/ets/data/entities/HomepageModule.ts'],
  ['entry/src/main/ets/data/entities/HomepageCustomSet.ets', 'entry/src/main/ets/data/entities/HomepageCustomSet.ts'],
  ['entry/src/main/ets/domain/model/HomepageModels.ets', 'entry/src/main/ets/domain/model/HomepageModels.ts'],
  ['entry/src/main/ets/domain/gateway/HomepageModulesGateway.ets', 'entry/src/main/ets/domain/gateway/HomepageModulesGateway.ts'],
  ['entry/src/main/ets/data/repository/HomepageModulesRepository.ets', 'entry/src/main/ets/data/repository/HomepageModulesRepository.ts'],
  ['entry/src/main/ets/data/repository/HomepageModulesRepositoryImpl.ets', 'entry/src/main/ets/data/repository/HomepageModulesRepositoryImpl.ts'],
  ['entry/src/main/ets/domain/gateway/DatabaseMaintenanceGateway.ets', 'entry/src/main/ets/domain/gateway/DatabaseMaintenanceGateway.ts'],
  ['entry/src/main/ets/data/repository/DatabaseMaintenanceRepository.ets', 'entry/src/main/ets/data/repository/DatabaseMaintenanceRepository.ts'],
  ['entry/src/main/ets/data/repository/DatabaseMaintenanceRepositoryImpl.ets', 'entry/src/main/ets/data/repository/DatabaseMaintenanceRepositoryImpl.ts'],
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
  // wave2：RSS 家族实体继承 BaseRssArticle（深链 AnalyzeRule/RssBigData 不进树）→ 指向 case 替身；
  // @kit.ArkTS（Charsets）→ kit 空壳替身。两者均 README「证据边界」登记。
  const stubbed = extended
    .replace(/(from\s+)(['"])[^'"]*BaseRssArticle\.ts\2/g, (m, pre, q) => pre + q + '../../stubs/BaseRssArticleStub.ts' + q)
    .replace(/(from\s+)(['"])@kit\.ArkTS\2/g, (m, pre, q) => pre + q + '../../stubs/KitArkTs.ts' + q);
  return deEnum(stubbed);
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
  '  static executedSql: string[] = [];\n' +
  '  static async withTransaction<T>(fn: () => Promise<T>): Promise<T> { return await fn(); }\n' +
  '  static getStore(): { executeSql: (sql: string) => Promise<void> } {\n' +
  '    return { executeSql: async (sql: string) => { AppDatabase.executedSql.push(sql); } };\n' +
  '  }\n' +
  '}\n');
  mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
  writeFileSync(join(TREE, 'entry/src/main/ets/stubs/BaseRssArticleStub.ts'),
    '// case 替身：BaseRssArticle 深链（AnalyzeRule/RssBigData）不进本 case 树；字段 origin/link/variable 与真身同名；\n' +
    '// variableMap 懒解析语义不在本 case 证明内（README 证据边界）。\n' +
    'export class BaseRssArticle { origin: string = \'\'; link: string = \'\'; variable: string | null = null; }\n');
  writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'),
    '// case 替身：@kit.ArkTS 空壳（Charsets 的 util.TextDecoder 不在本 case 断言路径）。\n' +
    'export const util: Record<string, Object> = {};\n');
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
