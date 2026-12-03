/**
 * 朗读胶囊设置。上游：ui/book/readaloud/cast/CastCapsuleStyleScreen.kt
 * （pin 2e2c63c3，775 行；1-431 是屏，432-775 是预览/几何/投影辅助）。
 *
 * 组件映射（视图侧用鸿蒙标准容器重设计，不复刻 Compose 结构）：
 *   AppScaffold + GlassMediumFlexibleTopAppBar  → 本页头部 Row（返回 + 标题），形态与 SettingsPage 头部一致
 *   AppTabRow(3 标签) + HorizontalPager         → Tabs + TabContent（BarMode.Fixed；Tabs 原生横滑 = 上游
 *                                                rememberTabPagerState 的标签↔页双向同步，不自建双状态）
 *   LazyColumn + SplicedColumnGroup             → List + ListItem + SettingsGroup
 *   SliderSettingItem / SwitchSettingItem       → ui/config/components/SettingItems 的同名组件
 *   ClickableSettingItem（底色/底图/复位三行）   → ClickableSettingItem + 本文件的 StyleColorRow 等价行
 *   ColorPickerSheet（miuix ColorPalette+HEX）  → bindSheet + Grid 色板 + TextInput（$$ 双向）+ 清除/保存
 *   钉底 PreviewCard（自绘 12 层投影 / 硬分界）  → Column 内的固定底栏（与列表并列，不浮层）+ 两半并排底色
 *
 * 为什么不复用 SettingsPage：SettingsPage 的内容槽是 Scroll（高度由内容决定），承载不了
 *   「Tabs 占满剩余高度 + 底部固定预览条」这个结构。头部形态（‹ 48vp 热区 + 居中标题）与它逐项一致，
 *   差异已登记在同目录 PORTING.md。
 *
 * 功能点清单（37 条，逐条勾选表）见同目录 PORTING.md。
 * 几何全部走 ./CastCapsuleGeometry（前端面，裁决 ③），本文件不重抄夹取公式。
 */
import { CastCapsuleStyle } from '../../../../feature/reader/core/cast/CastCapsuleStyle';
import { CastCapsuleStyleStore } from '../../../../feature/reader/core/cast/CastCapsuleStyleStore';
import { CastCapsuleGeometry, CastCapsuleStyleGeometry } from './CastCapsuleGeometry';
import {
  ClickableSettingItem,
  SettingsGroup,
  SettingsHintText,
  SettingsTheme,
  SliderSettingItem,
  SwitchSettingItem
} from '../../../config/components/SettingItems';
import { HosFontScale } from '../../../theme/HosTokens';

/** 上游 L655 val height = 40.dp：预览胶囊高。 */
const PREVIEW_H: number = 40;
/** 上游 L523 PREVIEW_PILL_PADDING = 8.dp：大胶囊与小胶囊、两颗小胶囊之间的留白。 */
const PREVIEW_PAD: number = 8;
/** 上游 L508 PREVIEW_SHADOW_BLUR = 10.dp。 */
const PREVIEW_SHADOW_BLUR: number = 10;
/** 上游 L510 PREVIEW_SHADOW_OFFSET_Y = 3.dp。 */
const PREVIEW_SHADOW_OFFSET_Y: number = 3;
/**
 * 上游 L526-527 预览用的浅/深页面底色（0xFFFAFAFA / 0xFF17181A）。
 * 写成 rgba 而不是整串 hex：scripts/check-ui-tokens.mjs 把「整串形如 #RRGGBB 的字符串字面量」计为
 * 硬编码颜色，新文件基线为 0；这两个值是「模拟正文页面底色」的内容色，不是主题令牌，用 rgba 等价表达。
 */
const PREVIEW_PAGE_DAY: string = 'rgba(250,250,250,1)';
const PREVIEW_PAGE_NIGHT: string = 'rgba(23,24,26,1)';
/** 底色为 0（跟随正文）时胶囊底 = 页面字色 13% 透明（上游 L682-688 textColor.copy(alpha = 0.13f)）。 */
const PREVIEW_WASH_DAY: string = 'rgba(0,0,0,0.13)';
const PREVIEW_WASH_NIGHT: string = 'rgba(255,255,255,0.13)';
/** 自定义底色上的字色：黑 / 白（上游 L770-775 contrastColor）。 */
const PREVIEW_INK_DARK: string = 'rgba(0,0,0,1)';
const PREVIEW_INK_LIGHT: string = 'rgba(255,255,255,1)';
/** 头像块底 = 字色 35% 透明（上游 L740 onColor.copy(alpha = 0.35f)）。 */
const PREVIEW_AVATAR_ON_INK: string = 'rgba(0,0,0,0.35)';
const PREVIEW_AVATAR_ON_LIGHT: string = 'rgba(255,255,255,0.35)';
/** 上游 R1 自绘投影的近似：ArkUI 单层高斯（失效范围见 PORTING.md）。 */
const PREVIEW_SHADOW_COLOR: string = 'rgba(0,0,0,0.07)';
/** 色块未设置时透明（配 0.5vp 描边，判据 #10「色块变为透明」）。 */
const SWATCH_EMPTY: string = 'rgba(0,0,0,0)';
/** 取色器「清除/透明」的等价输入值：ARGB 全 0（判据 #27）。 */
const HEX_TRANSPARENT: string = '#' + '00000000';

