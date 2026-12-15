# 书架页鸿蒙原生界面规范（ui-hds-guidelines）

> 用途：把「书架页」从手拼布局改造成鸿蒙原生风格时的施工依据。
> 口径：**只写查得到出处的**；查不到写「未查到」，不用通用设计常识填充。
> 取证日期：2026-12-01（§1.4 / §8-4 / §9 的 Hds 面口径已于 2026-12-15 按 26.0.1 hms 面校正，#338）。本文件只读盘点，不改任何代码。

## 0. 资料源与取证方式

| 编号 | 资料源 | 路径 / URI | 本文件用到的事实 |
| --- | --- | --- | --- |
| S1 | 本机 SDK 组件声明 | `$SDK/ets/component/*.d.ts` | 组件名、声明行号、`$r('sys.color.*')` 用法 |
| S2 | 本机 SDK 系统资源表 | `$SDK/ets/build-tools/ets-loader/sysResource.js` | `sys.color` / `sys.float` / `sys.symbol` 的**名字→资源 id** 全表 |
| S3 | 本机 SDK 资源取值表 | `$SDK/previewer/common/resources/entry/resources.txt` | 资源 id → **实际值**（按设备/语言/深浅色分区） |
| S4 | OpenViking 华为官方文档 | 各条 `viking://resources/huawei/...` | 设计规范、间距、字号阶梯、深色模式、图标用法 |

`$SDK` = `/opt/deveco-sdk/openharmony-sdk/26.0.0`（**OpenHarmony 面**，路由键 `OHOS_BASE_SDK_HOME`）。
`$HMS` = `/opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets`（**HarmonyOS hms 面**，整机主链路，路由键 `DEVECO_SDK_HOME=/opt/deveco-sdk`；编译面见 `build-profile.json5:6-9` — `compileSdkVersion 26.0.1` / `runtimeOS=HarmonyOS`，构建口径见 `scripts/build.sh:29-46`）。两面不要互相代表。

### 0.1 sys 资源表结构（S2）

`sysResource.js` 顶层结构（行号为该区块起始行）：

| 区块 | 起始行 | 条目数（实测） |
| --- | --- | --- |
| `color` | 2 | 1030 |
| `float` | 1034 | 1488 |
| `string` | 2524 | — |
| `media` | 3213 | — |
| `symbol` | 3382 | **4027** |
| `plural` | 7411 | 3 |

出处：`$SDK/ets/build-tools/ets-loader/sysResource.js:1`（`module.exports.sys = {`）、`:2`、`:1034`、`:2524`、`:3213`、`:3382`、`:7411`。
条目数由逐行正则 `^\s+([A-Za-z0-9_]+):\s*(\d+),?$` 在对应行区间内统计得出。

### 0.2 资源取值表分区（S3）

`resources.txt` 是「限定词分区 + id→值」的纯文本表，分区头是独占一行的限定词：

| 分区 | 行区间 | 说明 |
| --- | --- | --- |
| `glasses` | 2–251 | 眼镜（圆角 8vp 等，**与手机不同**，不要拿来当手机基线） |
| `base` | 1395–9058 | 默认（手机基线取值在这里） |
| `dark` | 9812–10241 | 深色模式覆盖值 |
| `phone` | 17872–17876 | 手机专属覆盖（仅 3 条，未覆盖圆角/字号） |

出处：`$SDK/previewer/common/resources/entry/resources.txt:2,1395,9812,17872`。
同一 token 在不同分区会有不同数值（例：`ohos_id_corner_radius_card` 在 `glasses` 是 8vp、在 `base` 是 24vp），**引用时必须写明分区**。

---

## 1. 页面骨架

### 1.1 分层结构：Page 是根，容器按层套

官方布局概述给出的三步流程：确定页面布局结构 → 分析页面元素构成 → 选用布局容器组件或属性控制位置与大小；并明确「Page 表示页面的根节点，Column/Row 等元素为系统组件」，常见页面结构是**分层**的。

出处：`viking://resources/huawei/capabilities/arkts-layout-development-overview.md/布局概述/布局概述_2more_8d328de2.md`（「布局结构」节）。

### 1.2 一屏三段式：Navigation（标题）+ 内容 + Tabs（页签）

- **Navigation + NavDestination 是子页面标准骨架**：NavDestination 是 Navigation 子页面的根容器，每个子页面都需包裹其中，并通过 `NavPathStack` 的 `push`/`pop` 挂载与删除。
  出处：`viking://resources/huawei/capabilities/arkts-navigation-architecture.md/Navigation基础架构介绍/NavDestination子页面容器.md`。
- **Tabs + TabContent 是底部页签标准写法**：官方底部页签「开发文档」节列出的实现载体就是 `Tabs` / `TabContent` / `Navigation` / `ExpandSafeArea`（另有两个 HDS 组件，见 §1.4）。
  出处：`viking://resources/huawei/ux-design/bottomtab-0000001956787789.md/底部页签/开发文档.md`。
