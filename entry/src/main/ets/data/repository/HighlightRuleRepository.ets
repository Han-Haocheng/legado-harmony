import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import {
  HighlightRuleAssetTransfer,
  isReadableHighlightBackground,
  isReadableHighlightFont
} from './HighlightRuleAssetTransfer';
import { HighlightRuleDao } from '../dao/HighlightRuleDao';
import { CastCharacterDao } from '../dao/CastCharacterDao';
import { HighlightRule } from '../entities/HighlightRule';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { PreferKey } from '../../constant/PreferKey';
import { Logger } from '../../utils/AppLog';

/**
 * 高亮规则仓储。上游：`app/src/main/java/io/legado/app/data/repository/HighlightRuleRepository.kt`（431 行）。
 *
 * 1:1 面：14 个成员（load / loadEnabled / save / saveForConfig / delete / removeConfigBinding / reset /
 * createBackupData / restoreBackupData / sanitizeRule / createDefaultRules + 三个私有：cleanupUnusedBgImages /
 * castBubblePaths / restoreRuleBgImage）与上游同名同序；BackupData 三字段一致；
 * 文件级 `String.configNames()` / `List<String>.toJsonArray()` 以同名自由函数搬到本文件末尾。
 *
 * `load` / `loadEnabled` 与上游一致：先过 `HighlightRuleAssetTransfer.clearUnreadableReferences`，
 *   把引用已失效的背景图/字体路径置空，并逐条回写有变化的规则（该模块已落地）。
 *
 * C 类平台替身：
 *  - `Context` → 构造注入 UIAbilityContext（由其派生 filesDir 与资源管理器），三个开关走 AppConfigStore 静态读写；
 *  - `File` → @kit.CoreFileKit fileIo（cp/rm/readdir），可证=同目录同名同内容，失效=无 POSIX 权限位语义；
 *  - GSON 的 `fromJsonArray<String>`/`toJson` → JSON.parse/JSON.stringify（configName 是字符串数组）。
 */
const MAX_MATCH_SPACING_DP: number = 40;

/** 上游 data class BackupData(rules, dialogEnabled, bookTitleEnabled, bracketNoteEnabled) */
export class HighlightRuleBackupData {
  rules: HighlightRule[] = [];
  dialogEnabled: boolean = true;
  bookTitleEnabled: boolean = true;
  bracketNoteEnabled: boolean = true;
}

export class HighlightRuleRepository {
  /** 上游 companion object const backupFileName */
  static readonly BACKUP_FILE_NAME: string = 'highlightRule.json';

  private readonly dao: HighlightRuleDao;
  private readonly castCharacterDao: CastCharacterDao;
  private readonly context: common.UIAbilityContext;
  private readonly filesDir: string;

  constructor(dao: HighlightRuleDao, castCharacterDao: CastCharacterDao,
              context: common.UIAbilityContext) {
    this.dao = dao;
    this.castCharacterDao = castCharacterDao;
    this.context = context;
    this.filesDir = context.filesDir;
  }

  /** 上游 fun load(configName): List<HighlightRule> */
  async load(configName: string): Promise<HighlightRule[]> {
    const all: HighlightRule[] = await this.dao.getAll();
    const filtered: HighlightRule[] = [];
    for (const rule of all) {
      if (HighlightRuleRepository.matchesConfig(rule, configName)) filtered.push(rule);
    }
    return await this.clearUnreadableReferences(filtered);
  }

  /**
   * 整表读取（dao.getAll）：上游在其内部用 dao.getAll() 组装，本端摘成方法，
   * 供「同步端口 + 异步仓储」之间的适配器预热快照用（ReadStyleHighlightRulePort 是同步契约）。
   */
  async loadAll(): Promise<HighlightRule[]> {
    return await this.dao.getAll();
  }

  /** 上游 fun loadEnabled(configName) */
  async loadEnabled(configName: string): Promise<HighlightRule[]> {
    const all: HighlightRule[] = await this.dao.getEnabled();
    const filtered: HighlightRule[] = [];
    for (const rule of all) {
      if (HighlightRuleRepository.matchesConfig(rule, configName)) filtered.push(rule);
    }
    return await this.clearUnreadableReferences(filtered);
  }

