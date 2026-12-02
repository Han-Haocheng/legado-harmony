import { ReadTheme } from '../../common/Constants';

/**
 * HosTokens —— HarmonyOS 系统设计令牌层（本端唯一「页面/组件取色取尺寸」入口）
 *
 * 为什么有这一层
 *   审计（docs/ui-theme-audit.md，2026-12-01）测到：`ui/` 下 1862 行硬编码颜色（80 文件）、
 *   840 处字号字面量（18 档）、154 处圆角字面量（12 档）、`$r('sys.color.*')` 0 处。
 *   页面自造了一套「浅色皮肤」，深色模式与大字体都接不住（页面从不读 readTheme）。
 *   本层把语义名收敛到**系统资源**：同一资源 id 在 resources.txt 的 dark 分区被覆盖，
 *   因此 `sys.color.*` 引用天然跟随深浅色，`fp` 字号天然跟随系统大字体。
 *
 * 与现有两套令牌的关系（**不造第四套**）
 *   1) `ui/theme/ColorScheme.ets` + `typography`（M3 47 角色 + 12 预设，1312 行）
 *      = **上游逐字数据面**，保留不动，继续当主题引擎的取色数据（12 套预设色板）。
 *      它不是 UI 取色入口：页面 0 处引用它，本层不依赖它，也不复制它的值。
 *   2) `ui/widget/WidgetTheme.ets`（WidgetColors 8 角色 / WidgetTypography 9 档 / WidgetMetrics 3 圆角）
 *      = **本层的适配层**：字段类型放宽到 ResourceColor，取值改为委托本层；
 *      保留 `WidgetColors.of(theme)` 的形状是为了 27 个既有组件调用点不破。
 *      WidgetTypography/WidgetMetrics 保留 number 形态（组件里有 `size / 2`、`fontSize * 1.5` 之类的算术语），
 *      数值 = 本层 Resource 令牌 base 分区的数值镜像，注释里逐条标注对应令牌。
 *   3) 页面迁移：把 `'#333333'` 换成 `HosColors.textPrimary`，不在页面里写 `$r('sys.color.*')` 字面量
 *      （语义名集中在本文件，改名只动一处）。
 *
 * 取值来源（全部本机 SDK 26.0.0 实测，不是记忆）
 *   名字：/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/build-tools/ets-loader/sysResource.js
 *         （color 表 2–1033 行、float 表 1034 行起）
 *   取值：/opt/deveco-sdk/openharmony-sdk/26.0.0/previewer/common/resources/entry/resources.txt
 *         base 分区 1395–9058、dark 分区 9812–10241
 *   取值写入注释一律标 base/dark 两份。
 *
 * 已知例外（系统无对应令牌，保留显式常量）
 *   - 护眼主题 `ReadTheme.EYE` 的绿底绿字：系统色板没有「护眼」档，由 WidgetTheme 适配层显式保留。
 *   - 图片/封面之上的半透明遮罩：用 `HosColors.mask*`（系统 mask 档），不用 #33000000 之类裸值。
 *   - `#F3E2DE` 这类「危险按钮淡红底」：系统 `*_transparent` 令牌与实色同值（实测 #fffa2a2d，非半透明），
 *     没有可直接用的「淡红容器」，故用中性组件底 `dangerContainer` 承载，红语义由 `warning` 文字色表达。
 *   - `HosColors.success` 的状态绿 `#4C9A4C`：系统**没有** success / positive 语义色（证据写在该字段注释里），
 *     本仓自定义；**此值在深浅色下相同**（同一常量，不随主题切换）。
 *   - `HosColors.transparent`：取自 ArkUI 枚举 `Color.Transparent`（不是 `sys.color.*` 资源），
 *     导出它是为了让页面不再写 `'#00000000'` 这类字面量；**此值在深浅色下相同**。
 *   - `HosColors.background` / `HosColors.emphasize` 改绑 app 资源 `app.color.page_background` /
 *     `app.color.accent`（`resources/base|dark/element/color.json`，dark 目录只放覆盖项）：
 *     2026-12-01 设备实测（API 26 / emulator 7.0.0.107）深色下 `ohos_id_color_background` → #000000、
 *     强调像素 → #317af7，与 SDK 26.0.0 previewer `resources.txt` 的 #18181a / #006cde 不一致；
 *     继续用系统 token 就拿不到设计期望值。**深浅色仍随 colorMode 切换**（靠 dark 限定词目录），
 *     只是这两项取值不再由系统色表决定；设备复验判据：页底 #18181a、强调 #006cde。
 */

