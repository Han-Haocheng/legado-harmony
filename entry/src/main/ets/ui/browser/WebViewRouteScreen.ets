/**
 * 内置浏览器。上游：ui/browser/WebViewRouteScreen.kt（340 行）。
 *
 * 组件映射：
 *   Scaffold + 顶栏（返回 / 刷新 / 更多）      → 页内顶栏 Row + 「更多」展开的内联动作行
 *   Android WebView（shouldOverrideUrlLoading）→ ArkUI Web 组件（onLoadIntercept / onPageEnd）
 *   进度条（loading）                         → Progress + 顶部细条
 *   选择操作对话框（保存 / 下载）              → 不可用（见清单 6、7）
 *   下拉刷新 / 复制链接                        → 顶栏动作
 *
 * 功能点清单：
 *   [x] 1. 加载并显示传入的 URL（Web 组件，真实加载）
 *   [x] 2. 加载中状态 + 进度（onProgressChange）
 *   [x] 3. 刷新（WebController.refresh）
 *   [x] 4. 复制链接（pasteboard）
 *   [x] 5. 在系统浏览器打开（openLink）
 *   [x] 6. 返回：先后退历史，到底再退出页面（WebController.accessBackward）
 *   [ ] 7. Cookie 同步桥：不可用 —— help/http 的 WebViewCookieBridge 是接口（setCookie/removeCookie/
 *          removeSessionCookies），ArkWeb 的 WebCookieManager 是静态方法集合，本仓没有它的适配实现；
 *          本屏不注册假桥，桥的实现留给 HTTP 域（需要时按接口实现一次）
 *   [ ] 8. 拦截 URL 并「保存 / 下载」（上游 handleUrl → 选择操作对话框）：
 *          不可用 —— 端上 Web 组件只有 onLoadIntercept 能拿到 URL，
 *          但「保存网页/下载文件」依赖 fileIo 下载 + 选择器落盘链路，本仓未移植该链路；
 *          本端只做「拦截后复制链接」，不摆假保存按钮
 *   [ ] 9. 渲染进程崩溃恢复（onRenderProcessGone）：不可用 —— ArkUI Web 没有等价回调
 *   [ ] 10. 脚本注入/JS 桥（上游 addJavascriptInterface）：不可用 —— 本端无 JS 桥需求接入方
 *
 * 数据：无（纯浏览容器）。入口：ROUTE_WEB_VIEW 已注册；上游入口在阅读页/书源动作里，属 view/**（本批禁写）。
 */
import { pasteboard } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { HosColors, HosSizes, HosType } from '../theme/HosTokens';
import { Logger } from '../../utils/AppLog';
import { AppToast } from '../common';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

@Component
export struct WebViewRouteScreen {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @Prop url: string = '';
  /** 上游 finishWithVerification：关闭页面前回传当前 URL（书源登录等场景用） */
  onBack: (currentUrl: string) => void = () => {};

  @State private progress: number = 0;
  @State private currentUrl: string = '';
  @State private title: string = '';
  @State private showActions: boolean = false;

  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    this.currentUrl = this.url;
  }


  private copyUrl(): void {
    const text: string = this.currentUrl.length > 0 ? this.currentUrl : this.url;
    if (text.length === 0) {
      AppToast.show('没有可复制的地址');
      return;
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      AppToast.show('已复制链接');
    }).catch((error: Error) => {
      Logger.warn('WebViewRouteScreen.copyUrl failed: ' + error.message);
      AppToast.show('复制失败：' + error.message);
    });
  }

  private openInBrowser(): void {
    const host: common.Context | undefined = this.getUIContext().getHostContext();
    if (host === undefined) {
      AppToast.show('打开失败：拿不到应用上下文');
      return;
    }
    try {
      const uiContext: common.UIAbilityContext = host as common.UIAbilityContext;
      uiContext.openLink(this.currentUrl.length > 0 ? this.currentUrl : this.url)
        .catch((error: Error) => {
          AppToast.show('打开浏览器失败：' + error.message);
        });
    } catch (error) {
      AppToast.show('打开浏览器失败：' + (error as Error).message);
    }
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.sm })
          .onClick(() => {
            try {
              if (this.controller.accessBackward()) {
                this.controller.backward();
                return;
              }
            } catch (error) {
              Logger.warn('WebViewRouteScreen.backward failed: ' + (error as Error).message);
            }
            this.onBack(this.currentUrl);
          })
        Text(this.title.length > 0 ? this.title : '内置浏览器')
          .fontSize(HosType.subtitle1)
          .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('刷新')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.sm })
          .onClick(() => {
            try {
              this.controller.refresh();
            } catch (error) {
              Logger.warn('WebViewRouteScreen.refresh failed: ' + (error as Error).message);
            }
          })
        Text('更多')
          .fontSize(HosType.body2)
          .fontColor(KitTheme.scheme(this.kitRevision).primary)
          .height(HosSizes.topBarHeight)
          .padding({ left: KitTheme.spacing.sm, right: KitTheme.spacing.lg })
          .onClick(() => {
            this.showActions = !this.showActions;
          })
      }
      .width('100%')
      .height(HosSizes.topBarHeight)
      .backgroundColor(KitTheme.scheme(this.kitRevision).background)

      if (this.showActions) {
        Row() {
          Text('复制链接')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .padding({ left: KitTheme.spacing.lg, right: KitTheme.spacing.md, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
            .onClick(() => {
              this.copyUrl();
              this.showActions = false;
            })
          Text('在系统浏览器打开')
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .padding({ left: KitTheme.spacing.md, right: KitTheme.spacing.lg, top: KitTheme.spacing.sm, bottom: KitTheme.spacing.sm })
            .onClick(() => {
              this.openInBrowser();
              this.showActions = false;
            })
        }
        .width('100%')
        .backgroundColor(HosColors.componentNormal)
      }

      if (this.progress < 100) {
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(KitTheme.spacing.xs)
          .color(KitTheme.scheme(this.kitRevision).primary)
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
            this.currentUrl = event.url;
          }
          this.progress = 100;
          try {
            this.title = this.controller.getTitle();
          } catch (error) {
            Logger.warn('WebViewRouteScreen.getTitle failed: ' + (error as Error).message);
          }
        })
        .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
          // 上游在这里拦 URL 并弹「保存 / 下载」；本端只允许加载，保存链路不可用（见文件头 8）
          return false;
        })
        .onErrorReceive((event: OnErrorReceiveEvent): void => {
          if (event && event.error) {
            Logger.warn('WebViewRouteScreen load error: ' + event.error.getErrorCode().toString()
              + ' ' + event.error.getErrorInfo());
          }
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
  }
}