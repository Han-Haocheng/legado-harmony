import { BookSource } from '../../data/entities/BookSource';
import { ExploreKind } from '../../data/entities/rule/ExploreKind';

/**
 * 上游 domain/usecase/ExploreKindUiUseCase.kt（131 行）的 1:1 落地。
 *
 * 分两半：viewName 解析（字面量直取，否则在书源 JS 里 evalUiJs 求值，异常返回 'err'）与
 * action 执行（SourceLoginJsExtensions 注入 java/infoMap 后 evalJS，异常只记日志）。
 *
 * TODO(接入)：
 *  1. 上游 InfoMap、SourceLoginJsExtensions、runScriptWithContext（Rhino）、BaseSource.evalJS、
 *     AppCompatActivity 在产品树都没有 → 收成端口：ExploreJsPort / ExploreLoginActivity；
 *  2. 书源缓存是 ConcurrentHashMap，这里用 Map<string, BookSource|null>（单线程 UI 调用足够，
 *     多线程并发时要换并发结构）；
 *  3. 上游 executeAction 有两个重载（带/不带 infoMap）：ArkTS 无重载，第二个改名 executeActionWithInfoMap。
 */
export interface ExploreInfoMap {
  put(key: string, value: string): void;
}

/** 上游 ui/login/SourceLoginJsExtensions：JS 里拿到的 java 桥 */
export class SourceLoginJsExtensions {
  readonly source: BookSource;
  readonly onReUiView: (deltaUp: boolean) => void;

  constructor(source: BookSource, onReUiView: (deltaUp: boolean) => void) {
    this.source = source;
    this.onReUiView = onReUiView;
  }

  /** 上游 Callback.upUiData：当前实现是空操作 */
  upUiData(data: Map<string, object> | null): void {
  }

  /** 上游 Callback.reUiView */
  reUiView(deltaUp: boolean): void {
    this.onReUiView(deltaUp);
  }
}

export interface ExploreJsPort {
  /** 上游 `source.evalJS(js) { put(...) }`；infoMap/java 都是 JS 作用域里的注入值 */
  evalJs(source: BookSource, js: string, infoMap: ExploreInfoMap | null,
    java: SourceLoginJsExtensions | null): Promise<string | null>;
}

export interface ExploreSourceDaoPort {
  getBookSource(sourceUrl: string): Promise<BookSource | null>;
}

export interface ExploreInfoMapPort {
  getExploreInfoMap(sourceUrl: string): ExploreInfoMap | null;
}

export class ExploreKindUiUseCase {
  private readonly bookSourceDao: ExploreSourceDaoPort;
  private readonly js: ExploreJsPort;
  private readonly infoMaps: ExploreInfoMapPort;
  private readonly sourceCache: Map<string, BookSource | null> = new Map<string, BookSource | null>();

  constructor(bookSourceDao: ExploreSourceDaoPort, js: ExploreJsPort, infoMaps: ExploreInfoMapPort) {
    this.bookSourceDao = bookSourceDao;
    this.js = js;
    this.infoMaps = infoMaps;
  }

  async warmUp(sourceUrl: string | null): Promise<void> {
    if (sourceUrl !== null && sourceUrl.trim().length > 0) {
      await this.getOrLoadBookSource(sourceUrl);
    }
  }

  async resolveDisplayName(kind: ExploreKind, sourceUrl: string | null,
    infoMap: ExploreInfoMap | null): Promise<string> {
    const viewName: string | null = kind.viewName;
    if (viewName === null || viewName.trim().length === 0) {
      return kind.title;
    }
    const literal: string | null = ExploreKindUiUseCase.parseLiteralViewName(viewName);
    if (literal !== null) {
      return literal;
    }
    if (sourceUrl === null || infoMap === null) {
      return kind.title;
    }
    try {
      const evaluated: string | null = await this.evalUiJs(viewName, sourceUrl, infoMap);
      return (evaluated === null || evaluated.length === 0) ? 'null' : evaluated;
    } catch (err) {
      return 'err';
    }
  }

  /** 上游 `executeAction(action, title, sourceUrl, activity, onRefreshKinds)`（自动取 infoMap） */
  async executeAction(action: string | null, title: string, sourceUrl: string | null,
    onRefreshKinds: () => void): Promise<void> {
    if (sourceUrl === null) {
      return;
    }
    const infoMap: ExploreInfoMap | null = this.infoMaps.getExploreInfoMap(sourceUrl);
    await this.executeActionWithInfoMap(action, title, sourceUrl, infoMap, onRefreshKinds);
  }

  /** 上游第二个重载（显式传 infoMap） */
  async executeActionWithInfoMap(action: string | null, title: string, sourceUrl: string | null,
    infoMap: ExploreInfoMap | null, onRefreshKinds: () => void): Promise<void> {
    if (action === null || action.trim().length === 0 || sourceUrl === null || infoMap === null) {
      return;
    }
    const source: BookSource | null = await this.getOrLoadBookSource(sourceUrl);
    if (source === null) {
      return;
    }
    const java: SourceLoginJsExtensions = new SourceLoginJsExtensions(source, onRefreshKinds);
    try {
      await this.js.evalJs(source, action, infoMap, java);
    } catch (err) {
      // 上游 AppLog.put("ExploreUI Button $name JavaScript error", e)：日志走产品 Logger（见 TODO 1）
      throw new Error('ExploreUI Button ' + title + ' JavaScript error: ' + (err as Error).message);
    }
  }

  /** 上游 parseLiteralViewName：长度 3..19、首尾都是单引号才算字面量。 */
  private static parseLiteralViewName(viewName: string): string | null {
    if (viewName.length >= 3 && viewName.length <= 19 &&
      viewName.charAt(0) === "'" && viewName.charAt(viewName.length - 1) === "'") {
      return viewName.substring(1, viewName.length - 1);
    }
    return null;
  }

  private async getOrLoadBookSource(sourceUrl: string): Promise<BookSource | null> {
    if (this.sourceCache.has(sourceUrl)) {
      const cached: BookSource | null | undefined = this.sourceCache.get(sourceUrl);
      return cached === undefined ? null : cached;
    }
    const source: BookSource | null = await this.bookSourceDao.getBookSource(sourceUrl);
    this.sourceCache.set(sourceUrl, source);
    return source;
  }

  private async evalUiJs(jsStr: string, sourceUrl: string, infoMap: ExploreInfoMap): Promise<string | null> {
    const source: BookSource | null = await this.getOrLoadBookSource(sourceUrl);
    if (source === null) {
      return null;
    }
    return this.js.evalJs(source, jsStr, infoMap, null);
  }
}