/**
 * 语义颜色。名字只描述用途，不描述色相；取值一律系统资源，深浅色自动切换。
 * 深浅色取值见行尾注释（base / dark）。
 */
export class HosColors {
  /**
   * 页面底色 —— base #ffffffff / dark #ff18181a
   * 绑 app 资源而非 sys.color：设备实测深色下 `ohos_id_color_background` 解析成 #000000
   * （页底与状态栏两处都取到纯黑，见文件头「已知例外」），拿不到设计期望值。
   */
  static readonly background: ResourceColor = $r('app.color.page_background');
  /** 卡片、卡片式容器底 —— base #ffffffff / dark #ff2e3033 */
  static readonly surface: ResourceColor = $r('sys.color.ohos_id_color_card_bg');
  /** 页面内的次级面（分组块、面板底） —— base #fff1f3f5 / dark #ff000000 */
  static readonly surfaceContainerLow: ResourceColor = $r('sys.color.ohos_id_color_sub_background');
  /** 组件填充（胶囊按钮、分段控件、未选中 chip） —— base #19182431 / dark #19ffffff */
  static readonly componentNormal: ResourceColor = $r('sys.color.ohos_id_color_component_normal');
  /** 输入框底 —— base #ffffffff / dark #19ffffff */
  static readonly textFieldBackground: ResourceColor = $r('sys.color.ohos_id_color_text_field_bg');
  /** 弹层/底部面板底 —— base #ffffffff / dark #ff202224 */
  static readonly dialogBackground: ResourceColor = $r('sys.color.ohos_id_color_dialog_bg');
  /** 主文字 —— base #ff182431 / dark #dbffffff */
  static readonly textPrimary: ResourceColor = $r('sys.color.ohos_id_color_text_primary');
  /** 次文字 —— base #99182431 / dark #99ffffff */
  static readonly textSecondary: ResourceColor = $r('sys.color.ohos_id_color_text_secondary');
  /** 三级文字 —— base #66182431 / dark #66ffffff */
  static readonly textTertiary: ResourceColor = $r('sys.color.ohos_id_color_text_tertiary');
  /** 占位/提示文字 —— base #99182431 / dark #99ffffff（hint 与 secondary 同值，语义分开） */
  static readonly textHint: ResourceColor = $r('sys.color.ohos_id_color_text_hint');
  /** 分隔线/描边 —— base #33182431 / dark #33ffffff */
  static readonly separator: ResourceColor = $r('sys.color.ohos_id_color_list_separator');
  /**
   * 强调色/品牌主色 —— base #ff007dff / dark #ff006cde
   * 绑 app 资源而非 sys.color：设备深色实测强调像素为 #317af7（SDK 的 component_activated_dark 值，
   * emphasize_dark 应为 #006cde），系统色表与 SDK 期望不一致。
   */
  static readonly emphasize: ResourceColor = $r('app.color.accent');
  /** 强调底上的文字（选中 chip 白字） —— base #ffffffff / dark #ffffffff */
  static readonly onEmphasize: ResourceColor = $r('sys.color.font_on_primary');
  /**
   * 中性反白：压在任何深色块上的白字（封面色块首字、toast 白字）—— base #ffffffff / dark #ffffffff。
   * 与 `onEmphasize` 的区别是语义：那张是「强调色底上的字」，这张是「非主题底上的字」（契约 §2.2，2026-12-02 新增）。
   */
  static readonly neutralOnColor: string = '#FFFFFF';
  /** 选中态 —— base #ff007dff / dark #ff3f97e9 */
  static readonly activated: ResourceColor = $r('sys.color.ohos_id_color_activated');
  /**
   * 危险/删除/错误（红）。
   * 注意：SDK 命名与直觉相反 —— `warning` 是红 #fffa2a2d，`alert` 是橙 #ffff7500。
   * 这里按**观感语义**指派：红 → warning，橙 → alert；用途见下两行与 `alert` 注释。
   */
  static readonly warning: ResourceColor = $r('sys.color.ohos_id_color_warning');
  /** 警示/提醒（橙） —— base #ffff7500 / dark #ffba5500，用于「注意/待处理」而非销毁动作 */
  static readonly alert: ResourceColor = $r('sys.color.ohos_id_color_alert');
  /**
   * 成功 / 已启用（绿） —— 本仓自定义 `#4C9A4C`，**深浅色下同一值**（不是系统资源，不随主题切换）。
   *
   * 为什么系统色用不了（本机 SDK 26.0.0 实测，2026-12-01）：
   *   1) `sysResource.js` 的 `color` 段共 463 个 `ohos_id_color_*` 名字，
   *      按 `green|positive|success|confirm` grep = **0 命中** —— 系统没有 success 语义色。
   *   2) 色板里有绿，但都是**非语义槽位**，不能当状态色：
   *      `palette4` base #ff47cc47 / dark #ff007900、`palette_aux4` base #ff92c48d / dark #ff5c8059、
   *      `connected` base #ff00cb87 / dark #ff00b377。前两者的浅色值是霓虹绿/浅绿，
   *      压在白底文字上实测对比度 2.10:1 与 1.89:1（WCAG AA 正文 4.5:1、UI 3:1），不可用；
   *      `connected` 是「网络已连接」的青语义，借来会改变观感。
   * 基准值来源：页面里已在用的 `#4C9A4C`（原 `ui/book/source/manage/BookSourceManageView.ets`
   *   「发现已启用」圆点）；把另一处 `#5C8A5C`（原 `ui/main/explore/ExploreRouteScreen.ets`）统一到同一档。
   * 实测对比度（WCAG 相对亮度，本文件算）：白底 3.48:1 / 暗色卡片 #2e3033 3.80:1 /
   *   暗色页面 #18181a 5.09:1 / 浅色次面 #f1f3f5 3.13:1 —— 四档均 ≥3:1，深色下 5.09:1 达正文线。
   */
  static readonly success: ResourceColor = '#4C9A4C';
  /** 危险动作的容器底（系统无淡红令牌，取中性组件底，红语义交给文字色） */
  static readonly dangerContainer: ResourceColor = $r('sys.color.ohos_id_color_component_normal');
  /** 选中行/选中块的容器底（同上：系统无品牌淡色容器令牌） */
  static readonly selectionContainer: ResourceColor = $r('sys.color.ohos_id_color_component_normal');
  /** 图片/弹层之上的遮罩 —— base #66000000（mask_light） */
  static readonly maskLight: ResourceColor = $r('sys.color.ohos_id_color_mask_light');
  /** 图片之上的重遮罩 —— base #cc000000（mask_thick） */
  static readonly maskThick: ResourceColor = $r('sys.color.ohos_id_color_mask_thick');
  /** 普通遮罩 —— base #99000000（mask_regular） */
  static readonly maskRegular: ResourceColor = $r('sys.color.ohos_id_color_mask_regular');
  /**
   * 完全透明（「不铺底」） —— ArkUI 枚举 `Color.Transparent`，**深浅色下相同**。
   * 系统没有名为 transparent 的 `sys.color.*`（`Color.Transparent` 是枚举不是资源），故在此直接导出：
   * 页面用 `HosColors.transparent` 表达「条件表达式里的空分支 / 输入框去底色 / 按钮去底色」，
   * 不再写 `'#00000000'` 这类 8 位 ARGB 字面量。
   */
  static readonly transparent: ResourceColor = Color.Transparent;
}