  /** 上游 fun save(configName, rules)：configName 空白即全局规则 */
  async save(configName: string, rules: HighlightRule[]): Promise<void> {
    await this.saveForConfig(rules, configName.trim().length === 0 ? null : configName);
  }

  /** 上游 fun saveForConfig(rules, configName)：只替换当前排版绑定的规则，不动其它排版 */
  async saveForConfig(rules: HighlightRule[], configName: string | null): Promise<void> {
    const sanitized: HighlightRule[] = [];
    for (let index = 0; index < rules.length; index++) {
      const rule: HighlightRule = this.sanitizeRule(rules[index]);
      rule.position = index;
      sanitized.push(rule);
    }
    if (configName === null || configName.trim().length === 0) {
      await this.dao.replaceGlobal(sanitized);
    } else {
      const allRules: HighlightRule[] = await this.dao.getAll();
      const oldBound: HighlightRule[] = [];
      for (const rule of allRules) {
        const bound: string | null = rule.configName;
        if (bound !== null && bound.trim().length > 0
          && HighlightRuleRepository.matchesConfig(rule, configName)) {
          oldBound.push(rule);
        }
      }
      const newIds: Set<string> = new Set<string>();
      for (const rule of sanitized) newIds.add(rule.id);
      for (const old of oldBound) {
        if (newIds.has(old.id)) continue;
        const names: string[] = HighlightRuleRepository.configNames(old.configName);
        const remaining: string[] = names.filter((name: string) => name !== configName);
        if (remaining.length === 0) {
          await this.dao.delete(old);
        } else {
          const copy: HighlightRule = HighlightRuleRepository.cloneOf(old);
          copy.configName = HighlightRuleRepository.toJsonArray(remaining);
          await this.dao.update(copy);
        }
      }
      await this.dao.insertAll(sanitized);
    }
    await this.cleanupUnusedBgImages();
  }

  /** 上游 fun delete(rule) */
  async delete(rule: HighlightRule): Promise<void> {
    await this.dao.delete(rule);
    await this.cleanupUnusedBgImages();
  }

  /** 上游 fun removeConfigBinding(configName) */
  async removeConfigBinding(configName: string): Promise<void> {
    if (configName.trim().length === 0) return;
    const all: HighlightRule[] = await this.dao.getAll();
    for (const rule of all) {
      const names: string[] = HighlightRuleRepository.configNames(rule.configName);
      if (names.indexOf(configName) < 0) continue;
      const remaining: string[] = names.filter((name: string) => name !== configName);
      const copy: HighlightRule = HighlightRuleRepository.cloneOf(rule);
      copy.configName = remaining.length > 0 ? HighlightRuleRepository.toJsonArray(remaining) : null;
      await this.dao.update(copy);
    }
  }

  /** 上游 fun reset(configName): List<HighlightRule> */
  async reset(configName: string): Promise<HighlightRule[]> {
    const defaults: HighlightRule[] = this.createDefaultRules();
    let rules: HighlightRule[] = defaults;
    if (configName.trim().length > 0) {
      rules = [];
      for (const rule of defaults) {
        const copy: HighlightRule = HighlightRuleRepository.cloneOf(rule);
        copy.id = HighlightRuleRepository.newRuleId(rule);
        copy.configName = HighlightRuleRepository.toJsonArray([configName]);
        rules.push(copy);
      }
    }
    if (configName.trim().length === 0) {
      await this.dao.replaceGlobal(rules);
    } else {
      await this.saveForConfig(rules, configName);
    }
    return rules;
  }

  /** 上游 fun createBackupData(configName): BackupData */
  async createBackupData(configName: string): Promise<HighlightRuleBackupData> {
    const data = new HighlightRuleBackupData();
    data.rules = await this.load(configName);
    data.dialogEnabled = HighlightRuleRepository.readBoolean(PreferKey.highlightRuleDialog, true);
    data.bookTitleEnabled = HighlightRuleRepository.readBoolean(PreferKey.highlightRuleBookTitle, true);
    data.bracketNoteEnabled = HighlightRuleRepository.readBoolean(PreferKey.highlightRuleBracketNote, true);
    return data;
  }

