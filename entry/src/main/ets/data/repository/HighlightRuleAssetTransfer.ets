import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { HighlightRule } from '../entities/HighlightRule';
import { Logger } from '../../utils/AppLog';

/**
 * 高亮规则「背景图/字体」文件的导入导出与可用性判定。
 * 上游：\`app/src/main/java/io/legado/app/data/repository/HighlightRuleAssetTransfer.kt\`（145 行）。
 *
 * 1:1 面：ExportResult（rules + files）、prepareExport、restoreImport、clearUnreadableReferences、
 * 私有 exportReference / restoreReference / safeFileName；两个可读性判定
 * （isReadableHighlightBackground / isReadableHighlightFont）与上游同名前缀。
 *
 * C 类平台替身（可证/失效范围）：
 *  1. \`File\` → @kit.CoreFileKit fileIo：可证=同路径同名同内容与 exists/length 语义，失效=无 POSIX 权限位；
 *  2. \`copyAsset(source, target)\` 上游是同步 lambda 返回 Boolean → 本端允许返回 Promise<boolean>
 *     （鸿蒙资源/文件拷贝本身是异步 API），调用方必须 await；
 *  3. 可读性判定上游是 Context 扩展、同步；本端 \`isReadable*(path)\` 返回 Promise
 *     （resourceManager.getRawFileContent 是异步），因此 \`clearUnreadableReferences\` 也是 async。
 *
 * ⚠️ content:// 差异（类头重复）：上游用 contentResolver.openAssetFileDescriptor 判可读；
 *   鸿蒙端没有对应能力，本端把 content:// 参考文献**一律视为可读**（保守：宁可不清理，
 *   也不把用户仍然有效的内容 URI 清掉）。等平台适配层提供判活能力后按上游口径收回。
 */
export type CopyAssetCallback = (source: string, target: string) => Promise<boolean>;

/** 上游 internal fun Context.isReadableHighlightBackground(path) 的异步版 */
export type ReadableReferencePredicate = (path: string) => Promise<boolean>;

/** 上游 data class ExportResult(rules, files) */
export class HighlightRuleExportResult {
  rules: HighlightRule[] = [];
  files: string[] = [];
}

export class HighlightRuleAssetTransfer {

  /** 上游 fun prepareExport(rules, exportDir, copyAsset): ExportResult */
  static async prepareExport(rules: HighlightRule[], exportDir: string,
                             copyAsset: CopyAssetCallback): Promise<HighlightRuleExportResult> {
    const files: string[] = [];
    const portable: HighlightRule[] = [];
    for (let index = 0; index < rules.length; index++) {
      const rule: HighlightRule = rules[index];
      const copy: HighlightRule = HighlightRuleAssetTransfer.cloneOf(rule);
      copy.bgImage = await HighlightRuleAssetTransfer.exportReference(
        rule.bgImage, 'highlight_rule_bg_' + index, exportDir, files, copyAsset);
      copy.fontPath = await HighlightRuleAssetTransfer.exportReference(
        rule.fontPath, 'highlight_rule_font_' + index, exportDir, files, copyAsset);
      portable.push(copy);
    }
    const result = new HighlightRuleExportResult();
    result.rules = portable;
    result.files = files;
    return result;
  }

  /** 上游 fun restoreImport(rules, importDir, backgroundDir, fontDir, isReadableBg, isReadableFont) */
  static async restoreImport(rules: HighlightRule[], importDir: string,
                             backgroundDir: string, fontDir: string,
                             isReadableBackgroundReference: ReadableReferencePredicate,
                             isReadableFontReference: ReadableReferencePredicate = isReadableBackgroundReference): Promise<HighlightRule[]> {
    const result: HighlightRule[] = [];
    for (const rule of rules) {
      const copy: HighlightRule = HighlightRuleAssetTransfer.cloneOf(rule);
      copy.bgImage = await HighlightRuleAssetTransfer.restoreReference(
        rule.bgImage, importDir, backgroundDir, isReadableBackgroundReference);
      copy.fontPath = await HighlightRuleAssetTransfer.restoreReference(
        rule.fontPath, importDir, fontDir, isReadableFontReference);
      result.push(copy);
    }
    return result;
  }

  /**
   * 上游 fun clearUnreadableReferences(rules, isReadableBg, isReadableFont)：
   * 引用不可读即置 null（背景图与字体分开判定，互不牵连）。
   */
  static async clearUnreadableReferences(rules: HighlightRule[],
                                         isReadableBackgroundReference: ReadableReferencePredicate,
                                         isReadableFontReference: ReadableReferencePredicate): Promise<HighlightRule[]> {
    const result: HighlightRule[] = [];
    for (const rule of rules) {
      const copy: HighlightRule = HighlightRuleAssetTransfer.cloneOf(rule);
      const bgImage: string | null = rule.bgImage;
      copy.bgImage = bgImage !== null && await isReadableBackgroundReference(bgImage) ? bgImage : null;
      const fontPath: string | null = rule.fontPath;
      copy.fontPath = fontPath !== null && await isReadableFontReference(fontPath) ? fontPath : null;
      result.push(copy);
    }
    return result;
  }

