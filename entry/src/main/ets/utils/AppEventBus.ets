import { Logger } from './AppLog';

/**
 * AppEventBus —— 上游 EventBus（LiveEventBus / FlowEventBus）的 ArkTS 等价物。
 *
 * 上游对照（pin 2e2c63c3）：
 *   - 事件常量 app/src/main/java/io/legado/app/constant/EventBus.kt（37 个常量，实际投递 29 类：postEvent 27 类/76 次 + FlowEventBus.post 3 类/5 次）
 *   - 投递 app/src/main/java/io/legado/app/utils/EventBusExtensions.kt:16 `inline fun postEvent(tag, event)`
 *   - 备用投递 app/src/main/java/io/legado/app/utils/eventBus/FlowEventBus.kt:28 `FlowEventBus.post`
 *
 * ## 最小事件集（本仓只收上游实际用到的 1 类，不预铺 27 类）
 *
 * 接线前全仓只有 1 处 postEvent TODO（2 行注释，均在 MangaReaderActionRepository.changeSource；接线后该 TODO 已清零），
 * 其余上游事件在本仓没有 postEvent 站点，已有/另有通道：
 *   - SOURCE_CHANGED（string bookUrl）        -> 本文件，changeSource 末尾投递（唯一事件）
 *   - AUDIO_* / ALOUD_STATE / READ_ALOUD_PLAY -> 朗读侧 BaseReadAloudService 的
 *                                                ReadAloudProgressListener / ReadAloudStatusListener
 *   - UP_BOOKSHELF / BOOKSHELF_REFRESH        -> MainNavigator.requestShelfRefresh() 的 AppStorage
 *                                                'shelfRefreshTick'（书架 BookshelfRouteScreen 监听）
 *   - LOCAL_NETWORK_PERMISSION_REQUIRED       -> LocalNetworkBlockedNotifier.consumePermissionRequest()
 * 新增事件时按文件末尾「新增一类事件」三步走，不要改本类结构。
 *
 * ## 与上游的形态差异（平台替身，不假装是上游语义）
 *
 * | 项 | 上游 | 本端 | 原因 |
 * |---|---|---|---|
 * | 线程 | LiveEventBus 走 LiveData.postValue -> 主线程异步；FlowEventBus 走 Main.immediate 协程 | 同步直接投递：post 返回时订阅者已全部执行完 | ArkTS 单线程 UI，没有 LiveData/协程生命周期；订阅者约定不许长时间阻塞 |
 * | 生命周期 | observe(owner) 随 Activity/Fragment 自动解绑（observeEvent/observeEventSticky） | 显式 subscribe 返回退订函数；页面在 aboutToDisappear 退订 | 鸿蒙 ArkUI 无 owner 概念，沿用本仓既有 listener 模式 |
 * | 类型 | LiveEventBus.get<T>(tag) 靠 reified 泛型，tag 与 payload 由调用方自律 | 每类事件一个 payload 类 + 联合 AppEventPayload；post 用 event.type 路由 | ArkTS 无结构类型，类身份（instanceof）是唯一可靠的收窄依据 |
 * | sticky | observeEventSticky 补发最近一次值 | 不提供 sticky | 本仓唯一事件（换源）是「发生即通知」，无状态可补发 |
 *
 * ## 分发语义（对拍判据，脚本 .tmp-work/event-bus/oracle.mjs）
 *
 *   1. 同类型订阅者按注册顺序同步调用；post 返回 == 本轮全部（未被退订的）订阅者都执行完。
 *   2. post 开始时对订阅表做快照：post 期间新增的订阅者不收到本次事件，下一次 post 才收到。
 *   3. 退订立即生效：即使该订阅者已在本轮快照里，被退订后也不会再被调用。
 *   4. 订阅者抛错被隔离：记录日志后继续调用后续订阅者；post 不向调用方抛错；抛错的订阅者保留（下次仍会调用）。
 *   5. 嵌套 post 深度优先：订阅者内部 post 的事件先执行完内层，再继续外层。
 *
 * 已知边界：订阅回调里同步抛出的错误会被吞掉（只进 hilog），如果订阅者需要可观测的失败信号，
 * 自行 try/catch 并上报，不要依赖本类。
 */

/** 事件类型标识。值与上游 constant/EventBus.kt 的常量值逐字一致，便于日志与上游对照。 */
export type AppEventType = 'sourceChanged';

/** 上游 constant/EventBus.kt:27 `const val SOURCE_CHANGED = "sourceChanged"` */
export const APP_EVENT_SOURCE_CHANGED: AppEventType = 'sourceChanged';