  /** 上游 fun restoreBackupData(backupData, backupRootPath)：全量替换 */
  async restoreBackupData(backupData: HighlightRuleBackupData,
                          backupRootPath: string | null = null): Promise<void> {
    const rules: HighlightRule[] = [];
    for (const rule of backupData.rules) {
      const safeRule: HighlightRule = this.sanitizeRule(rule);
      safeRule.bgImage = this.restoreRuleBgImage(backupRootPath, safeRule.bgImage);
      rules.push(safeRule);
    }
    await this.dao.replaceAll(rules);
    await this.cleanupUnusedBgImages();
    await AppConfigStore.putBoolean(PreferKey.highlightRuleDialog, backupData.dialogEnabled);
    await AppConfigStore.putBoolean(PreferKey.highlightRuleBookTitle, backupData.bookTitleEnabled);
    await AppConfigStore.putBoolean(PreferKey.highlightRuleBracketNote, backupData.bracketNoteEnabled);
  }

  /** 上游 fun sanitizeRule(rule)：40 个字段逐个兜底 + 区间钳制（整体 copy 语义） */
  sanitizeRule(rule: HighlightRule): HighlightRule {
    const copy: HighlightRule = HighlightRuleRepository.cloneOf(rule);
    copy.name = rule.name ?? '';
    copy.pattern = rule.pattern ?? '';
    copy.sampleText = rule.sampleText ?? '';
    const id: string = (rule.id ?? '').trim();
    copy.id = id.length > 0 ? id : HighlightRuleRepository.fallbackId(copy.name, copy.pattern);
    copy.targetScope = HighlightRuleRepository.normalizeTargetScope(rule.targetScope);
    copy.enabled = rule.enabled ?? true;
    copy.position = Number.isNaN(rule.position) ? 0 : rule.position;
    copy.borderWidth = HighlightRuleRepository.clamp(rule.borderWidth ?? 1, 0.5, 10);
    copy.borderRadius = HighlightRuleRepository.clamp(rule.borderRadius ?? 4, 0, 24);
    copy.underlineMode = HighlightRuleRepository.clampInt(rule.underlineMode ?? 0, 0, 7);
    copy.underlineWidth = HighlightRuleRepository.clamp(rule.underlineWidth ?? 1, 0.1, 10);
    copy.underlineOffset = HighlightRuleRepository.clamp(rule.underlineOffset ?? 2, 0, 20);
    copy.underlineSvgPath = rule.underlineSvgPath ?? null;
    const bgImage: string | null = rule.bgImage ?? null;
    copy.bgImage = bgImage !== null && bgImage.trim().length > 0 ? bgImage : null;
    copy.bgImageFit = HighlightRuleRepository.clampInt(rule.bgImageFit ?? 0, 0, 3);
    copy.bgImageScale = HighlightRuleRepository.clamp(rule.bgImageScale ?? 1, 0.1, 5);
    const configName: string | null = rule.configName ?? null;
    copy.configName = configName !== null && configName.trim().length > 0 ? configName : null;
    const fontPath: string | null = rule.fontPath ?? null;
    copy.fontPath = fontPath !== null && fontPath.trim().length > 0 ? fontPath : null;
    copy.fontWeight = HighlightRuleRepository.clampInt(rule.fontWeight ?? 400, 300, 700);
    copy.isItalic = rule.isItalic ?? false;
    copy.fontSizeOffset = HighlightRuleRepository.clampInt(rule.fontSizeOffset ?? 0, -10, 10);
    copy.npLeft = HighlightRuleRepository.clamp(rule.npLeft ?? 0.1, 0, 1);
    copy.npRight = HighlightRuleRepository.clamp(rule.npRight ?? 0.1, 0, 1);
    copy.npTop = HighlightRuleRepository.clamp(rule.npTop ?? 0.1, 0, 1);
    copy.npBottom = HighlightRuleRepository.clamp(rule.npBottom ?? 0.1, 0, 1);
    copy.manualNineSlice = rule.manualNineSlice ?? true;
    copy.letterSpacingBefore = HighlightRuleRepository.clamp(rule.letterSpacingBefore ?? 0, 0, MAX_MATCH_SPACING_DP);
    copy.letterSpacingAfter = HighlightRuleRepository.clamp(rule.letterSpacingAfter ?? 0, 0, MAX_MATCH_SPACING_DP);
    copy.lineSpacingTop = HighlightRuleRepository.clamp(rule.lineSpacingTop ?? 0, 0, MAX_MATCH_SPACING_DP);
    copy.lineSpacingBottom = HighlightRuleRepository.clamp(rule.lineSpacingBottom ?? 0, 0, MAX_MATCH_SPACING_DP);
    copy.bgLengthOffsetLeft = HighlightRuleRepository.clamp(rule.bgLengthOffsetLeft ?? 0,
      -MAX_MATCH_SPACING_DP, MAX_MATCH_SPACING_DP);
    copy.bgLengthOffsetRight = HighlightRuleRepository.clamp(rule.bgLengthOffsetRight ?? 0,
      -MAX_MATCH_SPACING_DP, MAX_MATCH_SPACING_DP);
    return copy;
  }

