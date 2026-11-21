import { common } from '@kit.AbilityKit';
import { WebService, WebServiceStatus } from '../../../service/WebService';
import { Logger } from '../../../utils/AppLog';

/**
 * 「我的」页状态。上游：ui/main/my/MyViewModel.kt 的 MyUiState
 */
export class MyUiState {
  isWebServiceRun: boolean = false;
  webServiceAddress: string = '';

  copyOf(): MyUiState {
    const next: MyUiState = new MyUiState();
    next.isWebServiceRun = this.isWebServiceRun;
    next.webServiceAddress = this.webServiceAddress;
    return next;
  }
}

/**
 * 「我的」页里的可点击动作。上游：MyViewModel.kt 里的 sealed class PrefClickEvent。
 * Kotlin 的每个 object / data class 对应一个 PrefClickKind。
 */
export enum PrefClickKind {
  OPEN_URL = 0,
  COPY_URL = 1,
  START_ACTIVITY = 2,
  OPEN_READ_RECORD = 3,
  OPEN_BOOK_CACHE_MANAGE = 4,
  OPEN_BOOK_SOURCE_MANAGE = 5,
  OPEN_REPLACE_RULES = 6,
  OPEN_HIGHLIGHT_TAG_RULE = 7,
  OPEN_TXT_TOC_RULE = 8,
  OPEN_DICT_RULE = 9,
  OPEN_ALL_BOOKMARK = 10,
  OPEN_ABOUT = 11,
  TOGGLE_WEB_SERVICE = 12,
  EXIT_APP = 13,
  /** 鸿蒙独有：组件库自检页（开发调试，正式版应移除） */
  OPEN_DEBUG_WIDGET_GALLERY = 14
}

export class PrefClickEvent {
  kind: PrefClickKind = PrefClickKind.OPEN_URL;
  url: string = '';
  /** 上游 StartActivity(destination: Class<*>) 的类名（鸿蒙侧没有 Activity） */
  destinationTag: string = '';

  static simple(kind: PrefClickKind): PrefClickEvent {
    const event: PrefClickEvent = new PrefClickEvent();
    event.kind = kind;
    return event;
  }

  static openUrl(url: string): PrefClickEvent {
    const event: PrefClickEvent = new PrefClickEvent();
    event.kind = PrefClickKind.OPEN_URL;
    event.url = url;
    return event;
  }

  static copyUrl(url: string): PrefClickEvent {
    const event: PrefClickEvent = new PrefClickEvent();
    event.kind = PrefClickKind.COPY_URL;
    event.url = url;
    return event;
  }

  static startActivity(destinationTag: string): PrefClickEvent {
    const event: PrefClickEvent = new PrefClickEvent();
    event.kind = PrefClickKind.START_ACTIVITY;
    event.destinationTag = destinationTag;
    return event;
  }
}

/** 上游 MyIntent */
export enum MyIntentKind {
  TOGGLE_WEB_SERVICE = 0,
  START_WEB_SERVICE = 1
}

/**
 * 「我的」页 ViewModel。上游：my/MyViewModel.kt
 *
 * 上游用 MutableStateFlow + MyEffect(RequestLocalNetworkPermission)；ArkTS 侧没有
 * Flow，界面每次动作后读 snapshot() 重新赋给 @State，效果一致。
 * 本地网络权限申请（Android 15 的 ACCESS_LOCAL_NETWORK）在鸿蒙侧没有对应权限，
 * 因此 MyEffect.RequestLocalNetworkPermission 这条不移植。
 */
export class MyViewModel {
  private state: MyUiState = new MyUiState();

  /** 同步一次真实状态：页面每次显示都要做，服务可能上次已开 */
  async refresh(): Promise<void> {
    const status: WebServiceStatus = await WebService.status();
    this.state.isWebServiceRun = status.running;
    this.state.webServiceAddress = status.address;
  }

  /**
   * 上游 onIntent(ToggleWebService)。开/关都打日志并 toast 结果，
   * 返回要提示给用户的文案（空串表示不提示）。
   */
  async toggleWebService(context: common.UIAbilityContext | undefined): Promise<string> {
    try {
      if (this.state.isWebServiceRun) {
        const status: WebServiceStatus = await WebService.stop();
        this.state.isWebServiceRun = status.running;
        this.state.webServiceAddress = status.address;
        return 'Web 服务已停止';
      }
      if (context === undefined) {
        return '未获取到应用上下文';
      }
      const status: WebServiceStatus = await WebService.start(context);
      this.state.isWebServiceRun = status.running;
      this.state.webServiceAddress = status.address;
      if (status.running) {
        return 'Web 服务已启动';
      }
      return status.message;
    } catch (err) {
      Logger.error('toggleWebService failed: ' + JSON.stringify(err));
      return '操作失败';
    }
  }

  /**
   * 按目标状态设置 Web 服务（幂等）。
   *
   * 为什么不用 toggle：ArkUI 的 Toggle 在 isOn 被**程序化改变**时也会触发 onChange，
   * 而 toggle 语义（"当前是开就关"）会在这种回调里把状态翻回去，形成
   * start→stop→start 的紧循环（真机实测每 17ms 一轮，服务完全不可用）。
   * 所以这里必须按传入的目标值设置，不读当前状态做翻转。
   */
  async setWebService(context: common.UIAbilityContext | undefined, run: boolean): Promise<string> {
    try {
      if (!run) {
        const stopped: WebServiceStatus = await WebService.stop();
        this.state.isWebServiceRun = stopped.running;
        this.state.webServiceAddress = stopped.address;
        return 'Web 服务已停止';
      }
      if (this.state.isWebServiceRun) {
        return '';   // 已经是开，不重复启动
      }
      if (context === undefined) {
        return '未获取到应用上下文';
      }
      const started: WebServiceStatus = await WebService.start(context);
      this.state.isWebServiceRun = started.running;
      this.state.webServiceAddress = started.address;
      return started.running ? 'Web 服务已启动' : started.message;
    } catch (err) {
      Logger.error('setWebService failed: ' + JSON.stringify(err));
      return '操作失败';
    }
  }

  /** 上游 onIntent(StartWebService)：权限授予后直接启动，不再走开/关判断 */
  async startWebService(context: common.UIAbilityContext | undefined): Promise<string> {
    try {
      if (context === undefined) {
        return '未获取到应用上下文';
      }
      const status: WebServiceStatus = await WebService.start(context);
      this.state.isWebServiceRun = status.running;
      this.state.webServiceAddress = status.address;
      return status.running ? 'Web 服务已启动' : status.message;
    } catch (err) {
      Logger.error('startWebService failed: ' + JSON.stringify(err));
      return '操作失败';
    }
  }

  snapshot(): MyUiState {
    return this.state.copyOf();
  }
}