/**
 * 应用内字号缩放（上游「字体大小」设置，10 = 1.0 倍）—— 本端唯一乘算层。
 *
 * 上游取证（本机只读 pin：/mnt/d/Project/legado-with-MD3）：
 *   AppDensity.kt:13-14    resolveAppFontScale(setting, systemFontScale)
 *                          = (setting / 10f).takeIf { it in 0.8f..1.6f } ?: systemFontScale
 *   AppTheme.kt:96-99/:180 用该倍数构造 Compose Density(density, fontScale)，经 LocalDensity 覆盖整棵 Compose 树
 *   AppContextWrapper.kt:16-25 + BaseActivity.kt:362-369 + BaseComposeActivity.kt:214-218
 *                          把同一倍数写进 Android Configuration.fontScale（legacy View / 三方弹窗）
 * 结论：上游是**全局字号缩放**（全部 sp 文字乘倍数，dp 布局不变），不是某一页的局部放大。
 * 本端 sp 的等价物是 fp，所以乘算结果仍交给 `fontSize(number)`（单位 fp），不混用 vp 字符串。
 *
 * 为什么乘在 `HosType` 出口、而不是各页面自己乘：
 *   1) 基准值只有一份（下面的 HosFontPx 数值表），页面永远不写 `16 * 1.6` 这种算式；
 *   2) `$r('sys.float.ohos_id_text_size_*')` 是 Resource，不能参与乘法；而 ArkUI `fontSize(number)`
 *      的单位就是 fp、与这些系统字号资源同单位，换成 number 语义不变；
 *   3) 只有这一处读倍数 —— 不会出现「令牌层按 vp 写、页面按 fp 写」两套并存。
 *
 * 倍数来源：AppStorage['appFontScale']（启动时 MainNavigator.publishFontScale 发布，设置页改值再发布）。
 * 组件加 `@StorageProp('appFontScale') appFontScale: number = 1;` 即可在改值时立刻重绘。
 *
 * 已知偏差（待 Lead 记入 docs/known-deviations.md，本卡写域不含 docs）：上游用设置值**替换**系统缩放；
 * 本端 fp 仍叠加系统缩放。
 * 要完全对齐得改 AppScope/app.json5 的 fontSizeScale=nonFollowSystem，或调
 * ApplicationContext.setFontSizeScale（SDK API 13+，@ohos.app.ability.ApplicationContext），
 * 两者都在本卡写域之外（AppScope 禁碰）。
 */
