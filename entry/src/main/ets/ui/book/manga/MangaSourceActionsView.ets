/**
 * 源操作弹层 —— 上游 ui/book/manga/MangaReaderSheets.kt:69 `MangaReaderSourceActionsSheet` 的
 * ArkUI 等价物（#353 PR2）。
 *
 * 上游该 sheet 的动作格子：自定义按钮 / 换源 / 刷新章节 / 登录 / 付费 / 编辑源 / 禁用源。
 * 本端只做其中两个（换源、刷新章节）——其余四个依赖书源登录 WebView、付费链路与书源编辑路由，
 * 属另卡范围（见 PORTING.md §5）。
 *
 * 视图组织（不照抄上游 ModalBottomSheet）：换源格子在**本 sheet 内**展开书源列表，
 * 点选某一源即按「书名 + 作者」精确找书并换源（canonical ChangeSourceUseCase.findCandidate →
 * MangaReaderActionRepository.changeSource）。
 */
import { HdsListItemCard, HdsListItemCardOptions } from '@kit.UIDesignKit';
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { MangaSourceChoice } from './MangaReaderContract';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';

@Component
export struct MangaSourceActionsView {
  @Prop theme: number = ReadTheme.LIGHT;
  @Prop sourceName: string = '';
  @Prop choices: MangaSourceChoice[] = [];
  @Prop loading: boolean = false;
  @Prop message: string = '';
  onRefreshChapter: () => void = () => {};
  onOpenPicker: () => void = () => {};
  onPickSource: (sourceUrl: string) => void = () => {};
  onClose: () => void = () => {};
  @State pickerOpen: boolean = false;

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  @Builder
  actionSquare(label: string, description: string, accessible: string, action: () => void) {
    Column() {
      Text(label)
        .fontSize(HosType.body1)
        .fontColor(this.colors().text)
      Text(description)
        .fontSize(HosType.caption)
        .fontColor(this.colors().subText)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10 })
    .borderRadius(HosRadius.lg)
    .backgroundColor(HosColors.surfaceContainerLow)
    .accessibilityText(accessible)
    .onClick(() => {
      action();
    })
  }

  /** 书源行 = 官方列表行原语（HDS 目前唯一的列表行组件，同 ui/common/TocSheet.ets 的列表行选型） */
  private sourceRowOptions(choice: MangaSourceChoice): HdsListItemCardOptions {
    const options: HdsListItemCardOptions = {
      textItem: {
        primaryText: { text: choice.sourceName },
        secondaryText: { text: ' ' }
      },
      cardHeight: HosSizes.rowMinHeight,
      cardBorderRadius: 0,
      cardBackgroundColor: Color.Transparent,
      onClick: () => {
        this.onPickSource(choice.sourceUrl);
      },
      accessibilityOptions: {
        accessibilityText: '换到书源 ' + choice.sourceName
      }
    };
    return options;
  }

  build() {
    Column() {
      Row() {
        Column() {
          Text('源操作')
            .fontSize(HosType.subtitle1)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.colors().text)
          Text('当前源 ' + (this.sourceName.length > 0 ? this.sourceName : '未知'))
            .fontSize(HosType.caption)
            .fontColor(this.colors().subText)
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text('关闭')
          .fontSize(HosType.body2)
          .fontColor(this.colors().accent)
          .padding(6)
          .accessibilityText('关闭源操作')
          .onClick(() => {
            this.onClose();
          })
      }
      .width('100%')
      .padding({ bottom: 10 })

      Row({ space: HosSpacing.sm }) {
        this.actionSquare('刷新章节', '重取当前章内容', '刷新当前章节', () => {
          this.onRefreshChapter();
        })
        this.actionSquare('换源', this.pickerOpen ? '收起书源列表' : '选择新书源', '换源', () => {
          this.pickerOpen = !this.pickerOpen;
          if (this.pickerOpen) {
            this.onOpenPicker();
          }
        })
      }
      .width('100%')

      if (this.message.length > 0) {
        Text(this.message)
          .width('100%')
          .fontSize(HosType.caption)
          .fontColor(this.colors().accent)
          .margin({ top: 8 })
      }

      if (this.pickerOpen) {
        Text('选择新书源（按书名 + 作者精确找书）')
          .width('100%')
          .fontSize(HosType.caption)
          .fontColor(this.colors().subText)
          .margin({ top: 10, bottom: 4 })
        if (this.loading) {
          Text('载入书源中…')
            .width('100%')
            .fontSize(HosType.body2)
            .fontColor(this.colors().subText)
        } else if (this.choices.length === 0) {
          Text('没有可用的其他书源')
            .width('100%')
            .fontSize(HosType.body2)
            .fontColor(this.colors().subText)
        } else {
          List() {
            ForEach(this.choices, (choice: MangaSourceChoice) => {
              ListItem() {
                HdsListItemCard(this.sourceRowOptions(choice))
              }
            }, (choice: MangaSourceChoice) => choice.sourceUrl)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .divider({ strokeWidth: 0.5, color: HosColors.separator })
        }
      } else {
        Blank()
      }
    }
    .width('100%')
    .height('56%')
    .padding({ left: 16, right: 16, top: 14 })
    .backgroundColor(this.colors().surface)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }
}
