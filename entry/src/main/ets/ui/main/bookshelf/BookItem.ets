import { ReadTheme } from '../../../common/Constants';
import { WidgetColors } from '../../widget/WidgetTheme';
import { BookCoverView } from '../../widget/components/BookCoverView';
import { AppCheckbox } from '../../widget/components/AppCheckbox';
import { BookUiItem } from './BookshelfModels';
import { HosColors, HosFontScale, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';

/**
 * 书架条目。上游：ui/main/bookshelf/BookItem.kt（1,104 行）
 *   BookshelfGridItem(80-153) / BookshelfListItem(165-274) / BookshelfItemCover(276-293)
 *
 * 规格依据（docs/ui-spec-bookshelf.md A4）：
 *   封面 5:7、圆角 4dp、内边距 4dp   → 上游 BookItem.kt:286 / :288 / :284
 *   书名在封面下方、居中、默认 2 行   → 上游 BookItem.kt:139-150
 *   列表项封面宽 84dp、卡片圆角 8dp   → 上游 BookItem.kt:191-273
 *   选中态卡片背景变化               → 上游 BookItem.kt:100
 *
 * 与上游的差异（写在这里，不静默）：
 * 1. 上游按 Material / Miuix / Mochi 三引擎各写一套，本端只有一套形态（鸿蒙原生组件）；
 * 2. 上游封面上的「未读角标 / 左下类型标签」本轮未做（报告「未做」项）；
 * 3. 私密遮罩（PrivateLockedBookItem）本轮不接 PrivateAccessGateway（未移植），只保留视觉占位；
 * 4. 网格项在书名下方多一行「阅读进度」——上游网格只有书名；行文案按上游 desc 槽语义（BookItem.kt:884）
 *    无条件显 dur_chapter_title，空不渲染，无 latest 回退（差异登记 PORTING.md §7.9）。
 *
 * 可交互性：整张卡片用 Button 承载（docs/ui-baseline §5.5：Row + focusable 不产生 tab 停靠点）。
 */

/** 封面比例 5:7（上游 BookItem.kt:286 aspectRatio(5f / 7f)） */
const COVER_ASPECT: number = 5 / 7;
/** 上游 BookshelfItemCover 的 padding(4.dp)（BookItem.kt:284） */
const COVER_PAD: number = 4;
/** 上游列表项封面宽 84dp（BookItem.kt:191-273），按 5:7 推高 */
const LIST_COVER_W: number = 84;
const LIST_COVER_H: number = 118;

/** 网格项：5:7 封面 + 居中书名（2 行）+ 阅读进度行（上游 :884 desc 语义） */
@Component
export struct BookshelfGridItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop item: BookUiItem = new BookUiItem();
  @Prop selected: boolean = false;
  @Prop editMode: boolean = false;
  @Prop locked: boolean = false;
  onTap: (item: BookUiItem) => void = () => {};
  onLongPress: (item: BookUiItem) => void = () => {};
  /** 角标信息钮 → 详情页（P4：长按改批量后，详情入口移到卡片角标） */
  onInfo: (item: BookUiItem) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  /** 进度行文案：按上游 desc 槽语义无条件显 dur_chapter_title（BookItem.kt:884）；空 = 该行不渲染（上游 :251-257 desc?.let），无「有更新显 latest」回退（上游无此物，2026-12-14 删） */
  private chapterText(): string {
    return this.item.durChapterTitle;
  }

  build() {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Column({ space: HosSpacing.xs }) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          BookCoverView({
            name: this.item.name,
            coverSource: this.item.coverUrl,
            fillContainer: true,
            cornerRadius: 4,
            showShadow: false
          })
          if (this.locked) {
            // 私密遮罩占位（上游 PrivateLockedBookItem；网关未移植，按未启用渲染）
            Column() {
              Text('已锁定')
                .fontSize(HosFontScale.px(11))
                .fontColor(this.colors().subText)
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.colors().surface)
            .opacity(0.92)
            .borderRadius(HosRadius.icon)
          }
          if (this.editMode) {
            Column() {
              AppCheckbox({
                checked: this.selected,
                onCheckedChange: () => {
                  this.onTap(this.item);
                }
              })
            }
            .padding(HosSpacing.xs)
            .margin(HosSpacing.xs)
            .backgroundColor(this.colors().surface)
            .borderRadius(20)
          } else {
            // 角标信息钮（P4 新落点，规格 §书架）：常态右下角小圆钮 → 详情页
            Button({ type: ButtonType.Circle, stateEffect: false }) {
              SymbolGlyph($r('sys.symbol.info_circle'))
                .fontSize(HosType.body2)
                .fontColor([this.colors().text])
            }
            .width(24)
            .height(24)
            .padding(HosSpacing.none)
            .margin(HosSpacing.xs)
            .backgroundColor(HosColors.maskRegular)
            .accessibilityText('书籍详情 ' + this.item.name)
            .onClick(() => {
              this.onInfo(this.item);
            })
          }
        }
        .width('100%')
        .aspectRatio(COVER_ASPECT)
        .padding(COVER_PAD)
        .borderRadius(HosRadius.icon)
        .clip(true)

        // 书名：封面下方、居中、默认 2 行（上游 BookItem.kt:139-150）
        Text(this.item.name)
          .fontSize(HosType.body3)
          .fontColor(this.colors().text)
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
          .padding({ left: 4, right: 4 })

        if (this.chapterText().length > 0) {
          Text(this.chapterText())
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .padding({ left: 4, right: 4 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({ bottom: 4 })
      .backgroundColor(this.selected ? this.colors().surfaceLow : Color.Transparent)
      .borderRadius(HosRadius.icon)
    }
    .width('100%')
    .padding(HosSpacing.none)
    .backgroundColor(Color.Transparent)
    .onClick(() => {
      this.onTap(this.item);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onLongPress(this.item);
    }))
    .accessibilityText(this.item.name + (this.selected ? '，已选中' : ''))
  }
}