export class HosFontScale {
  /** 设置值下界（上游滑杆 8..16，见 ThemeConfigScreen 的 SliderSettingItem） */
  static readonly SETTING_MIN: number = 8;
  /** 设置值上界 */
  static readonly SETTING_MAX: number = 16;
  /** 默认值：10 = 1.0 倍 */
  static readonly SETTING_DEFAULT: number = 10;
  /** AppStorage 键（组件用 @StorageProp 订阅它） */
  static readonly STORAGE_KEY: string = 'appFontScale';

  /**
   * 设置值 → 倍数。上游 AppDensity.kt:13-14：0.8..1.6 之外回落系统缩放；
   * 本端不读系统缩放（见类注释「已知偏差」），越界按 1.0 处理（滑杆固定 8..16，越界只可能是脏数据）。
   */
  static ratioOf(setting: number): number {
    if (!Number.isFinite(setting)) {
      return 1;
    }
    const ratio: number = setting / 10;
    if (ratio < 0.8 || ratio > 1.6) {
      return 1;
    }
    return ratio;
  }

  /** 当前倍数：只读 AppStorage（主线程零 IO）；未发布时 1.0 */
  static current(): number {
    const ratio: number | undefined = AppStorage.get<number>(HosFontScale.STORAGE_KEY);
    if (ratio === undefined || !Number.isFinite(ratio) || ratio <= 0) {
      return 1;
    }
    return ratio;
  }