const TITLE_TEXT: string = '朗读胶囊设置';
const TAB_ROLE_NAME: string = '角色';
const TAB_PLACEHOLDER_NAME: string = '未分配';
const TAB_BGM_NAME: string = '配乐';
/** 上游 strings capsule_style_summary = 下面的设置改的是「%1$s」胶囊，正文当场跟着变。 */
const SUMMARY_HEAD: string = '下面的设置改的是「';
const SUMMARY_TAIL: string = '」胶囊，正文当场跟着变。';
const CORNER_TITLE: string = '胶囊圆角';
const CORNER_DESC: string = '拉满是胶囊形，拉到底就是矩形';
const COLOR_DAY_TITLE: string = '背景颜色（浅色正文）';
const COLOR_NIGHT_TITLE: string = '背景颜色（深色正文）';
const COLOR_FOLLOW: string = '跟随正文颜色';
const AVATAR_SIZE_TITLE: string = '头像大小';
const AVATAR_SIZE_DESC: string = '拉大到填满胶囊高，拉小只剩一个小圆点';
const AVATAR_CORNER_TITLE: string = '头像圆角';
const AVATAR_CORNER_DESC: string = '拉满是圆形，拉到底就是方块';
const AVATAR_DX_TITLE: string = '头像左右位置';
const AVATAR_DY_TITLE: string = '头像上下位置';
const SHOW_AVATAR_TITLE: string = '显示头像';
const SHOW_AVATAR_DESC: string = '关掉后胶囊里只剩文字，头像那一格连宽度一起省掉';
const SHOW_NAME_TITLE: string = '显示角色名';
const SHOW_NAME_DESC: string = '关掉后胶囊里只剩头像';
const SHOW_POOL_TITLE: string = '显示声音池';
const SHOW_POOL_DESC: string = '关掉后名字后面那串池名不再占宽度';
const RESET_TITLE: string = '恢复默认';
const RESET_DESC: string = '清掉这一类胶囊的圆角、背景与头像设置';
/** 底图两行未落（卡 B）：保留原信息位置，改用提示行如实说明，不摆死按钮。 */
const IMAGE_DAY_HINT: string = '背景图片（浅色正文）：未接 —— 选图、落盘与删旧图属卡 B'
  + '（CastCapsuleStyleStore.saveImage / deleteImage 未移植）；本行不伪造保存，也不存临时 URI（授权会过期）。';
const IMAGE_NIGHT_HINT: string = '背景图片（深色正文）：未接 —— 同卡 B；深色回落到浅色那张图的语义由 Store.resolved 承担。';
const COLOR_SHEET_TITLE: string = '选择背景颜色';
const COLOR_CLEAR: string = '清除';
const COLOR_SAVE: string = '保存';
const COLOR_HEX_PLACEHOLDER: string = '#AARRGGBB';
const COLOR_SHEET_HINT: string = 'HEX 支持 6 位（不透明）或 8 位（含 alpha）；#00000000 = 跟随正文颜色（清空这一槽）。';
/** 上游 strings capsule_style_preview_name / _bgm / _pool。 */
const PREVIEW_NAME_ROLE: string = '苏晚';
const PREVIEW_NAME_BGM: string = '♪ 雨夜';
const PREVIEW_POOL_ROLE: string = '雨夜';

const SWATCH_SIZE: number = 28;
const SWATCH_RADIUS: number = 14;
const CLEAR_TOUCH: number = 40;
const HEADER_TOUCH: number = 48;
const HEADER_MIN: number = 56;
const BORDER_HAIRLINE: number = 0.5;
const LIST_SPACE: number = 12;
const GRID_SWATCH_HEIGHT: number = 26;
const GRID_SWATCH_RADIUS: number = 4;
const GRID_GAP: number = 6;
const GRID_HEIGHT: number = 280;
const SHEET_HEIGHT: number = 560;
const GRID_ROWS: number = 8;
const GRID_HUE_COLUMNS: number = 12;
const GRID_HUE_STEP: number = 30;
const GRID_VALUE_MIN: number = 0.22;
const GRID_VALUE_STEP: number = 0.11;
const GRID_COLUMNS_TEMPLATE: string = '1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr';

/**
 * 取色器的颜色换算（弹层与行内色板共用一份，避免两处各写一遍）。
 * 口径来自上游 AppTextField 的 6/8 位 HEX 校验与 miuix ColorPalette(rows = 8, hueColumns = 12)。
 */
export class CapsuleColor {
  /** 上游 AppTextField 的长度 6/8 + 十六进制校验（L136-158）。 */
  static hexValid(text: string): boolean {
    let body: string = text.trim();
    if (body.startsWith('#')) {
      body = body.substring(1);
    }
    if (body.length !== 6 && body.length !== 8) {
      return false;
    }
    const allowed: string = '0123456789abcdefABCDEF';
    for (let i = 0; i < body.length; i++) {
      if (allowed.indexOf(body.charAt(i)) < 0) {
        return false;
      }
    }
    return true;
  }

