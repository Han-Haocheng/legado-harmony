import { webview } from '@kit.ArkWeb';
import { HosColors, HosSpacing } from '../../theme/HosTokens';

/**
 * 订阅 Web 宿主（issue #183，2026-12-13 用户令②：订阅页主体 = ArkUI 标准 Web 组件，
 * 网页形态打开，与发现页的原生列表相区别）。
 *
 * 组成按官方默认（ArkWeb Web 组件 + webview.WebviewController，样式全部走组件默认值，
 * 不自造数值；进度条形态沿用仓内既有 WebViewRouteScreen 的细条约定，数值取 HosTokens）。
 * 页容器由 SubscribeScreen 负责：其自身已被壳 HdsNavDestination 容器托管，系统返回
 * 键语义交壳级返回闸门（MainNavBackGate，本组件不截返回）。
 * 数据面零改动：本组件不读库、不写状态。
 */
@Component
export struct RssWebView {
  /** 起始地址（宿主传入；空串则宿主不会进入本页） */
  @Prop url: string = '';

  @State progress: number = 0;

  private controller: webview.WebviewController = new webview.WebviewController();

  build() {
    Column() {
      if (this.progress > 0 && this.progress < 100) {
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(HosSpacing.xs)
          .color(HosColors.emphasize)
      }

      Web({ src: this.url, controller: this.controller })
        .width('100%')
        .layoutWeight(1)
        .onProgressChange((event: OnProgressChangeEvent): void => {
          if (event) {
            this.progress = event.newProgress;
          }
        })
        .onPageEnd((event: OnPageEndEvent): void => {
          if (event) {
            this.progress = 100;
          }
        })
        .onErrorReceive((event: OnErrorReceiveEvent): void => {
          // 只记日志不造错误页（错误表现交给 Web 组件自身默认行为）
          if (event && event.error) {
            console.info('RssWebView load error: ' + event.error.getErrorCode().toString()
              + ' ' + event.error.getErrorInfo());
          }
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
