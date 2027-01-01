/**
 * 上游 utils/DebugLog.kt（53 行）1:1 落地：BuildConfig.DEBUG 门控的调试日志（object DebugLog）。
 *
 * 平台边界（B 档替身）：
 *  - android.util.Log.e/d/i/w → @kit.PerformanceAnalysisKit hilog（域 0x0001 / tag 原样 / 正文 %{public}s）；
 *  - BuildConfig.DEBUG → 常量 BUILD_DEBUG=false（release 口径；测试经 registerBuildDebugProvider 注入）；
 *  - Throwable.stackTraceToString() → Error 的 stack 文本；Log.e(tag, msg, throwable) 拼成 msg + 换行 + 栈文本。
 * 失效范围：hilog 落盘格式/域号与 Android Logcat 不同；栈文本内容依 JS 引擎，不等价 JVM 栈。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 上游 BuildConfig.DEBUG：本地无 BuildConfig，按 release 口径取 false。 */
export const BUILD_DEBUG: boolean = false;

const DOMAIN: number = 0x0001;
let buildDebugProvider: (() => boolean) | null = null;

/** 测试/宿主注入 BuildConfig.DEBUG；null 还原 BUILD_DEBUG。 */
export function registerBuildDebugProvider(provider: (() => boolean) | null): void {
  buildDebugProvider = provider;
}

/** 当前是否 debug 构建（BuildConfig.DEBUG 替身）。 */
export function isBuildDebug(): boolean {
  return buildDebugProvider !== null ? buildDebugProvider() : BUILD_DEBUG;
}

function stackTraceToString(throwable: Error): string {
  const stack: string | undefined = throwable.stack;
  if (stack !== undefined && stack.length > 0) {
    return stack;
  }
  return String(throwable.name) + ': ' + String(throwable.message);
}

/** 上游 object DebugLog：四个级别，全部只在 debug 构建输出。 */
export class DebugLog {
  /** 上游 e(tag: String, throwable: Throwable) → 栈文本作为正文。 */
  static e(tag: string, msgOrThrowable: string | Error, throwable: Error | null = null): void {
    if (!isBuildDebug()) {
      return;
    }
    if (msgOrThrowable instanceof Error) {
      hilog.error(DOMAIN, tag, '%{public}s', stackTraceToString(msgOrThrowable));
      return;
    }
    if (throwable === null) {
      hilog.error(DOMAIN, tag, '%{public}s', msgOrThrowable);
    } else {
      hilog.error(DOMAIN, tag, '%{public}s', msgOrThrowable + '\n' + stackTraceToString(throwable));
    }
  }

  static d(tag: string, msg: string, throwable: Error | null = null): void {
    if (!isBuildDebug()) {
      return;
    }
    if (throwable === null) {
      hilog.debug(DOMAIN, tag, '%{public}s', msg);
    } else {
      hilog.debug(DOMAIN, tag, '%{public}s', msg + '\n' + stackTraceToString(throwable));
    }
  }

  static i(tag: string, msg: string, throwable: Error | null = null): void {
    if (!isBuildDebug()) {
      return;
    }
    if (throwable === null) {
      hilog.info(DOMAIN, tag, '%{public}s', msg);
    } else {
      hilog.info(DOMAIN, tag, '%{public}s', msg + '\n' + stackTraceToString(throwable));
    }
  }

  static w(tag: string, msg: string, throwable: Error | null = null): void {
    if (!isBuildDebug()) {
      return;
    }
    if (throwable === null) {
      hilog.warn(DOMAIN, tag, '%{public}s', msg);
    } else {
      hilog.warn(DOMAIN, tag, '%{public}s', msg + '\n' + stackTraceToString(throwable));
    }
  }
}