/** 列表项：左封面 84 + 右侧书名/作者/进度（上游 BookshelfListItem） */
@Component
export struct BookshelfListItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop item: BookUiItem = new BookUiItem();
  @Prop selected: boolean = false;
  @Prop editMode: boolean = false;
  @Prop locked: boolean = false;
  onTap: (item: BookUiItem) => void = () => {};
  onLongPress: (item: BookUiItem) => void = () => {};
  /** 角标信息钮 → 详情页（P4：长按改批量后，详情入口移到卡片角标） */
  onInfo: (item: BookUiItem) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: HosSpacing.md }) {
      if (this.editMode) {
        AppCheckbox({
          checked: this.selected,
          onCheckedChange: () => {
            this.onTap(this.item);
          }
        })
      }
      BookCoverView({
        name: this.item.name,
        coverSource: this.item.coverUrl,
        coverWidth: LIST_COVER_W,
        coverHeight: LIST_COVER_H,
        cornerRadius: 4,
        showShadow: false
      })
      Column({ space: HosSpacing.xs }) {
        Text(this.item.name)
          .fontSize(HosFontScale.px(15))
          .fontColor(this.colors().text)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Start)
        if (this.item.author.length > 0) {
          Text(this.item.author)
            .fontSize(HosType.body3)
            .fontColor(this.colors().subText)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Start)
        }
        if (this.item.durChapterTitle.length > 0) {
          Text(this.item.durChapterTitle)
            .fontSize(HosFontScale.px(11))
            .fontColor(this.colors().subText)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      // 角标信息钮（P4 新落点，规格 §书架）：常态行尾小圆钮 → 详情页
      if (!this.editMode) {
        Button({ type: ButtonType.Circle, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.info_circle'))
            .fontSize(HosType.body2)
            .fontColor([this.colors().text])
        }
        .width(24)
        .height(24)
        .padding(HosSpacing.none)
        .backgroundColor(HosColors.componentNormal)
        .accessibilityText('书籍详情 ' + this.item.name)
        .onClick(() => {
          this.onInfo(this.item);
        })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.selected ? this.colors().surfaceLow : Color.Transparent)
    .onClick(() => {
      this.onTap(this.item);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onLongPress(this.item);
    }))
    .accessibilityText(this.item.name + (this.selected ? '，已选中' : ''))
  }
}
