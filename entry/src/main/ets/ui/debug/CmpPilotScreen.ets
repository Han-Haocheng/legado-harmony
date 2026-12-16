// DEBUG-ONLY: 正式版应移除（CMP 试点页）
// 目的：只验证「CPF-KMP-CMP 的 Compose 组件能否在本工程 / API26 设备上渲染」，
// 不做任何业务逻辑。Compose 内容来自 harmony/cmp 的 shared 模块（@Composable PilotContent）。
import { ArkUIViewController, Compose } from '@cpf-kmp-cmp/compose';
import { hilog } from '@kit.PerformanceAnalysisKit';
import nativeApi from 'libentry.so';

const DOMAIN: number = 0x0000;
const TAG: string = 'CmpPilot';

@Component
export struct CmpPilotScreen {
  onBack: () => void = () => {};
  @State private message: string = '正在创建 CMP 控制器…';
  private controller: ArkUIViewController | undefined = undefined;

  aboutToAppear(): void {
    try {
      this.controller = nativeApi.MainArkUIViewController();
      hilog.info(DOMAIN, TAG, 'controller created: %{public}s', this.controller ? 'yes' : 'null');
      if (!this.controller) {
        this.message = 'MainArkUIViewController 返回 null';
      }
    } catch (e) {
      const err = e as Error;
      const detail: string = err !== undefined && err !== null && err.message !== undefined
        ? err.message
        : String(e);
      const apiType: string = typeof nativeApi.MainArkUIViewController;
      hilog.error(DOMAIN, TAG, 'controller failed: %{public}s | apiType=%{public}s', detail, apiType);
      this.message = '创建控制器异常：' + detail + ' | apiType=' + apiType;
    }
  }

  onPageShow(): void {
    this.controller?.onPageShow();
  }

  /**
   * #54 B 桶收口：SDK 公开面 `ArkUIViewController`（libcompose_arkui_utils/Index.d.ts:18-42）无
   * release/dispose/close 成员；销毁类钩子只在其 Internal 扩展接口（同文件 :44-134），
   * 不在工厂返回类型（libentry/Index.d.ts:3）上 → 收口 = onPageHide。
   * 登记见 ui/debug/PORTING.md。
   */
  onPageHide(): void {
    this.controller?.onPageHide();
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .onClick(() => {
            this.onBack();
          })
        Text('CMP 试点').fontSize(16).margin({ left: 12 });
      }
      .width('100%')
      .height(48)
      .padding({ left: 12, right: 12 })

      if (this.controller) {
        Compose({
          controller: this.controller,
          libraryName: 'entry',
          onBackPressed: () => this.controller?.onBackPress() ?? false
        })
          .width('100%')
          .layoutWeight(1)
      } else {
        Text(this.message).fontSize(14).margin(24);
      }
    }
    .width('100%')
    .height('100%')
  }
}