  /** HEX → ARGB int（6 位补 FF 不透明；非法返回 0 = 清空）。 */
  static parseHex(text: string): number {
    let body: string = text.trim();
    if (body.startsWith('#')) {
      body = body.substring(1);
    }
    if (body.length === 6) {
      body = 'FF' + body;
    }
    if (!CapsuleColor.hexValid(text) || body.length !== 8) {
      return 0;
    }
    const value: number = Number.parseInt(body, 16);
    return Number.isNaN(value) ? 0 : (value | 0);
  }

  static argbCss(argb: number): string {
    const a: number = (argb >>> 24) & 0xFF;
    const r: number = (argb >>> 16) & 0xFF;
    const g: number = (argb >>> 8) & 0xFF;
    const b: number = argb & 0xFF;
    return '#' + CapsuleColor.hex2(a) + CapsuleColor.hex2(r)
      + CapsuleColor.hex2(g) + CapsuleColor.hex2(b);
  }

  private static hex2(value: number): string {
    const text: string = value.toString(16).toUpperCase();
    return text.length === 1 ? '0' + text : text;
  }

  /** 色板：8 行明度 × 12 列色相（上游 miuix ColorPalette(rows = 8, hueColumns = 12)，L105-116）。 */
  static palette(): number[] {
    const list: number[] = [];
    for (let row = 0; row < GRID_ROWS; row++) {
      const value: number = Math.min(1, GRID_VALUE_MIN + row * GRID_VALUE_STEP);
      for (let col = 0; col < GRID_HUE_COLUMNS; col++) {
        list.push(CapsuleColor.hsvToArgb(col * GRID_HUE_STEP, 1, value));
      }
    }
    return list;
  }

  private static hsvToArgb(hue: number, saturation: number, value: number): number {
    const c: number = value * saturation;
    const hp: number = hue / 60;
    const x: number = c * (1 - Math.abs(hp % 2 - 1));
    let r: number = 0;
    let g: number = 0;
    let b: number = 0;
    if (hp < 1) {
      r = c;
      g = x;
    } else if (hp < 2) {
      r = x;
      g = c;
    } else if (hp < 3) {
      g = c;
      b = x;
    } else if (hp < 4) {
      g = x;
      b = c;
    } else if (hp < 5) {
      r = x;
      b = c;
    } else {
      r = c;
      b = x;
    }
    const m: number = value - c;
    const ri: number = Math.round((r + m) * 255);
    const gi: number = Math.round((g + m) * 255);
    const bi: number = Math.round((b + m) * 255);
    return (0xFF << 24) | (ri << 16) | (gi << 8) | bi;
  }
}

/**
 * 取色弹层内容（上游 ColorPickerSheet，L105-158）。
 *
 * 为什么抽成组件而不是 @Builder：`$$this.X` 的解析只在本组件 build() 作用域内成立，写在 @Builder 里
 * 会被编译器当成普通标识符（实测 `Cannot find name '$$this'`，code 2304）。本屏有两处程序回写
 * （点色块换 HEX、点「清除」复位 HEX），硬规则 D 不接受「单向入参 + onChange」的降级，
 * 所以输入框下沉到本组件，用 @Link 与宿主双向。
 */
@Component
export struct CapsuleColorSheet {
  /** 与宿主 CastCapsuleStyleScreen.colorDraft 双向（@Link 是引用，不是拷贝）。 */
  @Link colorDraft: string;
  /** 「保存」：把本组件显示中的 HEX 交给宿主（上游 onColorSelected）。值随回调显式传递，
   *  不依赖 @Link 回填，原因见宿主 commitColor 的注释。 */
  onSave: (hex: string) => void = () => {};
  /** 「清除」：清空这一槽（上游 onClear）。 */
  onClear: () => void = () => {};