- SDK 声明（可直接对照签名）：`Navigation` — `$SDK/ets/component/navigation.d.ts:3117`；`NavDestination` — `$SDK/ets/component/nav_destination.d.ts:1382`；`Tabs` — `$SDK/ets/component/tabs.d.ts:1820`；`TabContent` — `$SDK/ets/component/tab_content.d.ts:1037`；`List` — `$SDK/ets/component/list.d.ts:1942`。

### 1.3 列表页用 List / ListItem / ListItemGroup

官方列表规范明确：列表控件包含一系列**相同宽度**的列表项，适合连续、多行呈现同类数据；布局与组合能力见 `ListItem`、`ListItemGroup`。
出处：`viking://resources/huawei/ux-design/list-0000001929853910.md/列表/列表.md`。

### 1.4 Hds* 组件在哪一面（2026-12-15 二次校正，#338）

**两面分开写，不许互相代表**：

| 面 | 根目录 | 路由键 | Hds* 声明 |
| --- | --- | --- | --- |
| OpenHarmony 面（纯开源） | `/opt/deveco-sdk/openharmony-sdk/26.0.0` | `OHOS_BASE_SDK_HOME` | **无**：`ets/kits` 共 47 个 kit，无 `@kit.UIDesignKit`；`ets/` 内 `*hds*` glob = **0**（全树 18 条命中全在 `native/…/sound/hdsp*.h`，是音频硬件头，与 ArkTS 组件无关） |
| HarmonyOS hms 面（整机主链路） | `/opt/deveco-sdk/HarmonySDK/26.0.1` | `DEVECO_SDK_HOME=/opt/deveco-sdk` | **有**：入口 `hms/ets/kits/@kit.UIDesignKit.d.ts`（7511 B），类型 `hms/ets/api/@hms.hds.*.d.ets`（11 个）；`HdsTabs` / `HdsNavigation` / `HdsListItemCard` / `HdsSnackBar` 等声明在 `hms/ets/api/@hms.hds.hdsBaseComponent.d.ets` |

**施工结论**：整机（HarmonyOS）面用 `Hds*`——本仓已有 16 个文件引用 `@kit.UIDesignKit`（13 个 `.ets` + 3 个 `PORTING.md`），符号用量 `HdsListItemCard` 32 / `HdsTabs` 25 / `HdsNavigation` 16 / `HdsNavDestination` 10 / `HdsTabsFloatingStyle` 9 / `HdsSnackBar` 5 / `HdsActionBar` 2。只有明确**只挂 OpenHarmony 面**（有 `OHOS_BASE_SDK_HOME`、无 `DEVECO_SDK_HOME`）时才必须回落系统组件 `Tabs` / `Navigation`；回落件与 Hds 件不要在同一屏里混写。

复算命令与读数（2026-12-15 实测）：

```bash
# ① OpenHarmony 面：无 UIDesignKit
ls /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/kits | grep -ci design         # 0
find /opt/deveco-sdk/openharmony-sdk/26.0.0/ets -iname '*hds*' | wc -l       # 0
find /opt/deveco-sdk/openharmony-sdk -iname '*hds*' | wc -l                  # 18（全部 native/…/sound/hdsp*.h）
grep -rl 'UIDesignKit' /opt/deveco-sdk/openharmony-sdk | wc -l               # 5（全是 ets-loader 内 typescript 自带串表，非 kit 声明）

# ② HarmonyOS hms 面：有
ls -l /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/kits/@kit.UIDesignKit.d.ts   # 7511 B
find /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets -iname '*hds*' | wc -l        # 15
ls /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/api | grep -c hds                # 11
grep -rl 'HdsTabs' /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/api             # @hms.hds.hdsBaseComponent.d.ets

# ③ 本仓使用面
grep -rl 'UIDesignKit' entry/src/main/ets | wc -l                            # 16（13 .ets + 3 PORTING.md）
grep -rhoE 'Hds[A-Za-z]+' entry/src/main/ets | sort | uniq -c | sort -rn | head
```

**历史（已作废，勿引用）**：2026-12-01 本节初版写「本 SDK 没有 Hds* 组件」，取证是 OpenHarmony 面的 `$SDK/ets` 下 `*hds*` glob = 0；该读数只证明**这一面**没有，初版据此外推「施工只能用系统组件 `Tabs` / `Navigation`」不成立。#325 加批注时保留了原文，本版（#338）按上表改写，作废的外推不再以施工结论形式留存。

### 1.5 书架页骨架（示意，非最终代码）

```ts
Navigation(this.pathStack) {                 // 或 Navigation() + NavPathStack 成员
  Tabs({ barPosition: BarPosition.End }) {   // 底部页签
    TabContent() { /* 书架内容：Refresh + Grid/List */ }.tabBar(/* 图标+文字 */)
    TabContent() { /* 其他页签 */ }
  }
}
.mode(NavigationMode.Stack)
```