  /** 上游 private fun clearUnreadableReferences(rules)：清掉不可读引用并回写有变化的规则 */
  private async clearUnreadableReferences(rules: HighlightRule[]): Promise<HighlightRule[]> {
    const cleaned: HighlightRule[] = await HighlightRuleAssetTransfer.clearUnreadableReferences(
      rules,
      (path: string): Promise<boolean> => isReadableHighlightBackground(this.context, path),
      (path: string): Promise<boolean> => isReadableHighlightFont(this.context, path));
    for (let index = 0; index < rules.length; index++) {
      const original: HighlightRule = rules[index];
      const updated: HighlightRule = cleaned[index];
      if (original.bgImage !== updated.bgImage || original.fontPath !== updated.fontPath) {
        await this.dao.update(updated);
      }
    }
    return cleaned;
  }

  private static normalizeTargetScope(value: number): number {
    if (value === 0 || value === 1 || value === 2) return value;
    return 0;
  }

  /** 上游 fun createDefaultRules(): List<HighlightRule>（12 条，样式与预设清单不同，各自独立） */
  createDefaultRules(): HighlightRule[] {
    const dialogEnabled: boolean = HighlightRuleRepository.readBoolean(PreferKey.highlightRuleDialog, true);
    const bookTitleEnabled: boolean = HighlightRuleRepository.readBoolean(PreferKey.highlightRuleBookTitle, true);
    const bracketNoteEnabled: boolean = HighlightRuleRepository.readBoolean(PreferKey.highlightRuleBracketNote, true);
    const rules: HighlightRule[] = [];

    rules.push(HighlightRuleRepository.build('dialog_default', '对话高亮',
      '“[^\\u201d\\n]{1,120}\\u201d|"[^"\\n]{1,120}"|「[^」\\n]{1,120}」|『[^』\\n]{1,120}』',
      '她轻声说：“今晚就出发。”', 0, dialogEnabled, 0, 0xFFFF8C00, null, 0, 1, 2));
    rules.push(HighlightRuleRepository.build('book_title_default', '书名号高亮',
      '《[^》\\n]{1,80}》', '最近在重读《百年孤独》，节奏依然很稳。', 1, bookTitleEnabled, 1,
      null, 0xFF63C37D, 3, 0.5, 2));
    rules.push(HighlightRuleRepository.build('bracket_note_default', '括号标注高亮',
      '（[^（）\\n]{1,80}）|\\([^()\\n]{1,80}\\)|【[^】\\n]{1,80}】|\\[[^\\]\\n]{1,80}]',
      '他停了一下（像是忽然想起了什么）。', 2, bracketNoteEnabled, 2,
      0xFF8F959E, 0xFF5A8DEE, 2, 0.5, 2));
    rules.push(HighlightRuleRepository.build('title_emphasis_default', '标题强调',
      '(?m)^\\s{0,2}(?:第[0-9零〇一二两三四五六七八九十百千万IVXLCDMivxlcdm]{1,12}[章节卷回部篇集幕]|序章|楔子|引子|终章|尾声|后记|番外)[^\\n]{0,40}$',
      '第一章 雨夜来客', 3, true, 3, 0xFF333333, 0xFF7C5634, 4, 1, 2));
    rules.push(HighlightRuleRepository.build('thought_default', '心理活动',
      '（[^）\\n]{0,40}(?:心想|暗道|心道|想到|寻思着|琢磨|嘀咕)[^）\\n]{0,40}）',
      '她心中一紧（暗道不对，这里一定有问题）。', 4, false, 4,
      0xFF9370DB, 0xFF9370DB, 1, 0.5, 2));
    rules.push(HighlightRuleRepository.build('narrator_default', '旁白说明',
      '(?:未完待续|待续|下文再表|按：?|注：?)[^\\n]{0,40}|（(?:注|旁白|作者有话说)[:：][^）\\n]{0,40}）',
      '（注：此处时间线与前文同步）', 5, false, 5, 0xFF708090, null, 0, 1, 2));
    rules.push(HighlightRuleRepository.build('emphasis_default', '重点强调',
      '(?:\\*\\*|__)[^\\n*_]{1,40}(?:\\*\\*|__)|(?:!!!|！？|\\?!)[^\\n]{0,20}',
      '**这是重点内容**，需要特别注意。', 6, false, 6, 0xFFDC143C, 0xFFDC143C, 1, 1, 2));
    rules.push(HighlightRuleRepository.build('poetry_default', '诗词引用',
      '(?m)^[\\p{IsHan}，。！？；：、]{5,24}$', '床前明月光，\\n疑是地上霜。', 7, false, 7,
      0xFF2F4F4F, 0xFF2F4F4F, 3, 0.5, 2));
    rules.push(HighlightRuleRepository.build('ellipsis_default', '省略停顿',
      '…{2,}|\\.{3,}|—{2,}|-{3,}', '他沉默了很久……最后还是点了头。', 8, false, 8,
      0xFF8B8B8B, null, 0, 1, 2));
    rules.push(HighlightRuleRepository.build('number_default', '数字金额',
      '(?:¥|￥)?\\d+(?:\\.\\d+)?(?:元|块|万|千|百|亿|%|％)|[零〇一二两三四五六七八九十百千万亿]+(?:元|块|万|千|百|亿)',
      '原价100元，现在只要50元。', 9, false, 9, 0xFF4169E1, null, 0, 1, 2));
    rules.push(HighlightRuleRepository.build('english_default', '英文单词',
      "\\b[A-Za-z]{2,}[A-Za-z0-9'-]*\\b", 'Hello World，你好世界。', 10, false, 10,
      0xFF4169E1, null, 0, 1, 2));
    rules.push(HighlightRuleRepository.build('date_time_default', '时间日期',
      '(?:\\d{2,4}|[零〇一二两三四五六七八九十]{2,4})年(?:\\d{1,2}|[正一二三四五六七八九十冬腊])月(?:\\d{1,2}|[一二三四五六七八九十廿三])?[日号]?|\\b\\d{1,2}:\\d{2}\\b|(?:[0-1]?\\d|2[0-3])点(?:[0-5]?\\d分?)?',
      '2024年8月12日，上午10:30出发。', 11, false, 11, 0xFF20B2AA, null, 0, 1, 2));
    return rules;
  }

