/**
 * ThemePackageSettingsGateway —— 上游 domain/gateway/ThemePackageSettingsGateway.kt（10 行，2 个方法）。
 *
 * TODO(依赖缺失)：两个方法都用 domain/model/settings/ThemeExportData.kt（123 行）里的 ThemeExportData，
 * 该模型在产品树还没有对应物。
 * 补齐方式：先翻译 ThemeExportData.ets（连同它引用的主题/样式子结构），再把这两行加回来：
 *   exportCurrent(): ThemeExportData;
 *   applyAndAwait(data: ThemeExportData): Promise<void>;
 */
export interface ThemePackageSettingsGateway {
}
