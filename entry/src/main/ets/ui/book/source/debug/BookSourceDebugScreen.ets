/**
 * 书源调试。上游：ui/book/source/debug/BookSourceDebugScreen.kt（316 行）+ Contract + ViewModel
 *   + web/socket/BookSourceDebugWebSocket.kt。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 清空 / 开始-停止）   → 页内顶栏 Row
 *   FilterChip 目标（Search/Explore/Info/Toc/Content） → 分段文本按钮
 *   FilterChip 过滤（All/Messages/Sources/Errors）     → 分段文本按钮
 *   LazyColumn 调试日志条目                       → List + ListItem（当前为空态）
 *   ModalBottomSheet 条目详情                     → 不可用（无日志来源）
 *
 * 功能点清单：
 *   [x] 1. 展示调试目标书源 URL（宿主传入）
 *   [x] 2. 目标类型切换（搜索 / 发现 / 详情 / 目录 / 正文）
 *   [x] 3. 日志过滤切换（全部 / 消息 / 书源 / 错误）
 *   [x] 4. 日志列表空态与说明（不伪造条目）
 *   [x] 5. 清空日志（清本页缓冲）
 *   [x] 6. 返回宿主
 *   [ ] 7. 开始调试 / 停止调试：不可用 —— 上游靠 web/socket/BookSourceDebugWebSocket 起本地 WS 服务端，
 *          本端 web/socket 目录未移植（find web -name '*socket*' → 0），无调试事件来源
 *   [ ] 8. 日志条目点击查看详情（ShowEntry / DismissEntry）：不可用 —— 依赖 7
 *   [ ] 9. 示例请求（UseExample / ShowExample）：不可用 —— 示例数据由 ViewModel 从书源规则推导，未移植
 *   [ ] 10. 调试状态机（Loading/Idle/Running/Success/Failed/Cancelled）：不可用 —— 依赖 7
 *
 * 数据：无调试服务端可用，本页不伪造日志；按钮置灰并给出原因。
 */
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../../theme/HosTokens';

class DebugFilters {
  static readonly TARGETS: string[] = ['搜索', '发现', '详情', '目录', '正文'];
  static readonly FILTERS: string[] = ['全部', '消息', '书源', '错误'];
}

@Component
export struct BookSourceDebugScreen {
  @Prop sourceUrl: string = '';
  onBack: () => void = () => {};

  @State private targetIndex: number = 0;
  @State private filterIndex: number = 0;
  @State private logCount: number = 0;

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  @Builder
  chip(label: string, active: boolean, onTap: () => void) {
    Text(label)
      .fontSize(HosType.body3)
      .fontColor(active ? HosColors.onEmphasize : HosColors.textPrimary)
      .backgroundColor(active ? HosColors.emphasize : HosColors.componentNormal)
      .borderRadius(HosRadius.smallButton)
      .constraintSize({ minHeight: HosSizes.smallButton })
      .padding({ left: HosSpacing.md, right: HosSpacing.md })
      .margin({ right: HosSpacing.sm, top: HosSpacing.xs })
      .textAlign(TextAlign.Center)
      .onClick(() => {
        onTap();
      })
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
        Text('书源调试')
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
        Text(this.sourceUrl.length > 0 ? this.sourceUrl : '（未带书源 URL）')
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(DebugFilters.TARGETS, (label: string, index: number) => {
            this.chip(label, index === this.targetIndex, () => {
              this.targetIndex = index;
            })
          }, (label: string) => 'target-' + label)
        }
        .width('100%')
        .margin({ top: HosSpacing.md })

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(DebugFilters.FILTERS, (label: string, index: number) => {
            this.chip(label, index === this.filterIndex, () => {
              this.filterIndex = index;
            })
          }, (label: string) => 'filter-' + label)
        }
        .width('100%')
        .margin({ top: HosSpacing.xs })
      }
      .width('100%')
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm })
      .alignItems(HorizontalAlign.Start)

      Column() {
        Text('调试日志')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textPrimary)
          .width('100%')
        if (this.logCount === 0) {
          Text('暂无日志。')
            .fontSize(HosType.body3)
            .fontColor(HosColors.textSecondary)
            .margin({ top: HosSpacing.sm })
            .width('100%')
          Text('不可用：上游调试页由本地 WebSocket 服务端（web/socket/BookSourceDebugWebSocket.kt）推送'
            + '调试事件；该服务端在本端未移植，因此无法开始调试、也就没有日志可显示。'
            + '本页保留目标/过滤切换与清空，按钮置灰并写明原因，不伪造日志条目。')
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
            this.toast('不可用：调试 WebSocket 服务端未移植');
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
