/**
 * ui/common —— 统一组件组唯一入口（barrel）。
 *
 * 两条硬规则（2026-12-03 用户令）：
 *   1. 只收「>=2 处使用或跨屏通用」的组件；单屏专有的块留在屏内，不进这里。
 *   2. 替换即删除：任何组件被这里替代，旧实现必须在同一 PR 内删除，不许两套并行。
 *
 * 页面一律 `import { ... } from '<相对路径>/common';`，不要再直接引用子目录文件。
 */
export { AppBar, AppBarAction } from './scaffold/AppBar';
export { PageScaffold } from './scaffold/PageScaffold';
export { SecondaryPage } from './SecondaryPage';
export { SliderRow } from './settings/SliderRow';
export { SwitchRow } from './settings/SwitchRow';
export { ColorRow } from './settings/ColorRow';
export { NavRow } from './settings/NavRow';
export { InputRow } from './settings/InputRow';
export { DropdownRow } from './settings/DropdownRow';
export { SettingsGroup, SettingsDivider } from './settings/SettingsGroup';
export { SettingsHintText } from './settings/SettingsHintText';
export { SettingsPage } from './settings/SettingsPage';
export { SettingsTheme } from './theme/SettingsTheme';
export { AppToast } from './feedback/AppToast';
export { ColorUtils } from './theme/ColorUtils';
export { hasText, resolve } from './theme/HasText';
export { AppIcons } from './theme/icons/AppIcons';
export { HosIcon } from './theme/icons/HosIcon';
export { TocSheet, TocSheetRow } from './TocSheet';
export { BookSheet, BookSheetTab, BookSheetBookInfo, bookSheetLastTab, saveBookSheetLastTab } from './BookSheet';