- **注（2026-12-15 #338）**：本骨架是**只挂 OpenHarmony 面**（纯系统组件）的写法；本仓整机（HarmonyOS）面实际走 `HdsNavigation` + `HdsTabs` + `HdsNavDestination`（§1.4），同一屏不要两套并写。
- 页面根用 `Navigation`，二级页（书籍详情等）用 `NavDestination` 包裹后由栈管理（§1.2）。
- 页签在底部：`Tabs.barPosition` 取 `BarPosition.End`（API 见 `$SDK/ets/component/tabs.d.ts`，`declare const Tabs` 在 :1820）。
- 内容区滚动容器用 `List`/`Grid`（§1.3 / §2 表格）。

---

## 2. 间距与尺寸

### 2.1 页面边距（官方设计规范）

| 场景 | 取值 | 出处 |
| --- | --- | --- |
| 屏幕左右 + 顶部边距 | `padding_level10` = **20vp**（左右 `margin_left/margin_right` = 1vp） | `viking://resources/huawei/ux-design/spacing-parameters-0000002202912577.md/间隔参数/方形表/屏幕边缘间距.md`（边距 1–3） |
| 屏幕上下左右边距 | `padding_level20` = **40vp**；`padding_level18` = **6vp** | 同上（边距 4–5） |
| 弹出框边距 | 文中写作 `padding_level20`（**10vp**）×2、`padding_level10`（10vp） | 同上（边距 6–8） |

> 口径提示：同一页里 `padding_level20` 同时出现 40vp 与 10vp 两种写法，属原文不一致，**照录不改**。施工时：页面级用 20vp / 40vp，弹出框内容边距用 10vp。

### 2.2 控件与文本间距（官方设计规范）

| 项 | 取值 | 出处 |
| --- | --- | --- |
| 控件间距（并排控件之间） | 间距 9 = `padding_level6`（**10vp**）；间距 12 = `padding_level13`（**16vp**） | `viking://resources/huawei/ux-design/spacing-parameters-0000002202912577.md/间隔参数/方形表/控件间距/控件间距_1.md`、`控件间距_2.md` |
| 文本间距 | 间距 13 = `padding_level8`（20vp）；间距 15 = `padding_level3`（2vp）；间距 14 = `padding_level6`（3vp）；间距 16/17 = `padding_level1`（2vp / 3vp） | `viking://resources/huawei/ux-design/spacing-parameters-0000002202912577.md/间隔参数/方形表/文本间距.md` |

> 口径提示：文本间距页里 `padding_level6` 是 3vp，控件间距页里 `padding_level6` 是 10vp；同名不同值，**按页引用，不要合并成一套层级表**。

### 2.3 触控热区（强制标准）

| 设备 | 推荐 | 必须（下限） | 出处 |
| --- | --- | --- | --- |
| 手机 / 平板 / 折叠屏 | **48vp × 48vp** | **40vp × 40vp** | `viking://resources/huawei/ux-design/ux-guidelines-general-0000001760708152.md/通用应用_UX_体验标准/基础体验/人机交互/人机交互_2.md`（标准编号 2.1.3.3「点击热区」，标准等级：必须） |
| 智能穿戴 | 46vp × 46vp | 40vp × 40vp | 同上 |

### 2.4 组件高度与图标尺寸（SDK 实测值，`base` 分区）

| Token | 值 | 出处 |
| --- | --- | --- |
| `ohos_id_navigation_bar_height` | 56vp | `$SDK/ets/build-tools/ets-loader/sysResource.js:1034`（float 表）+ `resources.txt` base 分区（1395–9058） |
| `ohos_id_navigation_bar_height_emphasize` | 128vp | 同上 |
| `titlebar_default_height` | 56vp | 同上 |
| `titlebar_emphasize_height` | 112vp | 同上 |
| `titlebar_emphasize_twolines_height` | 137vp | 同上 |
| `single_line_titlebar_height` | 56vp（`resources.txt:7983`） | 同上 |
| `double_line_titlebar_height` | 82vp（`resources.txt:7984`） | 同上 |
| `tab_bar_default_height` | 56vp（`resources.txt:6790`；另一设备分区 48vp，`:20977`） | 同上 |
| `ohos_id_navigation_bar_menu_zone_size` | 48vp | 同上 |
| `ohos_id_navigation_bar_menu_icon_size` | 24vp | 同上 |
| `ohos_id_navigation_bar_logo_icon_size` | 40vp | 同上 |
| `titlebar_icon_width` / `titlebar_icon_height` | 24vp / 24vp | 同上 |
| `titlebar_icon_background_width` / `_height` | 40vp / 40vp | 同上 |
| `ohos_id_toolbar_item_icon_size` | 24vp | 同上 |
| `ohos_id_search_icon_size` | 16vp | 同上 |
| `button_icon_size` | 16vp | 同上 |
| `ohos_id_item_size` | 76vp | 同上（`resources.txt:2842`） |
| `account_list_item_height` / `_single_min_height` / `_double_min_height` | 48vp / 56vp / 64vp | 同上（账号模块专用，**不是通用列表项高度**） |
| `ohos_id_default_padding_start` / `_end` | 12vp / 12vp | 同上（组件默认内边距） |
| `ohos_id_card_margin_start` / `_end` / `_middle` | 12vp / 12vp / 12vp | 同上（卡片外边距） |