  /** 发布倍数（启动与设置变更各一次），返回生效倍数 */
  static publish(setting: number): number {
    const ratio: number = HosFontScale.ratioOf(setting);
    AppStorage.setOrCreate<number>(HosFontScale.STORAGE_KEY, ratio);
    return ratio;
  }

  /** 基准字号（fp）→ 应用内字号（fp）。只给「没有对应令牌的裸数字」用；有令牌写 HosType.xxx */
  static px(base: number): number {
    return base * HosFontScale.current();
  }
}

/**
 * 字号档位（**乘算后的 fp 数值**，直接给 `fontSize()`）。
 * 基准值只有一份：下面 HosFontPx 的数值表（来源 `sys.float.ohos_id_text_size_*` 的 base 分区）。
 * 本类只做乘法，不另存数值 —— 改档位只改 HosFontPx 一处。
 * 用 getter 而不是 static readonly：倍数在运行时变，字段初始化只跑一次会把旧值冻住。
 * 注意：原实现给的是 Resource（headline/caption 档在 SDK 里是 vp、不随字体缩放）；
 * 换成 number(fp) 后这些档位也参与缩放，与上游「全部 sp 文字都缩放」一致。
 */
export class HosType {
  /** 38fp（headline5） —— 全站最大字（36/38 字面量归到这一档） */
  static get display(): number {
    return HosFontScale.px(HosFontPx.display);
  }
  /** 30fp（headline6） */
  static get title1(): number {
    return HosFontScale.px(HosFontPx.title1);
  }
  /** 24fp（headline7） */
  static get title2(): number {
    return HosFontScale.px(HosFontPx.title2);
  }
  /** 20fp（headline8） */
  static get title3(): number {
    return HosFontScale.px(HosFontPx.title3);
  }
  /** 18fp（headline9） */
  static get title4(): number {
    return HosFontScale.px(HosFontPx.title4);
  }
  /** 16fp（sub_title2） */
  static get subtitle1(): number {
    return HosFontScale.px(HosFontPx.subtitle1);
  }
  /** 14fp（sub_title3 = body2 = button2） */
  static get subtitle2(): number {
    return HosFontScale.px(HosFontPx.subtitle2);
  }
  /** 16fp（body1） —— 正文大 */
  static get body1(): number {
    return HosFontScale.px(HosFontPx.body1);
  }
  /** 14fp（body2） —— 正文默认 */
  static get body2(): number {
    return HosFontScale.px(HosFontPx.body2);
  }
  /** 12fp（body3） —— 次要正文 */
  static get body3(): number {
    return HosFontScale.px(HosFontPx.body3);
  }
  /** 10fp（caption1） —— 说明/角标 */
  static get caption(): number {
    return HosFontScale.px(HosFontPx.caption);
  }
  /** 20fp（dialog_tittle） —— 弹层标题 */
  static get dialogTitle(): number {
    return HosFontScale.px(HosFontPx.dialogTitle);
  }
}

/**
 * 字号基准表（fp 数值，**不含应用内缩放**）—— 全站唯一一份基准数字。
 * HosType 的每个档位 = 本表同名字段 × HosFontScale 当前倍数；改档位只改这里一处。
 * 数值来源：`sys.float.ohos_id_text_size_*` 的 base 分区（SDK 26.0.0 resources.txt 实测），
 * 与原先 `$r('sys.float.*')` 的解析结果同单位同数值（fp），换成 number 后 `fontSize` 语义不变。
 * 需要「基准值」而不是「乘算值」的算术语（lineHeight = fontSize * 1.5、图标尺寸换算）读本表。
 */
