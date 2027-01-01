import { BookSource } from '../../data/entities/BookSource';
import { RssSource } from '../../data/entities/RssSource';
import { SourceScopeEvaluator } from '../../service/jsengine/SourceScopeEvaluator';

/**
 * 上游：app/src/main/java/io/legado/app/help/source/BaseSourceExtensions.kt（21 行）
 *
 * BaseSource 扩展：getShareScope（共享 JS scope 解析）/ getSourceType（源类型）。
 * ArkTS 无扩展函数 → 收成接收者为第一参数的自由函数。
 *
 * 平台边界（平台替身，档 4；详见 cases/help-h1-basics/README.md 与 docs/known-deviations.md）：
 *  - 上游 getShareScope 返回 org.mozilla.javascript.Scriptable?，参数 coroutineContext: CoroutineContext?；
 *    本端 JS 引擎是常驻 worker 全局（service/jsengine/SourceScopeEvaluator），没有 Scriptable 对象。
 *    本端行为：jsLib 为 null/空白 → null（与上游 SharedJsScope.getScope 的 isNullOrBlank 一致）；
 *    否则通过 SourceScopeEvaluator.evalSourceJs 触发 jsLib 导入共享 scope，并返回非空句柄 SharedScopeHandle
 *    表示「共享 scope 可用」。coroutineContext 参数保留签名占位（ArkTS 无 CoroutineContext）。
 *    可证范围：null/非空二值契约 + jsLib 透传；失效范围：返回句柄不可用于 Rhino 式求值（求值走 SourceScopeEvaluator）。
 *  - 上游 getSourceType 的 is BookSource / is RssSource → instanceof；error(...) → 抛 Error；
 *    上游报错文本含 this::class.simpleName，本端不承诺逐字。
 *  - 上游 constant/SourceType.kt 的 book=0 / rss=1：本端 constant/ 尚无 SourceType.ets，先就地承载，
 *    待该常量文件落地后改引。
 */
const SOURCE_TYPE_BOOK: number = 0;
const SOURCE_TYPE_RSS: number = 1;

/** 共享 scope 可用句柄（平台替身，语义仅「非空 = scope 已就绪」）。 */
export class SharedScopeHandle {
  readonly jsLib: string;

  constructor(jsLib: string) {
    this.jsLib = jsLib;
  }
}

/** 上游 fun BaseSource.getShareScope(coroutineContext: CoroutineContext? = null): Scriptable? */
export function getShareScope(source: BookSource | RssSource,
  coroutineContext: Object | null = null): Object | null {
  if (source.jsLib === null || source.jsLib.trim().length === 0) {
    return null;
  }
  SourceScopeEvaluator.evalSourceJs(source.jsLib, '', null, '');
  return new SharedScopeHandle(source.jsLib);
}

/** 上游 fun BaseSource.getSourceType(): Int（book=0 / rss=1 / 其它抛错） */
export function getSourceType(source: BookSource | RssSource): number {
  if (source instanceof BookSource) {
    return SOURCE_TYPE_BOOK;
  }
  if (source instanceof RssSource) {
    return SOURCE_TYPE_RSS;
  }
  throw new Error('unknown source type.');
}