  /**
   * 上游 private fun cleanupUnusedBgImages()
   * 「在用」集合必须算上角色气泡图（与规则共用 bg_images 目录），否则一次保存就会删掉角色在用的图。
   */
  private async cleanupUnusedBgImages(): Promise<void> {
    const allRules: HighlightRule[] = await this.dao.getAll();
    const usedPaths: Set<string> = new Set<string>();
    for (const rule of allRules) {
      const path: string | null = rule.bgImage;
      if (path !== null && path.trim().length > 0 && !path.startsWith('assets://')) usedPaths.add(path);
    }
    for (const path of await this.castBubblePaths()) {
      if (path.trim().length > 0 && !path.startsWith('assets://')) usedPaths.add(path);
    }
    const dir: string = this.filesDir + '/bg_images';
    if (!this.isDirectory(dir)) return;
    for (const name of this.listNames(dir)) {
      const full: string = dir + '/' + name;
      if (!usedPaths.has(full)) this.deleteFile(full);
    }
  }

  /** 上游 private fun castBubblePaths()：解析角色气泡 JSON 里的 bgImage */
  private async castBubblePaths(): Promise<string[]> {
    try {
      const refs: string[] = await this.castCharacterDao.getBubbleRefs();
      const paths: string[] = [];
      for (const json of refs) {
        if (json.trim().length === 0) continue;
        try {
          const parsed: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
          const bgImage: Object | undefined = parsed['bgImage'];
          if (typeof bgImage === 'string') paths.push(bgImage);
        } catch (error) {
          // 单条 JSON 坏掉不影响其它规则（上游 GSON.fromJsonObject 同样返回 null 并跳过）
        }
      }
      return paths;
    } catch (error) {
      return [];
    }
  }

