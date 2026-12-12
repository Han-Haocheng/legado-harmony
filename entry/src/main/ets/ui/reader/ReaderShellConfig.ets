/**
 * 阅读器壳挂载契约（W2 车道，issue #172 UI 重设计规格 v1 §4.5）。
 *
 * 上游：MainRouteReadBook（阅读页路由参数，与 ui/main/MainNavKey.ets 的 ReadBookParam 同语义）。
 *
 * 本文件只声明接线契约（mount 参数与回调语义），不 import 页面组件——挂载点在
 * ui/main/MainNavGraph.ets 的 ROUTE_READ_BOOK 分支（Lead 裁定该两处归本车道接线面，
 * ui/main 其余零接触）。页面实现是 ReaderShell.ets。
 * 翻页/排版/渲染核心（view/ReaderView、feature/reader/core/**）零触碰。
 */

/** 阅读页路由参数 */
export interface ReaderShellParams {
  bookUrl: string;
  /** -1 = 按库里进度打开（MainNavKey.ReadBookParam.chapterIndex 的说明） */
  chapterIndex: number;
}

/** 阅读页宿主回调面（等价旧壳 onExit 语义：退出 = 出栈回书架） */
export interface ReaderShellCallbacks {
  onExit: () => void;
}
