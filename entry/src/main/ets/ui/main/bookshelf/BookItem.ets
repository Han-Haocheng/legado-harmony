import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../../widget/WidgetTheme';
import { BookCoverView } from '../../widget/components/BookCoverView';
import { AppCheckbox } from '../../widget/components/AppCheckbox';
import { AppFloatingActionButton } from '../../widget/components/AppFloatingActionButton';
import { AppText, AppTextStyle } from '../../widget/components/AppText';
import { BookUiItem } from './BookshelfModels';

/**
 * 书架条目。上游：ui/main/bookshelf/BookItem.kt（1,104 行）
 *   BookshelfGridItem(81) / BookshelfListItem(112) / BookshelfItemCover(18) / BookItemIntro(17)
 *   + BookItem(306)（条目功能态：进度、更新角标、本地/音频标记）+ PrivateLockedBookItem(70)
 *
 * 与上游的差异：
 * 1. 上游按 Material / Miuix / Mochi 三引擎各写一套，本端只有一套形态（对齐 Material）；
 * 2. 私密遮罩（PrivateLockedBookItem）本轮不接 PrivateAccessGateway（未移植），只保留视觉占位；
 * 3. 长按菜单由页面用原生 bindMenu 挂，条目本身只上报回调。
 *
 * 文本一律 ResourceStr（资源已落地），这里是条目自身的进度/章节文案，由页面传入。
 */

/** 网格项：2:3 封面 + 书名 + 最近阅读章节 */
@Component
export struct BookshelfGridItem {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop item: BookUiItem = new BookUiItem();
  @Prop showUnreadTag: boolean = true;
  @Prop selected: boolean = false;
  @Prop editMode: boolean = false;
  @Prop locked: boolean = false;
  onTap: (item: BookUiItem) => void = () => {};
  onLongPress: (item: BookUiItem) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  /** 上游「有更新」判定：最新章节时间晚于已读章节时间 */
  private hasNewChapter(): boolean {
    return this.item.latestChapterTime > this.item.readTime;
  }

  build() {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        BookCoverView({
          name: this.item.name,
          coverSource: this.item.coverUrl,
          coverWidth: 104,
          coverHeight: 146
        })
        if (this.locked) {
          // 私密遮罩占位（上游 PrivateLockedBookItem）
          Column() {
            AppText({ text: '已锁定', style: AppTextStyle.LABEL_SMALL })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#CC000000')
          .borderRadius(4)
        }
        if (this.editMode) {
          Column() {
            AppCheckbox({ checked: this.selected, onCheckedChange: () => {
              this.onTap(this.item);
            } })
          }
          .padding(4)
          .margin(6)
          .backgroundColor(this.colors().surface)
          .borderRadius(12)
        }
      }
      .width('100%')
      .aspectRatio(0.72)

      AppText({ text: this.item.name, style: AppTextStyle.BODY_SMALL, maxLines: 1 })
      if (this.showUnreadTag && this.hasNewChapter()) {
        AppText({ text: this.item.latestChapterTitle, style: AppTextStyle.LABEL_SMALL, maxLines: 1 })
      } else {
        AppText({ text: this.item.durChapterTitle, style: AppTextStyle.LABEL_SMALL, maxLines: 1 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      this.onTap(this.item);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onLongPress(this.item);
    }))
    .accessibilityText(this.item.name)
  }
}

/** 列表项：左封面 + 右侧书名/作者/进度 */
@Component
export struct BookshelfListItem {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop item: BookUiItem = new BookUiItem();
  @Prop selected: boolean = false;
  @Prop editMode: boolean = false;
  @Prop locked: boolean = false;
  onTap: (item: BookUiItem) => void = () => {};
  onLongPress: (item: BookUiItem) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: 12 }) {
      if (this.editMode) {
        AppCheckbox({ checked: this.selected, onCheckedChange: () => {
          this.onTap(this.item);
        } })
      }
      BookCoverView({
        name: this.item.name,
        coverSource: this.item.coverUrl,
        coverWidth: 56,
        coverHeight: 78
      })
      Column({ space: 4 }) {
        AppText({ text: this.item.name, style: AppTextStyle.BODY_MEDIUM, maxLines: 1 })
        if (this.item.author.length > 0) {
          AppText({ text: this.item.author, style: AppTextStyle.LABEL_SMALL, maxLines: 1 })
        }
        AppText({ text: this.item.durChapterTitle, style: AppTextStyle.LABEL_SMALL, maxLines: 1 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onTap(this.item);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onLongPress(this.item);
    }))
    .accessibilityText(this.item.name)
  }
}