> 说明 1：`tab_bar_default_height` 与 `ohos_id_navigation_bar_height` 都等于 56vp，但来源不同 token，不要互相替代。
>
> 说明 2：**两套边距并存**——设计规范给页面级 20vp（§2.1），SDK 给组件默认内边距 12vp。前者是设计建议值，后者是组件默认值，**不是同一个数**；页面级用 20vp，组件内部默认让 SDK 自己取。

### 2.5 滚动条热区

触屏场景点击热区扩大至 **32vp**；未激活时高度随内容自动计算、**最小高度 48vp**。
出处：`viking://resources/huawei/ux-design/scrollbar-0000001956815473.md/滚动条/布局规则/布局规则_1.md`。

---

## 3. 字体

### 3.1 官方字号阶梯（五类 15 档，含字重与 PC/手表对照）

| 场景类别 | 层级 Token | 字重 | Phone | PC | Watch |
| --- | --- | --- | --- | --- | --- |
| 展示性文本 Display | Display_L | Light | 56 vp | 54 vp | 56 vp |
| 展示性文本 Display | Display_M | Light | 48 vp | 46 vp | 48 vp |
| 展示性文本 Display | Display_S | Light | 38 vp | 36 vp | 38 vp |
| 标题文本 Title | Title_L | Bold | 30 vp | 28 vp | 30 vp |
| 标题文本 Title | Title_M | Bold | 24 vp | 22 vp | 24 vp |
| 标题文本 Title | Title_S | Bold | 20 vp | 18 vp | 20 vp |
| 副标题文本 Subtitle | Subtitle_L | Medium | 18 vp | 16 vp | 18 vp |
| 副标题文本 Subtitle | Subtitle_M | Medium | 16 vp | 14 vp | 16 vp |
| 副标题文本 Subtitle | Subtitle_S | Medium | 14 vp | 12 vp | 14 vp |
| 正文文本 Body | Body_L | Medium | 16 vp | 14 vp | 16 vp |
| 正文文本 Body | Body_M | Regular | 14 vp | 14 vp | 14 vp |
| 正文文本 Body | Body_S | Regular | 12 vp | 14 vp | 12 vp |
| 说明文本 Caption | Caption_L | Medium | 12 vp | 12 vp | 12 vp |
| 说明文本 Caption | Caption_M | Medium | 10 vp | 9 vp | 10 vp |
| 说明文本 Caption | Caption_S | Medium | — | — | 8 vp |

出处：`viking://resources/huawei/ux-design/typography-0000002622688363.md/文本排版/文本应用/文本应用_1.md`（「文本应用」字号表）。

### 3.2 SDK 字号令牌对照（`sys.float`，`base` 分区实测值）

| Token | 值 | 单位 | 对应阶梯 |
| --- | --- | --- | --- |
| `ohos_id_text_size_headline7` | 24vp | vp | Title_M |
| `ohos_id_text_size_headline8` | 20vp | vp | Title_S |
| `ohos_id_text_size_headline9` | 18vp | vp | Subtitle_L |
| `ohos_id_text_size_sub_title2` | 16fp | **fp** | Subtitle_M |
| `ohos_id_text_size_sub_title3` | 14fp | **fp** | Subtitle_S |
| `ohos_id_text_size_body1` | 16fp | **fp** | Body_L |
| `ohos_id_text_size_body2` | 14fp | **fp** | Body_M |
| `ohos_id_text_size_body3` | 12fp | **fp** | Body_S |
| `ohos_id_text_size_caption` | 10vp | vp | Caption_M |
| `ohos_id_text_size_caption1` | 10fp | **fp** | — |
| `ohos_id_text_size_button1/2/3` | 16fp / 14fp / 12fp | **fp** | 按钮文字 |
| `ohos_id_text_size_dialog_tittle` | 20fp | **fp** | 弹窗标题 |

出处：`$SDK/ets/build-tools/ets-loader/sysResource.js:1034`（float 表）；取值 `$SDK/previewer/common/resources/entry/resources.txt` `base` 分区（1395–9058）。

> **单位差异是硬事实**：headline/caption 档在 SDK 里是 **vp**（不随系统字体缩放），sub_title/body/button/dialog 档是 **fp**（随系统字体缩放）。

### 3.3 fp 与「跟随系统大字体」

- `Text.fontSize` 的默认值是 **16fp**（Wearable 默认 15fp），fp 是字体像素单位。
  出处：`viking://resources/huawei/references/ts-basic-components-text.md/Text/属性/fontSize.md`。
- 系统的字体缩放因子通过环境配置暴露：`Configuration.fontSizeScale?: number`（`$SDK/ets/api/@ohos.app.ability.Configuration.d.ts:160`）、`fontWeightScale`（`:169`）。
- 组件级可限幅：`Button.minFontScale/maxFontScale`（`$SDK/ets/component/button.d.ts:769,782`）、`Search.minFontScale/maxFontScale`（`search.d.ts:984,998`）。
- 结论（可由上述两条推出）：**要跟随系统大字体，字号必须写 fp（或随 fp 的令牌）；写 vp 的字号不会缩放。**

### 3.4 行高