  /** 上游 private fun restoreRuleBgImage(backupRootPath, bgImage) */
  private restoreRuleBgImage(backupRootPath: string | null, bgImage: string | null): string | null {
    if (bgImage === null) return null;
    if (bgImage.trim().length === 0 || bgImage.startsWith('assets://')) return bgImage;
    if (backupRootPath === null) return bgImage;
    const lastSlash: number = bgImage.lastIndexOf('/');
    const name: string = lastSlash >= 0 ? bgImage.substring(lastSlash + 1) : bgImage;
    const backupFile: string = backupRootPath + '/highlightRuleBg/' + name;
    if (!this.isFile(backupFile)) return bgImage;
    const dir: string = this.filesDir + '/bg_images';
    if (!this.isDirectory(dir)) this.mkdirs(dir);
    const targetFile: string = dir + '/' + name;
    if (!this.isFile(targetFile) || this.sizeOf(targetFile) !== this.sizeOf(backupFile)) {
      this.copyFile(backupFile, targetFile);
    }
    return targetFile;
  }

  // ───────────────────── 平台小工具（fileIo 替代 java.io.File） ─────────────────────

  private isDirectory(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (error) {
      return false;
    }
  }

  private isFile(path: string): boolean {
    try {
      return fs.statSync(path).isFile();
    } catch (error) {
      return false;
    }
  }

  private sizeOf(path: string): number {
    try {
      return fs.statSync(path).size;
    } catch (error) {
      return -1;
    }
  }

  private listNames(dir: string): string[] {
    try {
      return fs.listFileSync(dir);
    } catch (error) {
      return [];
    }
  }

  private mkdirs(dir: string): void {
    try {
      fs.mkdirSync(dir, true);
    } catch (error) {
      // 已存在即忽略（同 File.mkdirs()）
    }
  }

  private deleteFile(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (error) {
      Logger.error('删除高亮背景图失败: ' + (error as Error).message);
    }
  }

  private copyFile(source: string, target: string): void {
    try {
      fs.copyFileSync(source, target);
    } catch (error) {
      Logger.error('复制高亮背景图失败: ' + (error as Error).message);
    }
  }

  // ───────────────────── 静态工具 ─────────────────────

  private static build(id: string, name: string, pattern: string, sampleText: string,
                       position: number, enabled: boolean, targetScope: number,
                       textColor: number | null, underlineColor: number | null,
                       underlineMode: number, underlineWidth: number,
                       underlineOffset: number): HighlightRule {
    const rule = new HighlightRule();
    rule.id = id;
    rule.name = name;
    rule.pattern = pattern;
    rule.sampleText = sampleText;
    rule.position = position;
    rule.enabled = enabled;
    rule.targetScope = targetScope;
    rule.textColor = textColor;
    rule.underlineColor = underlineColor;
    rule.underlineMode = underlineMode;
    rule.underlineWidth = underlineWidth;
    rule.underlineOffset = underlineOffset;
    return rule;
  }

