/**
 * 上游 utils/LogUtils.kt（148 行）1:1 落地：日志文件 + 7 天清理 + d/e + printOnDebug。
 *
 * 平台边界（B 档平台替身，登记见 docs/known-deviations.md；golden 见 cases/utils-u6-*）：
 *  - java.util.logging（Logger/Level/LogRecord/FileHandler/Formatter）→ AsyncFileHandler.ets 的同名最小替身；
 *    `logger` 名为 "Legado"，默认有效级别 INFO（缺级别/未设级别时 isLoggable(INFO)=true）。
 *  - splitties.init.appCtx.externalCacheDir + Context：`init(cacheDir: string | null)` 直接收外部缓存目录路径
 *    （上游 context.externalCacheDir ?: return null）；cacheDir 为空 → 不挂 handler。
 *  - FileUtils.createFolderIfNotExist(root, "logs") / FileUtils.getPath → mkdir + 路径拼接（'/'）。
 *  - otherSettingsGateway.currentSettings.recordLog → registerRecordLogProvider（默认 false，与 U5 UrlUtil 的
 *    registerUrlRecordLogProvider 同口径）。
 *  - Build.MANUFACTURER/BRAND/MODEL/SDK_INT/RELEASE、WebSettings.getDefaultUserAgent、appCtx.packageName、
 *    Runtime.maxMemory、AppConst.appInfo → registerDeviceInfoProvider 注入 DeviceInfoSnapshot（默认空快照）。
 *  - Date + SimpleDateFormat(pattern) → formatDate(date, pattern)：只支持数值 token y/M/d/H/m/s/S，
 *    不支持月份/星期文本与 locale；TIME_PATTERN 逐字保留。
 *  - BuildConfig.DEBUG → DebugLog.isBuildDebug()；printOnDebug → 调试开启时 console.error(栈文本)。
 *  - io.legado.app.help.globalExecutor → HandlerUtils.executeGlobal。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import {
  AsyncFileHandler,
  Formatter,
  LEVEL_INFO,
  LEVEL_OFF,
  LEVEL_WARNING,
  LogRecord,
  JulLogger
} from './AsyncFileHandler';
import { isBuildDebug } from './DebugLog';
import { executeGlobal } from './HandlerUtils';
import { Logger } from './AppLog';

export const TIME_PATTERN: string = 'yy-MM-dd HH:mm:ss.SSS';

const LOG_FOLDER_NAME: string = 'logs';
const EXPIRE_MILLIS: number = 7 * 24 * 60 * 60 * 1000;

let recordLogProvider: (() => boolean) | null = null;

/** 测试/宿主注入设置项 recordLog（上游 otherSettingsGateway.currentSettings.recordLog）；null 还原 false。 */
export function registerRecordLogProvider(provider: (() => boolean) | null): void {
  recordLogProvider = provider;
}

function recordLogEnabled(): boolean {
  return recordLogProvider !== null ? recordLogProvider() : false;
}

/** 设备信息快照（上游 logDeviceInfo 读取的 Build / WebSettings / appCtx / AppConst.appInfo / Runtime 字段）。 */
export class DeviceInfoSnapshot {
  manufacturer: string = '';
  brand: string = '';
  model: string = '';
  sdkInt: string = '';
  release: string = '';
  webViewUserAgent: string = '';
  packageName: string = '';
  heapSize: number = 0;
  versionName: string = '';
  versionCode: number = 0;
}

let deviceInfoProvider: (() => DeviceInfoSnapshot) | null = null;

/** 测试/宿主注入设备信息提供器；null 还原空快照。 */
export function registerDeviceInfoProvider(provider: (() => DeviceInfoSnapshot) | null): void {
  deviceInfoProvider = provider;
}

function pad(value: number, width: number): string {
  let text: string = value.toString();
  while (text.length < width) {
    text = '0' + text;
  }
  return text;
}

/** SimpleDateFormat 数值 token 子集：y(年)/M(月)/d(日)/H(时)/m(分)/s(秒)/S(毫秒)。 */
export function formatDate(date: Date, pattern: string): string {
  let out: string = '';
  let i: number = 0;
  while (i < pattern.length) {
    const c: string = pattern.charAt(i);
    let j: number = i;
    while (j < pattern.length && pattern.charAt(j) === c) {
      j++;
    }
    const count: number = j - i;
    if (c === 'y' || c === 'M' || c === 'd' || c === 'H' || c === 'm' || c === 's' || c === 'S') {
      let value: number = 0;
      if (c === 'y') {
        value = date.getFullYear();
      } else if (c === 'M') {
        value = date.getMonth() + 1;
      } else if (c === 'd') {
        value = date.getDate();
      } else if (c === 'H') {
        value = date.getHours();
      } else if (c === 'm') {
        value = date.getMinutes();
      } else if (c === 's') {
        value = date.getSeconds();
      } else {
        value = date.getMilliseconds();
      }
      if (c === 'y' && count === 2) {
        out += pad(value % 100, 2);
      } else if (c === 'S') {
        const millis: string = pad(value, 3);
        out += count >= 3 ? millis : millis.substring(0, count);
      } else if (count === 1) {
        out += value.toString();
      } else {
        out += pad(value, c === 'y' ? Math.max(count, 4) : 2);
      }
    } else {
      out += pattern.substring(i, j);
    }
    i = j;
  }
  return out;
}

