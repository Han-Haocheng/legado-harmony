import { WidgetColors } from '../../widget/WidgetTheme';
import { HosFontPx, HosFontScale, HosRadius, HosSpacing } from '../../theme/HosTokens';

/**
 * 选择模式功能栏（W2-v2 书架，2026-12-13 用户令 #183：功能栏只有两键）。
 *
 * 键面（用户令③连带裁定）：「标签处理」+「删除」——旧「移动到分组」独立入口与
 * 全选/反选/下载/私密键同 PR 删除（手动归类统一走标签处理 Sheet）。
 * 左侧 ✕ = 退出选择模式（模式控制，非功能键）；「已选X本 · 共Y本」= 批量态摘要（规格顶栏口径）。
 *
 * 动作由宿主 BookshelfScreen 转发：onTags → SHEET_TAG_BATCH 标签复选 Sheet；
 * onDelete → 确认弹窗（含选中数量）→ 整本下架（先删章节目录、再删书行，上游 DeleteBooksUseCase 顺序）。
 * 组件默认值 + HosTokens 取值；主题经宿主传入的 readTheme 走 WidgetColors.of，随宿主重渲染同步。
 */
@Component
export struct SelectionActionBar {
  /** 已选中书籍数 */
  @Prop selectedCount: number = 0;
  /** 当前分组可见书籍总数 */
  @Prop totalCount: number = 0;
  /** 宿主主题（readTheme 同源传入） */
  @Prop theme: number = 0;
  onExit: () => void = () => {};
  onTags: () => void = () => {};
  onDelete: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: HosSpacing.xs }) {
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(HosFontPx.body1)
          .fontColor([this.colors().subText])
      }
      .width(28)
      .height(28)
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .borderRadius(HosRadius.smallButton)
      .accessibilityText('关闭选择模式')
      .onClick(() => {
        this.onExit();
      })

      Text('已选' + this.selectedCount.toString() + '本 · 共'
        + this.totalCount.toString() + '本')
        .fontSize(HosFontScale.px(13))
        .fontColor(this.colors().text)

      Blank()

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Text('标签处理')
          .fontSize(HosFontScale.px(12))
          .fontColor(this.colors().accent)
      }
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backgroundColor(Color.Transparent)
      .accessibilityText('标签处理：批量加/移除选中书籍的标签')
      .onClick(() => {
        this.onTags();
      })
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Text('删除')
          .fontSize(HosFontScale.px(12))
          .fontColor(this.colors().danger)
      }
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backgroundColor(Color.Transparent)
      .accessibilityText('删除选中书籍')
      .onClick(() => {
        this.onDelete();
      })
    }
    .padding({ left: 6, right: 6, top: 4, bottom: 4 })
    .margin({ top: 6, left: 8, right: 8 })
    .borderRadius(HosRadius.card)
    .backgroundColor(this.colors().surface)
    .border({ width: 1, color: this.colors().outline })
    .alignItems(VerticalAlign.Center)
  }
}

/** 预览：选择模式功能栏（@Preview 要求，#183 选择模式规格；参数定式随 reuse-index ui-preview） */
@Preview({ title: 'SelectionActionBar', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct SelectionActionBarPreview {
  build() {
    Column() {
      SelectionActionBar({
        selectedCount: 3,
        totalCount: 28,
        theme: 0,
        onExit: (): void => {
        },
        onTags: (): void => {
        },
        onDelete: (): void => {
        }
      })
    }
    .backgroundColor(WidgetColors.of(0).background)
  }
}