  /** 上游 rule.copy(...)：产品实体无 copyOf，就地浅拷贝全部 40 个字段 */
  private static cloneOf(rule: HighlightRule): HighlightRule {
    const copy = new HighlightRule();
    copy.id = rule.id;
    copy.name = rule.name;
    copy.pattern = rule.pattern;
    copy.sampleText = rule.sampleText;
    copy.targetScope = rule.targetScope;
    copy.enabled = rule.enabled;
    copy.position = rule.position;
    copy.textColor = rule.textColor;
    copy.bgColor = rule.bgColor;
    copy.underlineMode = rule.underlineMode;
    copy.underlineColor = rule.underlineColor;
    copy.underlineWidth = rule.underlineWidth;
    copy.underlineOffset = rule.underlineOffset;
    copy.underlineSvgPath = rule.underlineSvgPath;
    copy.bgImage = rule.bgImage;
    copy.bgImageFit = rule.bgImageFit;
    copy.bgImageScale = rule.bgImageScale;
    copy.configName = rule.configName;
    copy.fontPath = rule.fontPath;
    copy.fontWeight = rule.fontWeight;
    copy.isItalic = rule.isItalic;
    copy.fontSizeOffset = rule.fontSizeOffset;
    copy.npLeft = rule.npLeft;
    copy.npRight = rule.npRight;
    copy.npTop = rule.npTop;
    copy.npBottom = rule.npBottom;
    copy.manualNineSlice = rule.manualNineSlice;
    copy.letterSpacingBefore = rule.letterSpacingBefore;
    copy.letterSpacingAfter = rule.letterSpacingAfter;
    copy.lineSpacingTop = rule.lineSpacingTop;
    copy.lineSpacingBottom = rule.lineSpacingBottom;
    copy.bgLengthOffsetLeft = rule.bgLengthOffsetLeft;
    copy.bgLengthOffsetRight = rule.bgLengthOffsetRight;
    copy.borderColor = rule.borderColor;
    copy.borderWidth = rule.borderWidth;
    copy.borderRadius = rule.borderRadius;
    return copy;
  }

  /** 上游 copyWithNewId()：时间戳 + (name|pattern).hashCode(UInt hex)，本端同算法（字符串哈希） */
  private static newRuleId(rule: HighlightRule): string {
    return HighlightRuleRepository.fallbackId(rule.name, rule.pattern);
  }

  private static fallbackId(name: string, pattern: string): string {
    const hash: number = HighlightRuleRepository.javaStringHash(name + '|' + pattern);
    const unsigned: number = hash < 0 ? hash + 4294967296 : hash;
    return Date.now().toString() + '_' + unsigned.toString(16);
  }

  /** java String.hashCode 的等价实现（32 位有符号溢出，逐位累加） */
  private static javaStringHash(text: string): number {
    let hash: number = 0;
    for (let index = 0; index < text.length; index++) {
      hash = (Math.imul(hash, 31) + text.charCodeAt(index)) | 0;
    }
    return hash;
  }

  /** 上游 private fun HighlightRule.matchesConfig(configName)：configName 为空即全局规则 */
  private static matchesConfig(rule: HighlightRule, configName: string): boolean {
    const cn: string | null = rule.configName;
    if (cn === null || cn.trim().length === 0) return true;
    return HighlightRuleRepository.configNames(cn).indexOf(configName) >= 0;
  }

  /** 上游顶层 fun String.configNames(): List<String>（JSON 数组；坏值返回空表，不抛） */
  static configNames(json: string | null): string[] {
    if (json === null || json.trim().length === 0) return [];
    try {
      const parsed: Object = JSON.parse(json) as Object;
      const result: string[] = [];
      if (Array.isArray(parsed)) {
        for (const item of parsed as Object[]) {
          if (typeof item === 'string') result.push(item);
        }
      }
      return result;
    } catch (error) {
      return [];
    }
  }

  /** 上游顶层 fun List<String>.toJsonArray(): String */
  static toJsonArray(names: string[]): string {
    return JSON.stringify(names);
  }

  private static readBoolean(key: string, fallback: boolean): boolean {
    const value: ConfigValue | undefined = AppConfigStore.preferences.get(key);
    return typeof value === 'boolean' ? value : fallback;
  }

  private static clamp(value: number, min: number, max: number): number {
    if (Number.isNaN(value)) return min;
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

  private static clampInt(value: number, min: number, max: number): number {
    const truncated: number = Math.trunc(value);
    if (Number.isNaN(truncated)) return min;
    if (truncated < min) return min;
    if (truncated > max) return max;
    return truncated;
  }
}