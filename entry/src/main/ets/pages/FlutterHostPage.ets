import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { FlutterPage } from '@ohos/flutter_ohos';
import { AppConfigBootstrap } from '../entryability/AppConfigBootstrap';
import { AppModule } from '../di/AppModule';
import { BusBootState } from '../bridge/BusBootState';

const DOMAIN: number = 0x0000;
const TAG: string = 'FlutterHostPage';

/** FlutterAbility.onWindowStageCreate 写入的共享 LocalStorage（官方样例口径） */
let hostStorage: LocalStorage = LocalStorage.getShared();

/**
 * FlutterHostPage —— 单 FlutterPage 容器（issue #511 B0）。
 *
 * 1. 只挂一个 FlutterPage（viewId 来自 FlutterAbility 的共享 LocalStorage）：PoC 已实证
 *    「单 engine 单 viewId」——同 viewId 挂两次会一渲染一黑屏，本容器固定单实例。
 * 2. 读数句柄（ReaderChrome 式层叠）：句柄叠在 FlutterPage 之上显示 bus boot 相位与 viewId，
 *    给点检与 uitest 一个稳定的数据化句柄（id=flutterHostReadout）。
 * 3. boot 门：AppConfigBootstrap.ready + AppModule.init 完成后才 BusBootState.markReady()；
 *    Flutter 侧 app.bootstrap.status != ready 之前禁调其它能力。
 *
 * 位置：pages/ 而不是 ui/ —— 顶层 @Entry 页由 main_pages.json 装载，不是被 import 的组件；
 * 放 ui/ 会被 check-no-dup 的 orphanUiFiles 判为新增孤儿（AGENTS.md §5.1）。
 */
@Entry(hostStorage)
@Component
struct FlutterHostPage {
  @LocalStorageLink('viewId') viewId: string = '';
  @State bootPhase: string = 'booting';
  @State detail: string = '';

  aboutToAppear(): void {
    const host: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    AppConfigBootstrap.ready(host)
      .then((): Promise<void> => AppModule.init(host))
      .then((): void => {
        // 卡 A（issue #773）：投递 AppModule.init 之前排队的缓存书通知动作
        AppModule.cacheBookServiceHost.drainPending();
        BusBootState.markReady();
        this.bootPhase = 'ready';
        this.detail = 'bus ready';
        hilog.info(DOMAIN, TAG, 'boot ready, viewId=%{public}s', this.viewId);
      })
      .catch((error: Object): void => {
        const reason: string = error instanceof Error ? error.message : String(error);
        BusBootState.markFailed(reason);
        this.bootPhase = 'failed';
        this.detail = reason;
        hilog.error(DOMAIN, TAG, 'boot failed: %{public}s', reason);
      });
  }

  build() {
    Column() {
      Row() {
        Text('bus=' + this.bootPhase + ' viewId=' + this.viewId + ' ' + this.detail)
          .fontSize(11)
          .fontColor('#888888')
          .padding(4)
      }
      .width('100%')
      .id('flutterHostReadout')

      FlutterPage({ viewId: this.viewId })
        .width('100%')
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }
}
