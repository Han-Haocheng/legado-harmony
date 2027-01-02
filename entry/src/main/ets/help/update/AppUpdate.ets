/**
 * 上游：app/src/main/java/io/legado/app/help/update/AppUpdate.kt（25 行）
 *
 * 更新接口与数据模型：AppUpdate.gitHubUpdate（惰性入口）/ UpdateInfo / AppUpdateInterface。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H6」）：
 *  - Kotlin 嵌套 data class `AppUpdate.UpdateInfo` → 顶层类 `AppUpdateUpdateInfo`（ArkTS 无嵌套类；
 *    字段名/顺序/构造参数逐字）；
 *  - `val gitHubUpdate: AppUpdateInterface? by lazy { AppUpdateGitHub }` → 静态 getter
 *    （首次访问才读 AppUpdateGitHub.INSTANCE，避免 AppUpdate ↔ AppUpdateGitHub 模块初始化期循环取值，
 *    语义与上游 lazy 的「首次访问求值一次」等价：对象是单例）；
 *  - `Coroutine<UpdateInfo>` 沿用 help/coroutine/Coroutine.ets（H2 已落）的链式协程。
 */
import { Coroutine } from '../coroutine/Coroutine';
import type { CoroutineScope } from '../coroutine/Coroutine';
import { AppUpdateGitHub } from './AppUpdateGitHub';

/** 上游 AppUpdate.UpdateInfo（嵌套 data class → 顶层类；字段顺序逐字） */
export class AppUpdateUpdateInfo {
  readonly tagName: string;
  readonly updateLog: string;
  readonly downloadUrl: string;
  readonly fileName: string;

  constructor(tagName: string, updateLog: string, downloadUrl: string, fileName: string) {
    this.tagName = tagName;
    this.updateLog = updateLog;
    this.downloadUrl = downloadUrl;
    this.fileName = fileName;
  }
}

/** 上游 AppUpdate.AppUpdateInterface */
export interface AppUpdateInterface {
  check(scope: CoroutineScope): Coroutine<AppUpdateUpdateInfo>;
}

/** 上游 object AppUpdate */
export class AppUpdate {
  /** 上游 val gitHubUpdate: AppUpdateInterface? by lazy { AppUpdateGitHub } */
  static get gitHubUpdate(): AppUpdateInterface | null {
    return AppUpdateGitHub.INSTANCE;
  }
}