**未查到**：官方「文本应用」页只给字号与字重，没有行高数值；`文本排版规范/段落排版规则` 各页正文是图片，无可引用的行高数字。
出处核对：`viking://resources/huawei/ux-design/typography-0000002622688363.md/文本排版/文本排版规范/段落排版规则/段落排版规则_5.md`（内容为两张配图）。

---

## 4. 颜色

### 4.1 语义色（`sys.color`，light = `base` 分区 / dark = `dark` 分区）

| 语义 | Token | Light | Dark | 出处 |
| --- | --- | --- | --- | --- |
| 页面背景 | `ohos_id_color_background` | `#ffffffff` | `#ff18181a` | `sysResource.js:12`（id 125829129）+ `resources.txt` base/dark |
| 次级背景 | `ohos_id_color_sub_background` | `#fff1f3f5` | `#ff000000` | `sysResource.js:15`（id 125829132） |
| 卡片背景 | `ohos_id_color_card_bg` | `#ffffffff` | `#ff2e3033` | `sysResource.js:411`（id 125829555） |
| 列表卡片背景 | `ohos_id_color_list_card_bg` | `#ffffffff` | `#ff202224` | `sysResource.js:414`（id 125829558） |
| 主文字 | `ohos_id_color_text_primary` | `#ff182431` | `#dbffffff` | `sysResource.js:93`（id 125829210） |
| 次要文字 | `ohos_id_color_text_secondary` | `#99182431` | `#99ffffff` | `sysResource.js:99`（id 125829216） |
| 辅助文字 | `ohos_id_color_text_tertiary` | `#66182431` | `#66ffffff` | `sysResource.js:105`（id 125829222） |
| 品牌 / 主色 | `ohos_id_color_emphasize` | `#ff007dff` | `#ff006cde` | `sysResource.js:18`（id 125829135） |
| 警示 | `ohos_id_color_warning` | `#fffa2a2d` | `#ffe64548` | `sysResource.js:24`（id 125829141） |
| 提醒（alert） | `ohos_id_color_alert` | `#ffff7500` | `#ffba5500` | `sysResource.js:27`（id 125829144） |
| 分割线 / 列表分隔 | `ohos_id_color_list_separator` | `#33182431` | `#33ffffff` | `sysResource.js:42`（id 125829159） |
| 标题栏文字 | `ohos_id_color_titlebar_text` | 见 resources.txt | 见 resources.txt | `sysResource.js:264`（id 125829408） |
| 底部页签图标 | `ohos_id_color_bottom_tab_icon` | 见 resources.txt | 见 resources.txt | `sysResource.js:279`（id 125829423） |

> 注意命名与直觉相反：`warning` 是红（#fffa2a2d），`alert` 是橙（#ffff7500）。原文如此，**按 token 语义用，不要按颜色猜**。

### 4.2 引用方式：`$r('sys.color.<token>')`

SDK 组件注释里直接给出了这种写法（组件默认值即用 `sys.color` 令牌），例：
- `$r('sys.color.ohos_id_color_text_primary_activated')` — `$SDK/ets/component/checkbox.d.ts:220`
- `$r('sys.color.font_on_primary')` — `$SDK/ets/component/button.d.ts:661`

### 4.3 深色模式自动适配

- 运行时机制：同一资源 id 在 `resources.txt` 的 `dark` 分区被覆盖（`resources.txt:9812` 起），所以**只要用 `sys.color.*` 令牌，深浅色自动切换**；硬编码 `#ff182431` 则不会。
- 环境侧：`ConfigurationConstant.COLOR_MODE_DARK = 0`、`COLOR_MODE_LIGHT = 1`（`$SDK/ets/api/@ohos.app.ability.ConfigurationConstant.d.ts:57,66`）。
- 设计侧要求：深色模式需与浅色模式保持**层级感知、色彩语义**一致；深色下用户对投影感知降低，通常用**明度**表达层级。
  出处：`viking://resources/huawei/ux-design/dark-mode-0000001823255497.md/深色模式/设计原则/设计原则.md`、`.../设计原则/一致性/一致性_1.md`。

---

## 5. 圆角与阴影

### 5.1 圆角（`sys.float`，`base` 分区 = 手机基线）

| Token | 手机（base） | 眼镜（glasses，仅对照） | 出处 |
| --- | --- | --- | --- |
| `ohos_id_corner_radius_card` | **24vp** | 8vp | `resources.txt:1985`（base）/ `:3`（glasses） |
| `ohos_id_corner_radius_dialog` | **24vp** | 16vp | `resources.txt:1987` / `:4` |
| `ohos_id_corner_radius_default_m` | 18vp | — | `sysResource.js` float 表 + `resources.txt` base |
| `ohos_id_corner_radius_button` | 20vp | — | 同上 |
| `ohos_id_corner_radius_grid` | 12vp | — | 同上 |
| `ohos_id_corner_radius_icon` | 8vp | — | 同上 |
| `ohos_fa_corner_radius_list_card_bg` | 18vp | — | 同上 |

> 卡片/弹层统一用 `ohos_id_corner_radius_card` / `_dialog`（24vp）；网格内小卡片可用 `_grid`（12vp）。**不要用眼镜分区的 8vp/16vp。**

