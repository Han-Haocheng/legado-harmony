/**
 * ui/common —— 组件规范层唯一出口（kit）。
 *
 * 两条硬规则（Lead 2026-12-03 裁决，与本文件同级生效）：
 *   1) kit 只收「被 >=2 处使用 或 跨屏通用」的组件。只服务一屏的块不进 common：
 *      胶囊样式屏的 12 层投影预览条、CapsuleColorSheet 取色弹层、CapsuleColor.palette 色板生成
 *      三者明确留在屏内（B1b 量过：只有本屏在用）。
 *   2) 替换即删除：新组件落地时必须在同一 PR 删掉被替代的旧实现（含私有 helper 副本、同名双类、
 *      注释里写「旧的不动」），禁止两套并行。本目录的验收标准是「旧文件消失数」，不是「新增文件数」。
 *
 * 页面只许 import from '.../ui/common'（本文件）；不许直接 import 子目录文件，
 * 也不许再从 ui/widget/components 或 ui/config/components 取组件（那两个目录随 B2/B3 清空）。
 *
 * 第一批（B1a）导出：
 *   PageScaffold / AppBar / AppBarAction   页面内壳与顶栏（不碰导航栈）
 *   SliderRow / SwitchRow / ColorRow       设置行家族的首批三行
 *   AppToast                               toast 唯一出口（默认 2000ms）
 *   ColorUtils                             颜色换算唯一实现（parseArgb 非法返 null，清空写 ?? 0）
 *   AppIcons / HosIcon                     图标语义集与最小绘制壳
 */
import { PageScaffold } from './scaffold/PageScaffold';
import { AppBar, AppBarAction } from './scaffold/AppBar';
import { SliderRow } from './settings/SliderRow';
import { SwitchRow } from './settings/SwitchRow';
import { ColorRow } from './settings/ColorRow';
import { AppToast } from './feedback/AppToast';
import { ColorUtils } from './theme/ColorUtils';
import { AppIcons } from './theme/icons/AppIcons';
import { HosIcon } from './theme/icons/HosIcon';

export { PageScaffold, AppBar, AppBarAction, SliderRow, SwitchRow, ColorRow, AppToast, ColorUtils, AppIcons, HosIcon };