/** 上游文件输出格式：当前时间 + ": " + record.message + 换行。 */
export class LogLineFormatter extends Formatter {
  format(record: LogRecord): string {
    return LogUtils.getCurrentDateStr(TIME_PATTERN) + ': ' + record.message + '\n';
  }
}

/** 上游 object LogUtils。 */
export class LogUtils {
  /** 上游 val logger: Logger by lazy { Logger.getLogger("Legado") } */
  static readonly logger: JulLogger = new JulLogger('Legado');
  private static fileHandler: AsyncFileHandler | null = null;

  /** 上游 fun init(context: Context)：cacheDir 即 context.externalCacheDir（null/空 → 不创建 handler）。 */
  static init(cacheDir: string | null): void {
    const handler: AsyncFileHandler | null = LogUtils.createFileHandler(cacheDir);
    if (handler !== null) {
      LogUtils.fileHandler = handler;
      LogUtils.logger.addHandler(handler);
    }
  }

  private static createFileHandler(cacheDir: string | null): AsyncFileHandler | null {
    try {
      if (cacheDir === null || cacheDir.length === 0) {
        return null;
      }
      const root: string = cacheDir;
      const logFolder: string = createFolderIfNotExist(root, LOG_FOLDER_NAME);
      executeGlobal(() => {
        const expiredTime: number = Date.now() - EXPIRE_MILLIS;
        const names: string[] = listFiles(logFolder);
        for (let i: number = 0; i < names.length; i++) {
          const name: string = names[i];
          const path: string = logFolder + '/' + name;
          let lastModified: number = 0;
          try {
            lastModified = fs.statSync(path).mtime * 1000;
          } catch (e) {
            continue;
          }
          if (lastModified < expiredTime || name.endsWith('.lck')) {
            deleteFile(path);
          }
        }
      });
      const date: string = LogUtils.getCurrentDateStr(TIME_PATTERN);
      const logPath: string = logFolder + '/' + 'appLog-' + date + '.txt';
      const handler: AsyncFileHandler = new AsyncFileHandler(logPath);
      handler.formatter = new LogLineFormatter();
      handler.level = recordLogEnabled() ? LEVEL_INFO : LEVEL_OFF;
      return handler;
    } catch (e) {
      Logger.error('创建fileHandler出错\n' + String(e));
      return null;
    }
  }

  static d(tag: string, msg: string): void {
    LogUtils.logger.log(LEVEL_INFO, tag + ' ' + msg);
  }

  /** 上游 inline fun d(tag: String, lazyMsg: () -> String)（重载拆名 dLazy）。 */
  static dLazy(tag: string, lazyMsg: () => string): void {
    if (LogUtils.logger.isLoggable(LEVEL_INFO)) {
      LogUtils.logger.log(LEVEL_INFO, tag + ' ' + lazyMsg());
    }
  }

  static e(tag: string, msg: string): void {
    LogUtils.logger.log(LEVEL_WARNING, tag + ' ' + msg);
  }

  static upLevel(): void {
    const level: number = recordLogEnabled() ? LEVEL_INFO : LEVEL_OFF;
    if (LogUtils.fileHandler !== null) {
      LogUtils.fileHandler.level = level;
    }
  }

  /** 上游 fun getCurrentDateStr(pattern: String) */
  static getCurrentDateStr(pattern: string): string {
    return formatDate(new Date(), pattern);
  }

  static logDeviceInfo(): void {
    LogUtils.dLazy('DeviceInfo', (): string => {
      try {
        const info: DeviceInfoSnapshot = deviceInfoProvider !== null ? deviceInfoProvider() : new DeviceInfoSnapshot();
        let out: string = '';
        out += 'MANUFACTURER=' + info.manufacturer + '\n';
        out += 'BRAND=' + info.brand + '\n';
        out += 'MODEL=' + info.model + '\n';
        out += 'SDK_INT=' + info.sdkInt + '\n';
        out += 'RELEASE=' + info.release + '\n';
        out += 'WebViewUserAgent=' + info.webViewUserAgent + '\n';
        out += 'packageName=' + info.packageName + '\n';
        out += 'heapSize=' + info.heapSize.toString() + '\n';
        out += 'versionName=' + info.versionName + '\n';
        out += 'versionCode=' + info.versionCode.toString() + '\n';
        return out;
      } catch (e) {
        return '';
      }
    });
  }
}

function pathExists(path: string): boolean {
  try {
    return fs.accessSync(path);
  } catch (e) {
    return false;
  }
}

function createFolderIfNotExist(root: string, name: string): string {
  const folder: string = (root.endsWith('/') ? root : root + '/') + name;
  if (!pathExists(folder)) {
    try {
      fs.mkdirSync(folder, true);
    } catch (e) {
      // 并发创建失败时沿用目录本身
    }
  }
  return folder;
}

function listFiles(dir: string): string[] {
  try {
    return fs.listFileSync(dir);
  } catch (e) {
    return [];
  }
}

function deleteFile(path: string): void {
  try {
    fs.unlinkSync(path);
  } catch (e) {
    // 上游 File.delete() 失败不抛；忽略
  }
}

/** 上游 fun Throwable.printOnDebug()：debug 构建把栈打到标准错误。 */
export function printOnDebug(throwable: Error | null): void {
  if (isBuildDebug() && throwable !== null) {
    const stack: string | undefined = throwable.stack;
    if (stack !== undefined && stack.length > 0) {
      console.error(stack);
    } else {
      console.error(String(throwable.name) + ': ' + String(throwable.message));
    }
  }
}
