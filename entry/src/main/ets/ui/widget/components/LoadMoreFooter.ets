import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { a11yText } from '../WidgetText';

/**
 * 列表底部加载状态。上游：ui/widget/components/LoadMoreFooter.kt（324 行）
 *
 * 上游四种状态：加载中 / 出错（点开看完整错误并可复制）/ 没有更多 / 上拉加载；
 * autoLoad=true 时滚到底自动触发 onLoadMore。
 *
 * ArkTS 映射：
 *   - 「滚到底自动加载」用 onVisibleAreaChange([0,1]) 等价实现（组件进入可视区即触发）
 *   - 「点开看完整错误 + 复制」用系统对话框（getUIContext().showAlertDialog）+ 剪贴板：
 *     本组件通常嵌在列表底部，用页面级浮层会只盖住底部一条，系统对话框没有这个约束
 *   - autoLoad 为 true 时不渲染「上拉加载」提示行（与上游一致：autoLoad && 非加载态直接 return）
 *
 * 用法（放在列表最后一个 ListItem 里或列表下方）：
 *   LoadMoreFooter({
 *     isLoading: this.loading, errorMsg: this.error, isEnd: this.noMore,
 *     onRetry: () => { this.reload() }, onLoadMore: () => { this.loadMore() }
 *   })
 */
@Component
export struct LoadMoreFooter {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop isLoading: boolean = false;
  @Prop errorMsg: string = '';
  @Prop isEnd: boolean = false;
  @Prop autoLoad: boolean = true;
  /** 是否会触发自动加载；false 时只负责显示状态（不自动调 onLoadMore） */
  @Prop autoLoadEnabled: boolean = true;
  /** 以下文案全部由调用方传入（上游对应 R.string.*，资源抽取落地后接 $r('app.string.xxx')） */
  @Prop loadingText: ResourceStr = '';
  @Prop errorText: ResourceStr = '';
  @Prop retryText: ResourceStr = '';
  @Prop endText: ResourceStr = '';
  @Prop loadMoreText: ResourceStr = '';
  @Prop errorTitle: ResourceStr = '';
  @Prop closeText: ResourceStr = '';
  @Prop copyText: ResourceStr = '';
  @Prop copiedToast: ResourceStr = '';
  @Prop copyFailedToast: ResourceStr = '';
  onRetry: () => void = () => {};
  onLoadMore: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  aboutToAppear(): void {
    this.maybeAutoLoad();
  }

  private maybeAutoLoad(): void {
    if (!this.autoLoad || !this.autoLoadEnabled) {
      return;
    }
    if (this.isLoading || this.errorMsg.length > 0 || this.isEnd) {
      return;
    }
    this.onLoadMore();
  }

  /** 上游「点错误条 → 弹出完整错误，可复制」；这里用系统对话框，避免浮层被列表布局裁切 */
  private showFullError(): void {
    const params: AlertDialogParamWithButtons = {
      title: this.errorTitle,
      message: this.errorMsg,
      autoCancel: true,
      primaryButton: {
        value: this.closeText,
        action: () => {
        }
      },
      secondaryButton: {
        value: this.copyText,
        action: () => {
          this.copyError();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async copyError(): Promise<void> {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.errorMsg);
      await pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: this.copiedToast, duration: 2000 });
    } catch (err) {
      this.getUIContext().getPromptAction().showToast({ message: this.copyFailedToast, duration: 2000 });
    }
  }

  build() {
    Column() {
      if (this.autoLoad && !this.isLoading && this.errorMsg.length === 0 && !this.isEnd) {
        // 上游在这种状态下直接 return（不占位），这里用一个 1px 探针撑出可视区判定
        Row()
          .width('100%')
          .height(1)
      } else if (this.isLoading) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.colors().accent)
          Text(this.loadingText)
            .fontSize(WidgetTypography.bodySmall)
            .fontColor(this.colors().subText)
        }
        .width('100%')
        .constraintSize({ minHeight: 52 })
        .justifyContent(FlexAlign.Center)
      } else if (this.errorMsg.length > 0) {
        Row({ space: 8 }) {
          Text(this.errorText)
            .fontSize(WidgetTypography.bodySmall)
            .fontColor(this.colors().danger)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
          Text(this.retryText)
            .fontSize(WidgetTypography.labelMedium)
            .fontColor(this.colors().accent)
            .padding({ left: 8, right: 8 })
            .onClick(() => {
              this.onRetry();
            })
        }
        .width('100%')
        .constraintSize({ minHeight: 52 })
        .padding({ left: 16, right: 16 })
        .backgroundColor(this.colors().surfaceLow)
        .borderRadius(12)
        .margin({ left: 16, right: 16, bottom: 8 })
        .accessibilityText(a11yText(this.getUIContext(), this.errorText))
        .onClick(() => {
          this.showFullError();
        })
      } else if (this.isEnd) {
        Text(this.endText)
          .fontSize(WidgetTypography.bodySmall)
          .fontColor(this.colors().subText)
          .width('100%')
          .height(48)
          .textAlign(TextAlign.Center)
      } else {
        Row({ space: 6 }) {
          Text(this.loadMoreText)
            .fontSize(WidgetTypography.bodySmall)
            .fontColor(this.colors().accent)
        }
        .width('100%')
        .height(48)
        .justifyContent(FlexAlign.Center)
        .accessibilityText(a11yText(this.getUIContext(), this.loadMoreText))
        .onClick(() => {
          this.onLoadMore();
        })
      }
    }
    .width('100%')
    .onVisibleAreaChange([0.0, 1.0], (isVisible: boolean, ratio: number) => {
      if (isVisible && ratio > 0) {
        this.maybeAutoLoad();
      }
    })
  }
}