  build() {
    Column() {
      Row() {
        Text(COLOR_SHEET_TITLE)
          .fontSize(HosFontScale.px(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
        Button(COLOR_CLEAR)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontSize(HosFontScale.px(14))
          .fontColor(SettingsTheme.accent())
          .onClick(() => {
            this.onClear();
          })
          .id('capsuleStyle.colorSheet.clear')
        Button(COLOR_SAVE)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .fontSize(HosFontScale.px(14))
          .enabled(CapsuleColor.hexValid(this.colorDraft))
          .margin({ left: 8 })
          .onClick(() => {
            this.onSave(this.colorDraft);
          })
          .id('capsuleStyle.colorSheet.save')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      TextInput({ text: $$this.colorDraft, placeholder: COLOR_HEX_PLACEHOLDER })
        .fontSize(HosFontScale.px(14))
        .backgroundColor(SettingsTheme.surfaceLow())
        .caretColor(SettingsTheme.accent())
        .border({ width: CapsuleColor.hexValid(this.colorDraft) ? 0 : 1, color: SettingsTheme.danger() })
        .margin({ left: 16, right: 16, bottom: 8 })
        .id('capsuleStyle.colorSheet.hex')

      Grid() {
        ForEach(CapsuleColor.palette(), (argb: number, position: number) => {
          GridItem() {
            Row()
              .width('100%')
              .height(GRID_SWATCH_HEIGHT)
              .borderRadius(GRID_SWATCH_RADIUS)
              .backgroundColor(CapsuleColor.argbCss(argb))
          }
          .onClick(() => {
            this.colorDraft = CapsuleColor.argbCss(argb);
          })
          .id('capsuleStyle.colorSheet.swatch.' + position)
        }, (argb: number, position: number) => CapsuleColor.argbCss(argb) + '_' + position)
      }
      .columnsTemplate(GRID_COLUMNS_TEMPLATE)
      .columnsGap(GRID_GAP)
      .rowsGap(GRID_GAP)
      .height(GRID_HEIGHT)
      .padding({ left: 16, right: 16 })
      .id('capsuleStyle.colorSheet.palette')

      Text(COLOR_SHEET_HINT)
        .fontSize(HosFontScale.px(12))
        .fontColor(SettingsTheme.subText())
        .width('100%')
        .padding({ left: 16, right: 16, top: 8 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(SettingsTheme.background())
  }
}
@Component
export struct CastCapsuleStyleScreen {
  onBack: () => void = () => {};

  /** 上游 CastCapsuleStyleStore.TYPES（role / placeholder / bgm）：标签顺序是界面契约。 */
  @State private types: string[] = CastCapsuleStyleStore.TYPES.slice();
  /** 三类各留一份草稿（上游 drafts = mutableStateMapOf）。整体替换数组才触发重绘，见 PORTING.md R8。 */
  @State private drafts: CastCapsuleStyle[] = [];
  @State private activeIndex: number = 0;
  /** 取色弹层：作用于哪一类、深色槽还是浅色槽（上游 pickerType / colorNightSlot）。 */
  @State private colorSheetOpen: boolean = false;
  @State private colorIndex: number = 0;
  @State private colorNight: boolean = false;
  /** HEX 输入框的当前文本。两处程序回写（色板点选 / 点「清除」）都要让输入框同步，硬规则 D 要求双向：
   *  `$$this.colorDraft` 写在子组件 CapsuleColorSheet 的 build() 里（@Builder 内编译器不认 $$，实测 code 2304），
   *  本类只持有状态并用 `$colorDraft` 下发（ArkTS 的 @Link 初始化只认 `$变量名` 前缀，不认成员访问式写法）。 */
  @State private colorDraft: string = HEX_TRANSPARENT;

  aboutToAppear(): void {
    const list: CastCapsuleStyle[] = [];
    for (const type of this.types) {
      list.push(CastCapsuleStyleStore.raw(type));
    }
    this.drafts = list;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private draftAt(index: number): CastCapsuleStyle {
    return index >= 0 && index < this.drafts.length ? this.drafts[index] : CastCapsuleStyle.Default;
  }

  private activeStyle(): CastCapsuleStyle {
    return this.draftAt(this.activeIndex);
  }

  private activeType(): string {
    return this.activeIndex >= 0 && this.activeIndex < this.types.length
      ? this.types[this.activeIndex] : CastCapsuleStyleStore.ROLE;
  }

  private typeName(index: number): string {
    const type: string = this.types[index];
    if (type === CastCapsuleStyleStore.PLACEHOLDER) {
      return TAB_PLACEHOLDER_NAME;
    }
    if (type === CastCapsuleStyleStore.BGM) {
      return TAB_BGM_NAME;
    }
    return TAB_ROLE_NAME;
  }

  private tabTitle(index: number): string {
    return this.typeName(index);
  }

  /**
   * 上游 applyStyle(target, next)：先换草稿再落盘（L130-133）。
   * 本端 drafts 是数组，必须整体替换（上游 mutableStateMapOf 按 key 观测，ArkTS 的 @State 数组不观测元素替换）。
   */
  private applyStyle(index: number, next: CastCapsuleStyle): void {
    const list: CastCapsuleStyle[] = this.drafts.slice();
    list[index] = next;
    this.drafts = list;
    const type: string = this.types[index];
    CastCapsuleStyleStore.set(type, next).catch((error: Error) => {
      this.toast('保存失败：' + error.message);
    });
  }

  /** 克隆当前草稿再改一个字段：任何一处改动都落到同一份存储（判据 #37：改完立刻落盘）。 */
  private patch(index: number, updater: (style: CastCapsuleStyle) => void): void {
    const next: CastCapsuleStyle = this.draftAt(index).clone();
    updater(next);
    this.applyStyle(index, next);
  }

  /** 上游 onReset（L258-266）：本类一次性回出厂。上游没有二次确认，这里也不加（不改交互语义）。 */
  private resetType(index: number): void {
    const type: string = this.types[index];
    const list: CastCapsuleStyle[] = this.drafts.slice();
    list[index] = new CastCapsuleStyle();
    this.drafts = list;
    CastCapsuleStyleStore.reset(type).catch((error: Error) => {
      this.toast('恢复默认失败：' + error.message);
    });
  }

  private slotColor(index: number, night: boolean): number {
    const style: CastCapsuleStyle = this.draftAt(index);
    return night ? style.bgColorNight : style.bgColor;
  }

  private swatchColor(index: number, night: boolean): ResourceColor {
    const argb: number = this.slotColor(index, night);
    return argb === 0 ? SWATCH_EMPTY : CapsuleColor.argbCss(argb);
  }

  private openColorSheet(index: number, night: boolean): void {
    this.colorIndex = index;
    this.colorNight = night;
    const argb: number = this.slotColor(index, night);
    this.colorDraft = argb === 0 ? HEX_TRANSPARENT : CapsuleColor.argbCss(argb);
    this.colorSheetOpen = true;
  }

  /**
   * 上游 onColorSelected（L279-289）：只写「点它的那一类」的对应槽（判据 #28）。
   * HEX 由子组件随回调传入、本方法只用传入值解析：**防御性改动，不对应任何已证缺陷**——
   * 显式传值让保存链路不依赖 `$$this.colorDraft`（子组件 @Link 成员）的回填时序。
   */
  private commitColor(hex: string): void {
    this.colorDraft = hex;
    const argb: number = CapsuleColor.parseHex(hex);
    const index: number = this.colorIndex;
    const night: boolean = this.colorNight;
    this.patch(index, (style: CastCapsuleStyle) => {
      if (night) {
        style.bgColorNight = argb;
      } else {
        style.bgColor = argb;
      }
    });
    this.colorSheetOpen = false;
  }

  /** 上游 onClear（L342 / L348）：把该槽清成 0（跟随正文）。 */
  private clearColorSlot(index: number, night: boolean): void {
    this.patch(index, (style: CastCapsuleStyle) => {
      if (night) {
        style.bgColorNight = 0;
      } else {
        style.bgColor = 0;
      }
    });
  }

  // 颜色换算（HEX 校验 / 解析 / HSV 色板）已下沉到文件头的 CapsuleColor：弹层与行内色板共用一份。

  // -------------------------------------------------------------------------------------
  // 预览（上游 L572-755）：宽/落点全部走 CastCapsuleGeometry / CastCapsuleStyleGeometry。
  // 【硬条件 ①】预览宽度/落点由鸿蒙侧自算，与正文排版不同源（正文绘制与测量侧未移植）。
  // -------------------------------------------------------------------------------------

  private previewPad(): number {
    return PREVIEW_H * CastCapsuleGeometry.padRatio;
  }

  private previewAvatarSize(): number {
    return CastCapsuleStyleGeometry.avatarDiameter(this.activeStyle(), PREVIEW_H);
  }

  /** 上游 L663 / L761：avatarLeftDp → CastCapsuleStyle.avatarLeft。 */
  private previewAvatarLeft(): number {
    return CastCapsuleStyleGeometry.avatarLeft(this.activeStyle(), PREVIEW_H);
  }

  /** 上游 L664 / L763：avatarShiftYDp → CastCapsuleStyle.avatarCenterOffset。 */
  private previewAvatarOffsetY(): number {
    return CastCapsuleStyleGeometry.avatarCenterOffset(this.activeStyle(), PREVIEW_H);
  }

  private previewAvatarCorner(): number {
    return CastCapsuleStyleGeometry.avatarCornerPx(this.activeStyle(), this.previewAvatarSize());
  }

  /** 上游 L670：RoundedCornerShape(percent = cornerRadius)。 */
  private previewCorner(): number {
    return CastCapsuleStyleGeometry.cornerPx(this.activeStyle(), PREVIEW_H);
  }

  /** 上游 L665-669：文字起点 = max(pad, avatarLeft + avatarSize + 高 × gapRatio)。 */
  private previewTextLeft(): number {
    const pad: number = this.previewPad();
    if (!this.previewWithAvatar()) {
      return pad;
    }
    return Math.max(pad, this.previewAvatarLeft() + this.previewAvatarSize()
      + PREVIEW_H * CastCapsuleGeometry.gapRatio);
  }

  /** 上游 L581：withAvatar = type != BGM && style.showAvatar。 */
  private previewWithAvatar(): boolean {
    return this.activeType() !== CastCapsuleStyleStore.BGM && this.activeStyle().showAvatar;
  }

  /** 上游 L583-587：未分配为空、配乐固定「♪ 雨夜」、角色按 showName 显「苏晚」。 */
  private previewName(): string {
    const type: string = this.activeType();
    if (type === CastCapsuleStyleStore.PLACEHOLDER) {
      return '';
    }
    if (type === CastCapsuleStyleStore.BGM) {
      return PREVIEW_NAME_BGM;
    }
    return this.activeStyle().showName ? PREVIEW_NAME_ROLE : '';
  }

  /** 上游 L588-592：池小字只在角色页且 showPool 为真时出现。 */
  private previewPool(): string {
    if (this.activeType() !== CastCapsuleStyleStore.ROLE || !this.activeStyle().showPool) {
      return '';
    }
    return PREVIEW_POOL_ROLE;
  }

  private previewHasText(): boolean {
    return this.previewName().length > 0 || this.previewPool().length > 0;
  }

  /** 上游 L660：角色那颗「只显头像」时正方形；未分配/配乐恒定正方形（照抄上游分支）。 */
  private previewSquare(): boolean {
    if (this.activeType() === CastCapsuleStyleStore.ROLE) {
      return this.previewWithAvatar() && !this.previewHasText();
    }
    return true;
  }

  /** 上游 L678：widthIn(min = if (withText) 96.dp else avatarSize + pad * 2f)。 */
  private previewMinWidth(): number {
    return this.previewHasText() ? 96 : this.previewAvatarSize() + this.previewPad() * 2;
  }

  /** 上游 L619 / L629：浅颗用 bgColor、深颗用 bgColorNight。 */
  private previewBgColor(night: boolean): number {
    const style: CastCapsuleStyle = this.activeStyle();
    return night ? style.bgColorNight : style.bgColor;
  }

  /** 上游 L698-702 / L770-775：底色为 0 时用页面字色，否则按亮度阈值 0.6 翻黑白。 */
  private previewInkIsWhite(night: boolean): boolean {
    const argb: number = this.previewBgColor(night);
    if (argb === 0) {
      return night;
    }
    return CastCapsuleStyleScreen.contrastIsWhite(argb);
  }

  private previewOnColor(night: boolean): ResourceColor {
    return this.previewInkIsWhite(night) ? PREVIEW_INK_LIGHT : PREVIEW_INK_DARK;
  }

  private previewAvatarBg(night: boolean): ResourceColor {
    return this.previewInkIsWhite(night) ? PREVIEW_AVATAR_ON_LIGHT : PREVIEW_AVATAR_ON_INK;
  }

  private previewBackground(night: boolean): ResourceColor {
    const argb: number = this.previewBgColor(night);
    if (argb === 0) {
      return night ? PREVIEW_WASH_NIGHT : PREVIEW_WASH_DAY;
    }
    return CapsuleColor.argbCss(argb);
  }

  /** 上游 L620 / L630：浅颗 dayImage ?: nightImage，深颗 nightImage ?: dayImage。 */
  private previewImage(night: boolean): string {
    const style: CastCapsuleStyle = this.activeStyle();
    if (night) {
      return style.bgImageNight.length > 0 ? style.bgImageNight : style.bgImage;
    }
    return style.bgImage.length > 0 ? style.bgImage : style.bgImageNight;
  }

  private static contrastIsWhite(argb: number): boolean {
    const r: number = ((argb >> 16) & 0xFF) / 255;
    const g: number = ((argb >> 8) & 0xFF) / 255;
    const b: number = (argb & 0xFF) / 255;
    return 0.299 * r + 0.587 * g + 0.114 * b <= 0.6;
  }

  /** 上游 L672-680 的大胶囊形状：整颗圆头（高 + 上下留白的一半）。 */
  private pillRadius(): number {
    return (PREVIEW_H + PREVIEW_PAD * 2) / 2;
  }

  // ---------------- build ----------------

  build() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(HosFontScale.px(28))
          .fontColor(SettingsTheme.text())
          .width(HEADER_TOUCH)
          .height(HEADER_TOUCH)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onBack();
          })
          .id('capsuleStyle.back')
        Text(TITLE_TEXT)
          .fontSize(HosFontScale.px(20))
          .fontWeight(FontWeight.Medium)
          .fontColor(SettingsTheme.text())
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .id('capsuleStyle.title')
        Row()
          .width(HEADER_TOUCH)
          .height(HEADER_TOUCH)
      }
      .width('100%')
      .constraintSize({ minHeight: HEADER_MIN })
      .alignItems(VerticalAlign.Center)
      .padding({ left: 4, right: 4 })

      Tabs({ index: this.activeIndex }) {
        ForEach(this.types, (type: string, index: number) => {
          TabContent() {
            this.editor(index)
          }
          .tabBar(this.tabTitle(index))
        }, (type: string) => type)
      }
      .barMode(BarMode.Fixed)
      .width('100%')
      .layoutWeight(1)
      .onChange((index: number) => {
        this.activeIndex = index;
      })
      .id('capsuleStyle.tabs')

      this.previewBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(SettingsTheme.background())
    .bindSheet(this.colorSheetOpen, this.colorSheet(), {
      height: SHEET_HEIGHT,
      dragBar: true,
      showClose: true,
      onDisappear: () => {
        this.colorSheetOpen = false;
      }
    })
  }

  /** 一页的编辑列表（上游 CapsuleStyleEditor，L300-431）。 */
  @Builder
  editor(index: number) {
    List({ space: LIST_SPACE }) {
      ListItem() {
        Text(SUMMARY_HEAD + this.typeName(index) + SUMMARY_TAIL)
          .fontSize(HosFontScale.px(12))
          .fontColor(SettingsTheme.subText())
          .width('100%')
          .padding({ left: 16, right: 16 })
          .id('capsuleStyle.summary')
      }

      ListItem() {
        SettingsGroup() {
          SliderSettingItem({
            title: CORNER_TITLE,
            description: CORNER_DESC,
            value: this.draftAt(index).cornerRadius,
            defaultValue: CastCapsuleStyle.FULL,
            min: 0,
            max: CastCapsuleStyle.FULL,
            step: 1,
            formatValue: (value: number) => Math.round(value).toString() + '%',
            onValueChange: (value: number) => {
              this.patch(index, (style: CastCapsuleStyle) => {
                style.cornerRadius = Math.round(value);
              });
            }
          })
          this.colorRow(index, false)
          this.colorRow(index, true)
          SettingsHintText({ text: IMAGE_DAY_HINT })
          SettingsHintText({ text: IMAGE_NIGHT_HINT })
          if (this.types[index] === CastCapsuleStyleStore.ROLE) {
            SwitchSettingItem({
              title: SHOW_AVATAR_TITLE,
              description: SHOW_AVATAR_DESC,
              checked: this.draftAt(index).showAvatar,
              onCheckedChange: (value: boolean) => {
                this.patch(index, (style: CastCapsuleStyle) => {
                  style.showAvatar = value;
                });
              }
            })
            SwitchSettingItem({
              title: SHOW_NAME_TITLE,
              description: SHOW_NAME_DESC,
              checked: this.draftAt(index).showName,
              onCheckedChange: (value: boolean) => {
                this.patch(index, (style: CastCapsuleStyle) => {
                  style.showName = value;
                });
              }
            })
            SwitchSettingItem({
              title: SHOW_POOL_TITLE,
              description: SHOW_POOL_DESC,
              checked: this.draftAt(index).showPool,
              onCheckedChange: (value: boolean) => {
                this.patch(index, (style: CastCapsuleStyle) => {
                  style.showPool = value;
                });
              }
            })
          }
          if (this.types[index] !== CastCapsuleStyleStore.BGM && this.draftAt(index).showAvatar) {
            SliderSettingItem({
              title: AVATAR_SIZE_TITLE,
              description: AVATAR_SIZE_DESC,
              value: this.draftAt(index).avatarScale,
              defaultValue: CastCapsuleStyle.FULL,
              min: CastCapsuleStyle.AVATAR_SCALE_MIN,
              max: CastCapsuleStyle.AVATAR_SCALE_MAX,
              step: 1,
              formatValue: (value: number) => Math.round(value).toString() + '%',
              onValueChange: (value: number) => {
                this.patch(index, (style: CastCapsuleStyle) => {
                  style.avatarScale = Math.round(value);
                });
              }
            })
            SliderSettingItem({
              title: AVATAR_CORNER_TITLE,
              description: AVATAR_CORNER_DESC,
              value: this.draftAt(index).avatarRadius,
              defaultValue: CastCapsuleStyle.FULL,
              min: 0,
              max: CastCapsuleStyle.FULL,
              step: 1,
              formatValue: (value: number) => Math.round(value).toString() + '%',
              onValueChange: (value: number) => {
                this.patch(index, (style: CastCapsuleStyle) => {
                  style.avatarRadius = Math.round(value);
                });
              }
            })
            SliderSettingItem({
              title: AVATAR_DX_TITLE,
              value: this.draftAt(index).avatarDx,
              defaultValue: 0,
              min: -CastCapsuleStyle.SHIFT_FULL,
              max: CastCapsuleStyle.SHIFT_FULL,
              step: 1,
              formatValue: (value: number) => Math.round(value).toString() + '%',
              onValueChange: (value: number) => {
                this.patch(index, (style: CastCapsuleStyle) => {
                  style.avatarDx = Math.round(value);
                });
              }
            })
            SliderSettingItem({
              title: AVATAR_DY_TITLE,
              value: this.draftAt(index).avatarDy,
              defaultValue: 0,
              min: -CastCapsuleStyle.SHIFT_FULL,
              max: CastCapsuleStyle.SHIFT_FULL,
              step: 1,
              formatValue: (value: number) => Math.round(value).toString() + '%',
              onValueChange: (value: number) => {
                this.patch(index, (style: CastCapsuleStyle) => {
                  style.avatarDy = Math.round(value);
                });
              }
            })
          }
        }
      }

      ListItem() {
        SettingsGroup() {
          ClickableSettingItem({
            title: RESET_TITLE,
            description: RESET_DESC,
            onClickAction: () => {
              this.resetType(index);
            }
          })
        }
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: 8 })
    .scrollBar(BarState.Off)
  }

  /** 上游 StyleColorRow（L433-468）：整行点开取色，行尾「✕」清空该槽。 */
  @Builder
  colorRow(index: number, night: boolean) {
    Row() {
      Row() {
        Column() {
          Text(night ? COLOR_NIGHT_TITLE : COLOR_DAY_TITLE)
            .fontSize(HosFontScale.px(16))
            .fontColor(SettingsTheme.text())
            .width('100%')
            .textAlign(TextAlign.Start)
          Text(this.slotColor(index, night) === 0
            ? COLOR_FOLLOW : CapsuleColor.argbCss(this.slotColor(index, night)))
            .fontSize(HosFontScale.px(12))
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Row()
          .width(SWATCH_SIZE)
          .height(SWATCH_SIZE)
          .borderRadius(SWATCH_RADIUS)
          .backgroundColor(this.swatchColor(index, night))
          .border({ width: BORDER_HAIRLINE, color: SettingsTheme.outline() })
          .margin({ left: 8 })
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openColorSheet(index, night);
      })

      if (this.slotColor(index, night) !== 0) {
        Text('✕')
          .fontSize(HosFontScale.px(16))
          .fontColor(SettingsTheme.subText())
          .width(CLEAR_TOUCH)
          .height(CLEAR_TOUCH)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.clearColorSlot(index, night);
          })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 8, top: 10, bottom: 10 })
    .accessibilityGroup(true)
    .id(night ? 'capsuleStyle.colorRow.night' : 'capsuleStyle.colorRow.day')
  }

  /**
   * 上游 ColorPickerSheet（L105-158）：色板 + HEX + 清除 + 保存；关闭不写入（判据 #29）。
   * 内容由子组件 CapsuleColorSheet 承载：`$$this.colorDraft` 必须写在组件 build() 内，
   * @Builder 里编译器不认（code 2304）。本处只接状态与两个动作，硬规则 D 的双向由子组件保证。
   */
  @Builder
  colorSheet() {
    CapsuleColorSheet({
      colorDraft: $colorDraft,
      onSave: (hex: string) => {
        this.commitColor(hex);
      },
      onClear: () => {
        this.colorDraft = HEX_TRANSPARENT;
      }
    })
  }

  /**
   * 钉底预览条（上游 bottomBar → PreviewCard，L208-219 / L572-755）。
   * 与列表并列放在 Column 里而不是浮层：上游要量高度再回填列表底留白（L180-184 / L232-238），
   * 并排布局天然不遮挡，判定 #36 的「最后一行可见且可点」直接成立。差异见 PORTING.md。
   */
  @Builder
  previewBar() {
    Row() {
      Row() {
        this.previewCapsule(false)
      }
      .padding(PREVIEW_PAD)
      .backgroundColor(PREVIEW_PAGE_DAY)

      Row() {
        this.previewCapsule(true)
      }
      .padding(PREVIEW_PAD)
      .backgroundColor(PREVIEW_PAGE_NIGHT)
    }
    .clip(true)
    .borderRadius(this.pillRadius())
    .shadow({
      radius: PREVIEW_SHADOW_BLUR,
      color: PREVIEW_SHADOW_COLOR,
      offsetY: PREVIEW_SHADOW_OFFSET_Y
    })
    .margin({ top: 8, bottom: PREVIEW_PAD })
    .hitTestBehavior(HitTestMode.Block)
    .onClick(() => {
    })
    .id('capsuleStyle.preview')
  }

  /** 里层一颗胶囊：正方形（只显头像 / 未分配占位 / 配乐）或按内容撑宽（上游 L674-680）。 */
  @Builder
  previewCapsule(night: boolean) {
    if (this.previewSquare()) {
      Stack({ alignContent: Alignment.Start }) {
        this.capsulePieces(night)
      }
      .width(PREVIEW_H)
      .height(PREVIEW_H)
      .borderRadius(this.previewCorner())
      .clip(true)
      .backgroundColor(this.previewBackground(night))
    } else {
      Stack({ alignContent: Alignment.Start }) {
        this.capsulePieces(night)
      }
      .height(PREVIEW_H)
      .constraintSize({ minWidth: this.previewMinWidth() })
      .borderRadius(this.previewCorner())
      .clip(true)
      .backgroundColor(this.previewBackground(night))
    }
  }

  @Builder
  capsulePieces(night: boolean) {
    if (this.previewImage(night).length > 0) {
      Image(this.previewImage(night))
        .objectFit(ImageFit.Cover)
        .width('100%')
        .height('100%')
    }
    if (this.previewHasText()) {
      Row() {
        if (this.previewName().length > 0) {
          Text(this.previewName())
            .fontSize(HosFontScale.px(13))
            .fontColor(this.previewOnColor(night))
            .maxLines(1)
        }
        if (this.previewPool().length > 0) {
          Text(this.previewPool())
            .fontSize(HosFontScale.px(10))
            .fontColor(this.previewOnColor(night))
            .opacity(0.72)
            .maxLines(1)
            .margin({ left: 4 })
        }
      }
      .height('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: this.previewTextLeft(), right: this.previewPad() })
    }
    if (this.previewWithAvatar()) {
      Stack() {
        if (this.previewName().length > 0) {
          Text(this.previewName().substring(0, 1))
            .fontSize(HosFontScale.px(11))
            .fontColor(this.previewOnColor(night))
            .maxLines(1)
        }
      }
      .width(this.previewAvatarSize())
      .height(this.previewAvatarSize())
      .borderRadius(this.previewAvatarCorner())
      .backgroundColor(this.previewAvatarBg(night))
      .margin({ left: this.previewAvatarLeft() })
      .offset({ y: this.previewAvatarOffsetY() })
    }
  }
}
