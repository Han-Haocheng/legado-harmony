/**
 * RSS 源调试。上游：ui/rss/source/debug/RssSourceDebugScreen.kt（193 行）+ Contract + ViewModel
 *   + web/socket/RssSourceDebugWebSocket.kt。
 *
 * 组件映射：
 *   顶栏（返回 / 清空 / 开始-停止）      → 页内顶栏 Row
 *   源 URL 摘要                          → Text
 *   调试日志列表                         → List（空白态，不伪造）
 *
 * 功能点清单：
 *   [x] 1. 展示调试目标 RSS 源 URL
 *   [x] 2. 日志列表空态与说明
 *   [x] 3. 清空日志（本页缓冲）
 *   [x] 4. 返回宿主
 *   [ ] 5. 开始 / 停止调试：不可用 —— web/socket/RssSourceDebugWebSocket.kt 未移植，无调试事件来源
 *   [ ] 6. 日志条目详情 / 过滤：不可用 —— 依赖 5
 *   [ ] 7. 调试状态机：不可用 —— 依赖 5
 *
 * 数据：无服务端可用，按钮置灰并写明原因。
 */
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../../theme/HosTokens';

@Component
export struct RssSourceDebugScreen {
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  @State private logCount: number = 0;

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .height(HosSizes.topBarHeight)
          .padding({ left: HosSpacing.lg, right: HosSpacing.sm })
          .onClick(() => {
            this.onBack();
          })
        Text('RSS 源调试')
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('清空')
          .fontSize(HosType.body2)
          .fontColor(HosColors.emphasize)
          .height(HosSizes.topBarHeight)
          .padding({ left: HosSpacing.sm, right: HosSpacing.lg })
          .onClick(() => {
            this.logCount = 0;
            this.toast('已清空本页日志');
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(HosColors.background)

      Column() {
        Text(this.sourceUrl.length > 0 ? this.sourceUrl : '（未带 RSS 源 URL）')
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text('调试日志')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textPrimary)
          .width('100%')
          .margin({ top: HosSpacing.lg })
        if (this.logCount === 0) {
          Text('暂无日志。')
            .fontSize(HosType.body3)
            .fontColor(HosColors.textSecondary)
            .margin({ top: HosSpacing.sm })
            .width('100%')
          Text('不可用：上游由本地 WebSocket 服务端（web/socket/RssSourceDebugWebSocket.kt）推送调试事件；'
            + '该服务端未移植，本页无法开始调试，保留清空与返回，不伪造日志。')
            .fontSize(HosType.body3)
            .fontColor(HosColors.textSecondary)
            .margin({ top: HosSpacing.sm })
            .width('100%')
        }
      }
      .width('100%')
      .padding(HosSpacing.lg)
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row() {
        Text('开始调试')
          .fontSize(HosType.body2)
          .fontColor(HosColors.textTertiary)
          .height(HosSizes.mediumButton)
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
          .backgroundColor(HosColors.componentNormal)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.toast('不可用：RSS 调试 WebSocket 服务端未移植');
          })
        Text('停止')
          .fontSize(HosType.body2)
          .fontColor(HosColors.textTertiary)
          .height(HosSizes.mediumButton)
          .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
          .margin({ left: HosSpacing.sm })
          .backgroundColor(HosColors.componentNormal)
          .borderRadius(HosRadius.button)
          .onClick(() => {
            this.toast('不可用：尚未开始调试');
          })
      }
      .width('100%')
      .padding(HosSpacing.md)
      .border({ width: { top: 1 }, color: HosColors.separator })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