  /** 上游 private fun exportReference(...)：assets:// 原样保留；拷贝失败返回 null */
  private static async exportReference(reference: string | null, prefix: string, exportDir: string,
                                       files: string[], copyAsset: CopyAssetCallback): Promise<string | null> {
    if (reference === null || reference.trim().length === 0) return null;
    if (reference.startsWith('assets://')) return reference;
    const lastSlash: number = reference.lastIndexOf('/');
    const rawName: string = lastSlash >= 0 ? reference.substring(lastSlash + 1) : reference;
    const sourceName: string = rawName.trim().length > 0 ? rawName : 'asset';
    const targetName: string = prefix + '_' + HighlightRuleAssetTransfer.safeFileName(sourceName);
    const target: string = exportDir + '/' + targetName;
    const copied: boolean = await copyAsset(reference, target);
    if (!copied) return null;
    files.push(target);
    return targetName;
  }

  /** 上游 private fun restoreReference(...)：可读则保留原引用，否则从导入目录取同名文件拷进目标目录 */
  private static async restoreReference(reference: string | null, importDir: string, targetDir: string,
                                        isReadableReference: ReadableReferencePredicate): Promise<string | null> {
    if (reference === null || reference.trim().length === 0) return null;
    if (reference.startsWith('assets://') || await isReadableReference(reference)) return reference;
    const lastSlash: number = reference.lastIndexOf('/');
    const name: string = lastSlash >= 0 ? reference.substring(lastSlash + 1) : reference;
    const bundled: string = importDir + '/' + name;
    if (!HighlightRuleAssetTransfer.isFile(bundled)) return null;
    HighlightRuleAssetTransfer.mkdirs(targetDir);
    const target: string = targetDir + '/' + name;
    if (!HighlightRuleAssetTransfer.isFile(target)
      || HighlightRuleAssetTransfer.sizeOf(target) !== HighlightRuleAssetTransfer.sizeOf(bundled)) {
      HighlightRuleAssetTransfer.copyFile(bundled, target);
    }
    return target;
  }

  /** 上游 private fun String.safeFileName()：非 [A-Za-z0-9._-] 全替换为 _ */
  private static safeFileName(name: string): string {
    const replaced: string = name.replace(new RegExp('[^A-Za-z0-9._-]', 'g'), '_');
    return replaced.trim().length > 0 ? replaced : 'asset';
  }

  private static isFile(path: string): boolean {
    try {
      return fs.statSync(path).isFile();
    } catch (error) {
      return false;
    }
  }

  private static sizeOf(path: string): number {
    try {
      return fs.statSync(path).size;
    } catch (error) {
      return -1;
    }
  }

  private static mkdirs(dir: string): void {
    try {
      fs.mkdirSync(dir, true);
    } catch (error) {
      // 已存在即忽略
    }
  }

  private static copyFile(source: string, target: string): void {
    try {
      fs.copyFileSync(source, target);
    } catch (error) {
      Logger.error('复制高亮资源失败: ' + (error as Error).message);
    }
  }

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
}

/**
 * 上游 internal fun Context.isReadableHighlightBackground(path)：文件真实存在，
 * 或 assets 下（去掉 assets:// 前缀，没有 bg/ 前缀则补上）能取到资源。
 */
export async function isReadableHighlightBackground(context: common.UIAbilityContext,
                                                    path: string): Promise<boolean> {
  if (path.startsWith('content://')) return true; // ⚠️ 见文件头：平台无法判活，按可读处理
  try {
    if (fs.statSync(path).isFile()) return true;
  } catch (error) {
    // 继续按 assets 判定
  }
  let assetPath: string = path.startsWith('assets://') ? path.substring('assets://'.length) : path;
  if (!assetPath.startsWith('bg/')) assetPath = 'bg/' + assetPath;
  try {
    await context.resourceManager.getRawFileContent(assetPath);
    return true;
  } catch (error) {
    return false;
  }
}

/** 上游 internal fun Context.isReadableHighlightFont(path)：只有真实文件算可读 */
export async function isReadableHighlightFont(context: common.UIAbilityContext,
                                              path: string): Promise<boolean> {
  if (path.startsWith('content://')) return true; // ⚠️ 同上
  try {
    return fs.statSync(path).isFile();
  } catch (error) {
    return false;
  }
}