export class HosFontPx {
  static readonly display: number = 38;
  static readonly title1: number = 30;
  static readonly title2: number = 24;
  static readonly title3: number = 20;
  static readonly title4: number = 18;
  static readonly subtitle1: number = 16;
  static readonly subtitle2: number = 14;
  static readonly body1: number = 16;
  static readonly body2: number = 14;
  static readonly body3: number = 12;
  static readonly caption: number = 10;
  static readonly dialogTitle: number = 20;
}

/** 圆角（Resource 形态；base 分区 = 手机基线，眼镜分区的 8/16vp 不采用） */
export class HosRadius {
  /** 卡片 24vp（corner_radius_card） */
  static readonly card: Resource = $r('sys.float.ohos_id_corner_radius_card');
  /** 按钮 20vp（corner_radius_button） */
  static readonly button: Resource = $r('sys.float.ohos_id_corner_radius_button');
  /** 弹层 24vp（corner_radius_dialog） */
  static readonly dialog: Resource = $r('sys.float.ohos_id_corner_radius_dialog');
  /** 输入框 20vp（corner_radius_text_field） */
  static readonly textField: Resource = $r('sys.float.ohos_id_corner_radius_text_field');
  /** 小按钮 14vp（corner_radius_small_button） */
  static readonly smallButton: Resource = $r('sys.float.ohos_id_corner_radius_small_button');
  /** 网格内小卡片 12vp（corner_radius_grid） */
  static readonly grid: Resource = $r('sys.float.ohos_id_corner_radius_grid');
  /** 方形图标/封面 8vp（corner_radius_icon） */
  static readonly icon: Resource = $r('sys.float.ohos_id_corner_radius_icon');
}

/**
 * 间距阶梯。系统给的是「组件默认内边距」与「元素外边距」两类，页面级没有统一阶梯，
 * 故此处给 4/8/12/16/20/24 六档：前四档与系统令牌同值（标注令牌名），20/24 为设计补位（无系统令牌）。
 */
export class HosSpacing {
  /** 4vp（= elements_margin_horizontal_s） */
  static readonly xs: number = 4;
  /** 8vp（= elements_margin_horizontal_m） */
  static readonly sm: number = 8;
  /** 12vp（= default_padding_start/end、card_margin_start/end，元素间距 l 档） */
  static readonly md: number = 12;
  /** 16vp（= elements_margin_horizontal_l） */
  static readonly lg: number = 16;
  /** 20vp（无系统令牌，设计补位） */
  static readonly xl: number = 20;
  /** 24vp（= default_padding_bottom_fixed） */
  static readonly xxl: number = 24;
  /** 页面左右边距，直接引用系统默认内边距 —— 12vp */
  static readonly pageHorizontal: Resource = $r('sys.float.ohos_id_default_padding_start');
  /** 页面顶边距 —— 12vp */
  static readonly pageTop: Resource = $r('sys.float.ohos_id_default_padding_top');
}

/**
 * 关键尺寸。用于把「固定高度」改成 `constraintSize({ minHeight })`，大字体下允许撑高。
 */
export class HosSizes {
  /** 顶栏/导航栏高度 56vp（navigation_bar_height） */
  static readonly topBarHeight: number = 56;
  /** 可交互行最小高度 56vp（titlebar/列表行基线；大字体下由内容撑高） */
  static readonly rowMinHeight: number = 56;
  /** 触控热区下限 40vp（HDS §2.3 强制标准） */
  static readonly touchTarget: number = 40;
  /** 常规图标 24vp（navigation_bar_menu_icon_size） */
  static readonly icon: number = 24;
  /** 小按钮 32vp */
  static readonly smallButton: number = 32;
  /** 中按钮 40vp */
  static readonly mediumButton: number = 40;
}

/**
 * 阴影。系统给 4 档颜色 + 4 档 radius；注意 radius 的单位官方未说明（docs/ui-hds-guidelines.md §5.2
 * 「未查到」），施工时按系统值试、以真机观感为准，不要把它当既定 vp 传给 layout 尺寸。
 */