### 5.2 阴影（`sys.float` 令牌，`base` 分区）

| Token | 值 | 出处 |
| --- | --- | --- |
| `ohos_id_shadow_default_xs`（颜色） | `#26000000` | `resources.txt:3056` |
| `ohos_id_shadow_default_sm`（颜色） | `#26000000` | `resources.txt:3057` |
| `ohos_id_shadow_default_md`（颜色） | `#33000000` | `resources.txt:3058` |
| `ohos_id_shadow_default_lg`（颜色） | `#4d000000` | `resources.txt:3059` |
| `ohos_id_shadow_default_xs_shadow` | 20.0 | `resources.txt:3068` |
| `ohos_id_shadow_default_sm_shadow` | 40.0 | `resources.txt:3071` |
| `ohos_id_shadow_default_md_shadow` | 60.0 | `resources.txt:3074` |
| `ohos_id_shadow_default_lg_shadow` | 100.0 | `resources.txt:3077` |

> **未查到**：这些 `*_shadow` 数值的单位说明（是模糊半径还是扩散半径、是否已是 vp），官方文档没有对应说明页。施工时先按 `shadow({ radius: <值>, color: $r('sys.color.ohos_id_shadow_default_md') })` 试，实际观感以真机为准，不要把这几个数字当既定 vp。

---

## 6. 图标（SymbolGlyph + sys.symbol）

### 6.1 用法

- `SymbolGlyph` 通过 `$r` 引用 Resource 创建，**目前仅支持系统预置的 Symbol 资源名**；`SymbolSpan` 可在 Text 内穿插图标。
  出处：`viking://resources/huawei/capabilities/arkts-common-components-symbol.md/图标小符号_SymbolGlyphSymbolSpan/图标小符号_SymbolGlyph_2more_075e83cf.md`。
- 官方示例（原文）：`SymbolGlyph($r('sys.symbol.ohos_folder_badge_plus')).fontSize(96).renderingStrategy(SymbolRenderingStrategy.SINGLE).fontColor([Color.Black, Color.Green, Color.White])` — 同上。
- SDK 签名：`SymbolGlyphInterface` `$SDK/ets/component/symbolglyph.d.ts:29`；`fontSize(value)` `:641`；`fontColor(value: Array<ResourceColor>)` `:659`。尺寸由 `fontSize` 控制（`:623`）。

### 6.2 本 SDK 实际图标数量与来源

- `sys.symbol` 表共 **4027** 条，区间 `sysResource.js:3382–7410`。
- 取值表里同为 `id:<n>, '0xXXXXX' '<name>'` 形式，如 `id:125830644, '0xF0000' 'ohos_wifi'`、`id:125832997, '0xF06D9' 'female_symbols'`（`resources.txt`）。
- 枚举方法（可复算）：`sed -n '3383,7410p' sysResource.js | grep -cE '^\s+[A-Za-z0-9_]+: [0-9]+,'` → 4027。

### 6.3 命名规则（从实测清单归纳）

- 早期系统图标带 `ohos_` 前缀：`ohos_wifi`、`ohos_trash`、`ohos_star`、`ohos_lock`（`sysResource.js:3383` 起连续段）。
- 新增图标无前缀，全小写 snake_case，后缀表达状态：`_fill`（实心）、`_circle` / `_circle_fill`（带圈）、`_badge_*`（角标）、`_slash`（禁用）。
- 引用名与 `sys.symbol.<名字>` 一一对应。

### 6.4 本 SDK 实存常用图标（可直接引用）

```
ohos_wifi  ohos_trash  ohos_trash_circle  ohos_photo  ohos_folder_badge_plus  ohos_mic
ohos_circle  ohos_lock  ohos_star  ohos_arrow_up
bookmark  bookmark_fill  star_bookmark_fill  bookmark_on_bookmark  plus_bookmark
bookshelf  bookshelf_1  bookshelf_badge_plus  bookshelf_badge_plus_fill
bookshelf_badge_checkmark  bookshelf_badge_checkmark_fill
book  book_1  book_open_fill  book_pages  book_pages_fill  book_pages_fill_1
book_badge_play  book_badge_speaker  book_closed_right_left  list_book  list_book_fill
boutique_book  boutique_book_fill  character_book  word_book  ebook  text_book_AI
magnifyingglass  curve_magnifyingglass  gearshape  gearshape_fill
plus  plus_circle  plus_circle_fill  xmark  xmark_circle  xmark_circle_fill
checkmark  checkmark_circle  checkmark_circle_fill  checkmark_square  checkmark_circle_fill_1
star  star_fill  star_circle  star_circle_fill  heart  heart_fill  heart_circle_fill
trash  trash_fill  house  house_fill  share  download  download_1
play_fill  play_circle  play_circle_fill  pause  pause_circle  speaker_plus  speaker_wave_3
arrow_clockwise  arrow_2_circlepath  square_grid_2x2  rectangle_grid_2x1
list_bullet  list_square  list_number  list_letter  character_and_list  more
person_square_fill  cloud_snow  signal_check
```