/** 换源完成（上游 changeSource 末尾 `postEvent(EventBus.SOURCE_CHANGED, book.bookUrl)`）：payload 是书 URL。 */
export class SourceChangedEvent {
  readonly type: AppEventType;
  readonly bookUrl: string;

  constructor(bookUrl: string) {
    this.type = APP_EVENT_SOURCE_CHANGED;
    this.bookUrl = bookUrl;
  }
}

/** 全量事件 payload 联合：新增事件时把新类加进来（见文件末尾三步）。 */
export type AppEventPayload = SourceChangedEvent;

/** 订阅回调。当前只有一个事件，参数就是 SourceChangedEvent；出现第二个事件后按 event.type 收窄。 */
export type AppEventListener = (event: AppEventPayload) => void;

/**
 * 一次订阅的登记项。
 * 退订按对象身份从订阅表移除，因此同一个函数重复订阅会得到两条独立登记、可分别退订；
 * active 标记让「投递过程中的退订」对已拍下的快照同样生效。
 */
class AppEventBinding {
  readonly listener: AppEventListener;
  active: boolean = true;

  constructor(listener: AppEventListener) {
    this.listener = listener;
  }
}

export class AppEventBus {
  private static bindings: Map<AppEventType, AppEventBinding[]> = new Map<AppEventType, AppEventBinding[]>();

  /**
   * 订阅一类事件，返回退订函数（幂等：重复调用只退订一次）。
   * 用法：`const off = AppEventBus.subscribe(APP_EVENT_SOURCE_CHANGED, (e: AppEventPayload) => {...})`。
   */
  static subscribe(type: AppEventType, listener: AppEventListener): () => void {
    const list: AppEventBinding[] = AppEventBus.listFor(type);
    const binding: AppEventBinding = new AppEventBinding(listener);
    list.push(binding);
    return (): void => {
      AppEventBus.unsubscribe(type, binding);
    };
  }

  /** 同步投递一类事件；返回时本轮应通知的订阅者都已执行完。 */
  static post(event: AppEventPayload): void {
    const list: AppEventBinding[] | undefined = AppEventBus.bindings.get(event.type);
    if (list === undefined) {
      return;
    }
    // 快照：post 期间新增的订阅者不收到本次事件
    const snapshot: AppEventBinding[] = list.slice();
    for (let i = 0; i < snapshot.length; i++) {
      const binding: AppEventBinding = snapshot[i];
      // 退订立即生效：本轮快照里已被退订的订阅者不再调用
      if (!binding.active) {
        continue;
      }
      try {
        binding.listener(event);
      } catch (err) {
        const reason: string = err instanceof Error ? err.message : String(err);
        AppEventBus.reportListenerError(event.type, i, reason);
      }
    }
  }

  /** 清空全部订阅（宿主退出/测试隔离用；与上游进程结束等价）。 */
  static clear(): void {
    AppEventBus.bindings.forEach((list: AppEventBinding[]): void => {
      for (let i = 0; i < list.length; i++) {
        list[i].active = false;
      }
    });
    AppEventBus.bindings.clear();
  }

  private static listFor(type: AppEventType): AppEventBinding[] {
    const existing: AppEventBinding[] | undefined = AppEventBus.bindings.get(type);
    if (existing !== undefined) {
      return existing;
    }
    const created: AppEventBinding[] = [];
    AppEventBus.bindings.set(type, created);
    return created;
  }

  private static unsubscribe(type: AppEventType, binding: AppEventBinding): void {
    binding.active = false;
    const list: AppEventBinding[] | undefined = AppEventBus.bindings.get(type);
    if (list === undefined) {
      return;
    }
    const index: number = list.indexOf(binding);
    if (index >= 0) {
      list.splice(index, 1);
    }
    if (list.length === 0) {
      AppEventBus.bindings.delete(type);
    }
  }

  /** 单个订阅者异常隔离：只记日志，不向 post 调用方抛出，也不自动退订。 */
  private static reportListenerError(type: AppEventType, index: number, reason: string): void {
    Logger.error(`AppEventBus: listener #${index} for "${type}" threw: ${reason}`);
  }
}

/*
 * 新增一类事件（也不要重构本类）：
 *   1) 在 AppEventType 里加字面量，并加对应的 `APP_EVENT_<NAME>` 常量（值与上游 EventBus.kt 一致）；
 *   2) 加一个 payload 类（readonly type + readonly 字段 + 构造赋值）；
 *   3) 把该类并进 `AppEventPayload` 联合；订阅方用 `event.type === ...` / `instanceof` 收窄。
 */