export class HosShadow {
  /** sm 阴影色 #26000000 */
  static readonly smColor: ResourceColor = $r('sys.color.ohos_id_shadow_default_sm');
  /** md 阴影色 #33000000 */
  static readonly mdColor: ResourceColor = $r('sys.color.ohos_id_shadow_default_md');
  /** sm radius 40.0（单位未证实） */
  static readonly smRadius: Resource = $r('sys.float.ohos_id_shadow_default_sm_shadow');
  /** md radius 60.0（单位未证实） */
  static readonly mdRadius: Resource = $r('sys.float.ohos_id_shadow_default_md_shadow');

  /** 卡片阴影（md 色 + md radius，offsetY 2） */
  static readonly card: ShadowOptions = { radius: 20, color: $r('sys.color.ohos_id_shadow_default_md'), offsetX: 0, offsetY: 2 };
  /** 弹层阴影（lg 观感：md 色 + 更大 offset） */
  static readonly sheet: ShadowOptions = { radius: 30, color: $r('sys.color.ohos_id_shadow_default_md'), offsetX: 0, offsetY: -2 };
}

/**
 * 阅读器 5 角色色（亮 / 暗 / 护眼三档）。
 *
 * 为什么进 HosTokens（契约 §2.2，2026-12-02 新增）：阅读底色/字色/强调色是本产品自有的三套观感，
 * 系统色板没有「护眼」档，`sys.color.*` 与 `app.color.*` 也都不含这三套值；上一版把它们留在
 * `view/Theme.ets` 里等于第二套令牌，故上移到这里当令牌，`view/Theme.ets` 只做「角色名 → 令牌」映射。
 *
 * 取值 = 迁移前 `view/Theme.ets` 的三套色板，逐值相等（「视觉不变」硬判据）：
 *   background #F5F5F3 / #121212 / #CCE8CF
 *   surface    #FFFFFF / #1D1D1D / #DBEFDE
 *   text       #1B1B1B / #E4E4E4 / #2B3A2B
 *   subText    #8A8A8A / #8C8C8C / #5F6E5F
 *   accent     #C0633F / #E0916A / #4C7A4C
 *
 * 取档口径与 HosFontScale 相同：只读 AppStorage（主线程零 IO）；组件用 `@StorageProp('readTheme')`
 * 订阅同一个键，切档重绘即取到新值。
 */
export class HosRead {
  /** 档位键（MainNavigator 写入；组件用 @StorageProp 订阅它） */
  static readonly STORAGE_KEY: string = 'readTheme';

  /** 当前档位：0 亮 / 1 暗 / 2 护眼；未发布时按亮色 */
  private static preset(): number {
    const theme: number | undefined = AppStorage.get<number>(HosRead.STORAGE_KEY);
    return theme === undefined ? ReadTheme.LIGHT : theme;
  }

  private static pick(light: string, dark: string, eye: string): string {
    const theme: number = HosRead.preset();
    if (theme === ReadTheme.DARK) {
      return dark;
    }
    if (theme === ReadTheme.EYE) {
      return eye;
    }
    return light;
  }

  /** 阅读页底 */
  static get background(): string {
    return HosRead.pick('#F5F5F3', '#121212', '#CCE8CF');
  }

  /** 阅读页卡片 / 面板底 */
  static get surface(): string {
    return HosRead.pick('#FFFFFF', '#1D1D1D', '#DBEFDE');
  }

  /** 正文色 */
  static get text(): string {
    return HosRead.pick('#1B1B1B', '#E4E4E4', '#2B3A2B');
  }

  /** 次要文字 */
  static get subText(): string {
    return HosRead.pick('#8A8A8A', '#8C8C8C', '#5F6E5F');
  }

  /** 强调色 */
  static get accent(): string {
    return HosRead.pick('#C0633F', '#E0916A', '#4C7A4C');
  }
}

