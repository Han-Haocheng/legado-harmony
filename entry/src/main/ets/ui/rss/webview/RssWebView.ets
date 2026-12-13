import { webview } from '@kit.ArkWeb';
import { HosColors } from '../../theme/HosTokens';

/**
 * Web 返回钩子（宿主 ↔ 宿主内 Web 的返回语义通道）：
 * 宿主（SubscribeScreen）创建并传入；RssWebView 挂载时注册 consumeBack，
 * 卸载时注销。宿主返回键先问它——历史可后退先退（吞掉本次返回），
 * 历史到底（未注册 = 空实现）由宿主自己处理。避免用 ESObject/子组件实例引用。
 */
export class RssWebBack {
  /** 返回 true = 本次返回已被 Web 历史消费；false/未注册 = 交还宿主 */
  consume: (() => boolean) | null = null;
}

/**
 * 订阅 Web 宿主（issue #183，2026-12-13 用户令②：订阅页主体 = ArkUI 标准 Web 组件，
 * 网页形态打开，与发现页的原生列表相区别）。
 *
 * 组成按官方默认（ArkWeb Web 组件 + webview.WebviewController，样式全部走组件默认值，
 * 不自造数值；进度条形态沿用仓内既有 WebViewRouteScreen 的细条约定，数值取 HosTokens）。
 * 页容器由 SubscribeScreen 负责：其自身已被壳 HdsNavDestination 容器托管（页栈内
 * Stack 切换，返回语义经 RssWebBack 钩子在宿主层实现）。
 * 数据面零改动：本组件不读库、不写状态。
 */
@Component
export struct RssWebView {
  /** 起始地址（宿主传入；空串则宿主不会进入本页） */
  @Prop url: string = '';
  /** 返回钩子（宿主创建传入；aboutToAppear 注册 consume，aboutToDisappear 注销） */
  backHook: RssWebBack = new RssWebBack();

  @State progress: number = 0;

  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    this.backHook.consume = (): boolean => {
      try {
        if (this.controller.accessBackward()) {
          this.controller.backward();
          return true;
        }
      } catch (err) {
        // 未 attach 时访问控制器会抛错，等价「无历史」
      }
      return false;
    };
  }

  aboutToDisappear(): void {
    this.backHook.consume = null;
  }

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
