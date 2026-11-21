import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';

/**
 * 进度指示器。上游：ui/widget/components/progressIndicator/ 三个组件
 *   AppCircularProgressIndicator.kt（28 个页面引用）
 *   AppLinearProgressIndicator.kt
 *   AppContainedLoadingIndicator.kt
 *
 * progress 传 -1 表示不确定进度（转圈），0..1 表示确定进度。
 */

/**
 * 一行用法：
 *   AppCircularProgressIndicator({ progress: -1 })          // 不确定进度
 *   AppCircularProgressIndicator({ progress: 0.4 })         // 40%
 *   AppLinearProgressIndicator({ progress: 0.6 })
 *   AppContainedLoadingIndicator({ text: '加载中…' })
 */
@Component
export struct AppCircularProgressIndicator {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** -1 = 不确定进度 */
  @Prop progress: number = -1;
  @Prop indicatorSize: number = 32;
  @Prop strokeWidth: number = 4;

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    if (this.progress < 0) {
      LoadingProgress()
        .width(this.indicatorSize)
        .height(this.indicatorSize)
        .color(this.colors().accent)
    } else {
      Progress({ value: this.progress * 100, total: 100, type: ProgressType.Ring })
        .width(this.indicatorSize)
        .height(this.indicatorSize)
        .color(this.colors().accent)
        .style({ strokeWidth: this.strokeWidth })
    }
  }
}

@Component
export struct AppLinearProgressIndicator {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop progress: number = -1;

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Progress({ value: this.progress < 0 ? 0 : this.progress * 100, total: 100, type: ProgressType.Linear })
      .width('100%')
      .height(4)
      .color(this.colors().accent)
  }
}

/** 上游 AppContainedLoadingIndicator：带文字的小加载块（覆盖层里的「处理中…」） */
@Component
export struct AppContainedLoadingIndicator {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '加载中…';

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column({ space: 8 }) {
      LoadingProgress()
        .width(28)
        .height(28)
        .color(this.colors().accent)
      Text(this.text)
        .fontSize(WidgetTypography.bodySmall)
        .fontColor(this.colors().subText)
    }
    .padding(16)
    .borderRadius(12)
    .backgroundColor(this.colors().surface)
    .alignItems(HorizontalAlign.Center)
  }
}
