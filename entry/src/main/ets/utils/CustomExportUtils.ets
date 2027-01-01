/**
 * 上游 utils/CustomExportUtils.kt（31 行）1:1 落地：
 *
 *   private val regexEpisode = Regex("\\d+(-\\d+)?(,\\d+(-\\d+)?)*")
 *   private val bookExportSettingsGateway get() = GlobalContext.get().get<BookExportSettingsGateway>()
 *   fun enableCustomExport(): Boolean { ... enableCustomExport && exportType == 1 }
 *   fun verificationField(text: String): Boolean = text.matches(regexEpisode)
 *
 * 平台边界：上游经 Koin GlobalContext 取 BookExportSettingsGateway；本端以同源设置门面
 * SettingsGateways.bookExport.currentSettings 承载（字段 enableCustomExport / exportType 不变）。
 * 正则语义：Kotlin Regex.matches 是全串匹配；JS 的 $ 会吃尾部换行，故显式断言匹配段长度 === text.length。
 */
import { SettingsGateways } from '../help/config/settings/SettingsGateways';

// 匹配待“输入的章节”字符串
const regexEpisode: RegExp = new RegExp('^\\d+(-\\d+)?(,\\d+(-\\d+)?)*$');

/** 是否启用自定义导出 */
export function enableCustomExport(): boolean {
  const exportSettings = SettingsGateways.bookExport.currentSettings;
  return exportSettings.enableCustomExport && exportSettings.exportType === 1;
}

/** 验证 输入的范围 是否正确 */
export function verificationField(text: string): boolean {
  const matched: RegExpExecArray | null = regexEpisode.exec(text);
  return matched !== null && matched[0].length === text.length;
}