出处：以上名字全部逐条来自 `$SDK/ets/build-tools/ets-loader/sysResource.js` 的 `symbol` 段（3382–7410），未做任何补写。

### 6.5 书架相关图标（书架页直接可用）

按「下划线切段后任一段属于 {book, books, bookshelf, bookmark, ebook, notepad, read}」统计，4027 条 symbol 里有 **51 条**书/书架类，其中书架页最直接可用的：

| 用途 | 图标名 | 行号（sysResource.js） |
| --- | --- | --- |
| 书架页签 / 空态主图 | `bookshelf` | 4977 |
| 书架（备选） | `bookshelf_1` | 6318 |
| 书架 + 加号（新建/导入） | `bookshelf_badge_plus` / `bookshelf_badge_plus_fill` | 5666 / 4976 |
| 书架 + 对勾（已选） | `bookshelf_badge_checkmark` / `..._fill` | 5665 / 4975 |
| 单本书 | `book` / `book_1` | 4099 / 5333 |
| 翻开的书 | `book_open_fill` | 5332 |
| 书页 | `book_pages` / `book_pages_fill` / `book_pages_fill_1` | 4100 / 4101 / 5577 |
| 书单 | `list_book` / `list_book_fill` | 7093 / 7094 |
| 书签 | `bookmark` / `bookmark_fill` / `star_bookmark` / `star_bookmark_fill` | 3769 / 3770 / 6078 / 3771 |
| 播放（有声书） | `book_badge_play` | 6860 |
| 朗读 | `AI_read_aloud` / `hitouch_read_aloud` | 5020 / 5312 |

- 全部名字逐条来自 `sysResource.js` 的 `symbol` 段，行号即该条目所在行，可直接 `$r('sys.symbol.bookshelf')` 取用。
- 统计口径注意：按**子串**匹配会把 `hand_raised_fingers_spread`（含 read）、`treadmill*`、`ready` 这类误算进来；上表按**下划线切段**匹配，故为 51 条而不是 60+。
- 结论：不需要臆造图标名，书架页要的语义系统里都有。

---

## 7. 空态与加载态

### 7.1 加载态（有官方口径）

- 使用时机：**仅在有内容需要加载或用户需要等待时才使用**（数据加载、文件上传下载、安装更新、耗时任务）。
- 样式选择：已知总量 → 显示准确百分比（`Linear`/`Eclipse`/`Capsule` 等 `ProgressStyle`）；未知总量 → **无限循环动画**；进度条要跟随操作实时更新。
- 视觉反馈：整体进度与实时进度用**可区分**的颜色，可结合品牌色。
- 补充：小于 400ms 的加载，线性进度条动画按 400ms 表现。
  出处：`viking://resources/huawei/ux-design/progress-0000001929656644.md/进度条/如何使用.md`。
- 按钮内等待：强调/普通/文字按钮均可使用等待状态表达「正在执行」，用来替换「加载极快时闪现的弹出框」与「多个连续跳转」。
  出处：`viking://resources/huawei/ux-design/button-0000001929683228.md/按钮/如何使用/如何使用_3.md`。

### 7.2 空态

- 手机端的「空态/无数据」官方设计规范：**未查到**（`viking://resources/huawei/ux-design` 下 401 个 md 中无「空状态」页；检索只命中 `blank-*` 的 Blank 空白填充组件，那是布局组件不是空态规范）。
- 唯一查到的「空界面」口径属于**智能穿戴**：空界面架构无需展示标题等导航类信息，仅通过简单图文告知当前界面状态。
  出处：`viking://resources/huawei/ux-design/application-architecture-0000002202799801.md/应用架构/应用架构/应用架构_2.md`。**这是手表口径，不要直接套到手机书架页。**
- 骨架屏（skeleton）：**未查到**官方推荐写法。

---

## 8. 未查到条目汇总

| # | 条目 | 状态 | 已核对范围 |
| --- | --- | --- | --- |
| 1 | 行高 / 行间距数值 | 未查到 | typography 全部「文本排版规范」页（正文为图片） |
| 2 | 手机端空态（无数据）设计规范 | 未查到 | ux-design 全目录检索 + 401 个 md 名 |
| 3 | 骨架屏（skeleton）官方写法 | 未查到 | 同上 |
| 4 | `HdsTabs` / `HdsNavigation` 组件 | **HarmonyOS hms 面有**（OpenHarmony 面确无） | 2026-12-15 #338 校正：`$HMS` 的 `kits/@kit.UIDesignKit.d.ts` + `api/@hms.hds.hdsBaseComponent.d.ets`；复算见 §1.4 |
| 5 | `ohos_id_shadow_*` 数值的单位 | 未查到 | SDK 无单位注释，官方文档无对应页 |
| 6 | `padding_level*` 层级→vp 的完整映射表 | 未查到（仅零散取值，且同名不同值） | spacing-parameters 目录各页 |
| 7 | 通用列表项高度令牌 | 未查到（只有 `ohos_id_item_size`=76vp 与账号模块 48/56/64vp） | float 表 list 相关项 |

---

## 9. 书架页施工清单

