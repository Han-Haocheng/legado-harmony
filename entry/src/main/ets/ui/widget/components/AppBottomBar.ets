import { HosSizes, HosType } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 底部导航条单项（Tabs 的自定义 tabBar builder 内容）。
 *
 * 上游：ui/main/MainScreen.kt:523-557（AppNavigationBar 内逐个 AppNavigationBarItem）
 *       + ui/widget/components/navigation/AppNavigationBar.kt:122-196（选中态 = 图标换实心 + 主题色 + 文字）
 * 形态：图标在上、文字在下，整项居中；选中 = 实心图标 + 主题色（emphasize）+ 中等字重；
 *       未选中 = 线性图标 + 次要文字色。**不画任何自绘指示条**（旧实现是「文字 + 橙色小横条」）。
 *
 * 颜色/字号/尺寸全部来自 ui/theme/HosTokens（sys.color.* / sys.float.* / sys.float.*fp），
 * 本文件不写 hex、不写字号字面量；同一系统资源 id 在 resources.txt 的 dark 分区被覆盖，
 * 因此深浅色跟随系统 Configuration.colorMode 自动切换。
 *
 * 图标名逐个在 SDK 26.0.0 的 sysResource.js symbol 段（3382–7410 行）grep 确认存在：
 *   home      -> house(3697)        / house_fill(3698)
 *   bookshelf -> bookshelf(4977)    / 无 _fill 变体（只有 bookshelf_badge_*_fill），选中靠主题色区分
 *   explore   -> discover(3778)     / discover_fill(3779)
 *   rss       -> dot_radiowaves_left_and_right(4139) / 无 _fill 变体，选中靠主题色区分
 *   my        -> person(4299)       / person_fill(4300)
 *
 * 可聚焦：整项用 Button 承载（docs/ui-baseline §5.5 设备实测 —— Row/Column + focusable 不产生 tab 停靠点），
 * 视觉靠透明背景 + padding(0) 保持；同时给 accessibilityText（含「已选中」）。
 */
@Component
export struct AppBottomBarItem {
  @StorageProp('md3.revision') kitRevision: number = 0;
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 页签文字（上游 MainDestination.labelId 对应的中文） */
  @Prop label: string = '';
  /** 目的地 route：home / bookshelf / explore / rss / my（与 MainDestination.route 一致） */
  @Prop route: string = '';
  /** 是否当前页签 */
  @Prop selected: boolean = false;
  /** 是否显示文字（上游 labelVisibilityMode == 'unlabeled' 时只留图标） */
  @Prop showLabel: boolean = true;
  onTap: () => void = () => {};

  /** 未选中图标（线性态） */
  private iconSource(): Resource {
    if (this.route === 'bookshelf') {
      return $r('sys.symbol.bookshelf');
    }
    if (this.route === 'explore') {
      return $r('sys.symbol.discover');
    }
    if (this.route === 'rss') {
      return $r('sys.symbol.dot_radiowaves_left_and_right');
    }
    if (this.route === 'my') {
      return $r('sys.symbol.person');
    }
    return $r('sys.symbol.house');
  }

  /** 选中图标（实心态；bookshelf / rss 系统没有实心变体，回落同一图标，靠颜色区分） */
  private selectedIconSource(): Resource {
    if (this.route === 'bookshelf') {
      return $r('sys.symbol.bookshelf');
    }
    if (this.route === 'explore') {
      return $r('sys.symbol.discover_fill');
    }
    if (this.route === 'rss') {
      return $r('sys.symbol.dot_radiowaves_left_and_right');
    }
    if (this.route === 'my') {
      return $r('sys.symbol.person_fill');
    }
    return $r('sys.symbol.house_fill');
  }

  /** 选中 = 主题强调色，未选中 = 次要文字色（都是 sys.color.*，深浅色自适应） */
  private tint(): ResourceColor {
    return this.selected ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).onSurfaceVariant;
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Column({ space: 2 }) {
        SymbolGlyph(this.selected ? this.selectedIconSource() : this.iconSource())
          .fontSize(HosSizes.icon)
          .fontColor([this.tint()])
        if (this.showLabel) {
          Text(this.label)
            .fontSize(HosType.body3)
            .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.tint())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .padding({ top: 6, bottom: 6 })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding(0)
    .borderRadius(0)
    .backgroundColor(Color.Transparent)
    // 高度不写死：给最小高度，大字体下由内容撑高；条高由 Tabs.barHeight('auto') 跟随
    .constraintSize({ minHeight: HosSizes.rowMinHeight })
    // 底部条与内容的分隔线（系统列表分隔色，深浅色自适应）
    .border({ width: { top: 0.5 }, color: { top: KitTheme.scheme(this.kitRevision).outlineVariant } })
    .accessibilityText(this.label + (this.selected ? '，已选中' : '，未选中'))
    .onClick(() => {
      this.onTap();
    })
  }
}