> 一行一处；「令牌」列写 `sys.color.*`/`sys.float.*` 时按 §4/§5 的实际值取。
>
> **组件列口径（2026-12-15 #338）**：列的是**只挂 OpenHarmony 面**时的回落件（纯系统组件）；整机（HarmonyOS）面的等价件见 §1.4 —— 页面根 `HdsNavigation`、底部页签 `HdsTabs`、顶部标题栏 `HdsNavigation.titleBar` / `HdsNavDestination.titleBar`、列表行 `HdsListItemCard`、消息条 `HdsSnackBar`。同一屏只写一套。

| 区块 | 用什么组件 | 尺寸 / 间距 | 字号 | 颜色令牌 | 出处 |
| --- | --- | --- | --- | --- | --- |
| 页面根 | `Navigation`（内容区 `Tabs`） | 全屏；安全区用 `expandSafeArea` | — | `ohos_id_color_background` | §1.2、§4.1 |
| 顶部标题栏 | `Navigation.title`（或 `NavDestination.title`） | 高 56vp；页面左右边距 20vp；图标 24vp（点击区 ≥40vp） | Title_M 24vp Bold | `ohos_id_color_titlebar_text` | §2.4、§3.1、§2.3 |
| 标题栏右侧动作 | `Navigation.menus` + `SymbolGlyph` | 图标 24vp，热区 48vp | — | `ohos_id_color_titlebar_icon` | §2.4、§2.3 |
| 搜索入口 | `Search` | 图标 16vp | Body_M 14fp | `ohos_id_color_text_hint` / `_secondary` | §2.4、§3.2 |
| 书架主体 | `Refresh` + `Grid`（或 `List` + `ListItemGroup`） | 页面边距 20vp；卡片间距 12vp | — | — | §1.3、§2.1、§2.2 |
| 书籍卡片 | `GridItem` → `Column`（封面 `Image` + 文本） | 卡片圆角 24vp（网格内可用 12vp）；卡片间距 12vp | 书名 Title_S 20vp；作者 Caption 10vp | `ohos_id_color_card_bg` | §5.1、§3.1、§4.1 |
| 卡片浮层/阴影 | `shadow({...})` | 用 `ohos_id_shadow_default_md`（#33000000） | — | 阴影色同上 | §5.2 |
| 列表行 | `ListItem` | 行高 ≥76vp（`ohos_id_item_size`）；左右 20vp | Body_L 16fp / Body_M 14fp / Caption 10vp | `ohos_id_color_text_primary` / `_secondary` / `_tertiary` | §2.4、§3.2、§4.1 |
| 行间分割线 | `Divider` | 1vp；左缩进对齐文字 | — | `ohos_id_color_list_separator` | §4.1 |
| 底部页签 | `Tabs` + `TabContent`（`barPosition: End`） | 栏高 56vp；图标 24vp；文字在图标下 | Caption_M 10vp | `ohos_id_color_bottom_tab_icon` / `_off` | §2.4、§3.1、§4.1 |
| 页签图标 | `SymbolGlyph` | 用 `sys.symbol.bookshelf`；24vp；选中/未选中用不同令牌 | — | `ohos_id_color_bottom_tab_icon`（选中）/`_off`（未选中） | §6.1、§4.1 |
| 长按菜单 | `bindContextMenu` / `Menu` | 菜单圆角 24vp；项高 ≥40vp | Body_M 14fp | `ohos_id_color_card_bg` | §5.1、§2.3、§3.2 |
| 加载中 | `Progress`（`Linear`/`Eclipse`）或按钮等待态 | 已知总量给百分比，未知用无限循环 | — | 整体/实时进度用不同色（可用 `ohos_id_color_emphasize`） | §7.1 |
| 空态 | 官方手机规范缺失 → 仅用文字 + 可选 SymbolGlyph | 居中，页边距 20vp | Body_M 14fp | `ohos_id_color_text_secondary` | §7.2（**未查到**，不得自造版式） |
| 主操作（导入/新建） | `Button`（强调态） | 高 ≥40vp；圆角 20vp；图标 16vp | Button1 16fp | `ohos_id_color_emphasize` | §2.3、§5.1、§3.2 |
| 错误提示 | `Toast` / 行内文本 | — | Body_M 14fp | `ohos_id_color_warning`（红）/ `_alert`（橙） | §4.1 |

### 9.1 施工硬约束（摘自本文件）

1. 二级页必须包 `NavDestination`，由 `NavPathStack` 管理（§1.2）。
2. 字号：正文/副标题/按钮走 **fp**，标题走官方 vp 阶梯；要跟随系统大字体，只能靠 fp（§3.3）。
3. 颜色只引 `sys.color.*`，不硬编码十六进制，深浅色才自动切换（§4.3）。
4. 圆角用手机基线 24vp / 12vp，不用眼镜分区值（§5.1）。
5. 任何可点元素热区 ≥40vp，推荐 48vp（§2.3）。
6. 图标只引 §6.4 / §6.5 列出的实存名；书架页签与空态直接用 `sys.symbol.bookshelf` 系列（§6.5）。
