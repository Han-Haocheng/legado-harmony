/**
 * 全局常量与平台派生值（逻辑层 B 档）。上游：
 * app/src/main/java/io/legado/app/constant/AppConst.kt（107 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 1:1 落盘：APP_TAG / channelIdDownload / channelIdBookSourceCheck / channelIdReadAloud / channelIdWeb /
 * UA_NAME / MAX_THREAD / DEFAULT_WEBDAV_ID / timeFormat / dateFormat / fileNameFormat / imagePathKey /
 * menuViewNames / charsets / AppInfo（versionCode/versionName/appVariant）/ authority。
 *
 * 平台替身（B 档，登记 docs/known-deviations.md「其余逻辑根批 M-3（issue #734）」）：
 *  - org.apache.commons.lang3.time.FastDateFormat → 本文件 FastDateFormat：getInstance(pattern) +
 *    format(Date) + pattern；仅支持本文件三个模式用到的数值记号 yyyy/yy/MM/dd/HH/mm/ss（Date 本地时区），
 *    其他记号抛错误。三个模式均无 locale 相关文本记号，数值输出与上游一致。
 *  - android.provider.Settings.Secure.ANDROID_ID → 注入 provider（registerAndroidIdProvider）；未注入回落
 *    'null'（复刻上游 ?: "null"）。
 *  - PackageManager 读版本/签名 + BuildConfig.DEBUG → 注入 provider（registerAppInfoProvider）；未注入
 *    回落 new AppInfo()（versionCode=0 / versionName='' / appVariant=UNKNOWN）。上游按 APK 签名判定
 *    isOfficial/isBeta 的私有路径（OFFICIAL_SIGNATURE/BETA_SIGNATURE）在鸿蒙无对应签名 API，不移植，
 *    variant 由宿主注入的 AppInfo 给出。
 *  - BuildConfig.APPLICATION_ID → 本端 bundleName（AppScope/app.json5 = io.legato.kazusa，与上游
 *    app/build.gradle.kts:64 的 applicationId 一致）。
 *  - 上游 val ... by lazy → 本端：timeFormat/dateFormat/fileNameFormat 静态只读实例（等价）；androidId/
 *    appInfo 由宿主 provider 提供（不承诺单次求值缓存，provider 每次调用返回同一对象即可）。
 *  - UA_NAME 不落第二份字面量：转出既有的 help/http/HttpClientInterceptors.ets#UA_NAME（help/** 不在
 *    本卡写域；上游唯一来源是 constant/AppConst.kt:25，待 help 车道放开后把字面量归位到本文件并改 import）。
 *  - AppVariant 枚举上游声明在 help/update/AppReleaseInfo.kt:19-25（help 批 H6 未移植）；为 AppInfo
 *    字段类型在本文件落同名枚举（成员顺序 OFFICIAL/BETA_RELEASE/ALL/UNKNOWN），H6 落地后迁回并按上游
 *    让 constant → help/update 引用。
 */
import { UA_NAME as HTTP_UA_NAME } from '../help/http/HttpClientInterceptors';

/** 上游 BuildConfig.APPLICATION_ID（app/build.gradle.kts:64 = io.legato.kazusa） */
const APPLICATION_ID: string = 'io.legato.kazusa';

/** 上游 help/update/AppReleaseInfo.kt:19-25 enum class AppVariant（成员顺序逐字） */
export enum AppVariant {
  OFFICIAL = 0,
  BETA_RELEASE = 1,
  ALL = 2,
  UNKNOWN = 3,
}

/** 上游 data class AppInfo(var versionCode: Long = 0L, var versionName: String = "", var appVariant: AppVariant = AppVariant.UNKNOWN) */
export class AppInfo {
  versionCode: number = 0;
  versionName: string = '';
  appVariant: AppVariant = AppVariant.UNKNOWN;

  constructor(versionCode: number = 0, versionName: string = '', appVariant: AppVariant = AppVariant.UNKNOWN) {
    this.versionCode = versionCode;
    this.versionName = versionName;
    this.appVariant = appVariant;
  }

  /** 上游 data class copy() */
  clone(): AppInfo {
    return new AppInfo(this.versionCode, this.versionName, this.appVariant);
  }
}

function padNumber(value: number, width: number): string {
  let text: string = Math.abs(value).toString();
  while (text.length < width) {
    text = '0' + text;
  }
  return value < 0 ? '-' + text : text;
}

/**
 * org.apache.commons.lang3.time.FastDateFormat 的最小平台替身。
 * 只支持模式记号 yyyy / yy / MM / dd / HH / mm / ss 与字面字符；使用 Date 的本地时区。
 */
export class FastDateFormat {
  private readonly patternValue: string;

  constructor(pattern: string) {
    this.patternValue = pattern;
  }

  static getInstance(pattern: string): FastDateFormat {
    return new FastDateFormat(pattern);
  }

  get pattern(): string {
    return this.patternValue;
  }

  format(date: Date): string {
    const pattern: string = this.patternValue;
    let out: string = '';
    let i: number = 0;
    while (i < pattern.length) {
      const ch: string = pattern.charAt(i);
      if (ch === 'y' || ch === 'M' || ch === 'd' || ch === 'H' || ch === 'm' || ch === 's') {
        let j: number = i;
        while (j < pattern.length && pattern.charAt(j) === ch) {
          j++;
        }
        out += this.formatToken(pattern.substring(i, j), date);
        i = j;
      } else {
        out += ch;
        i++;
      }
    }
    return out;
  }

  private formatToken(token: string, date: Date): string {
    if (token === 'yyyy') {
      return padNumber(date.getFullYear(), 4);
    }
    if (token === 'yy') {
      return padNumber(date.getFullYear() % 100, 2);
    }
    if (token === 'MM') {
      return padNumber(date.getMonth() + 1, 2);
    }
    if (token === 'dd') {
      return padNumber(date.getDate(), 2);
    }
    if (token === 'HH') {
      return padNumber(date.getHours(), 2);
    }
    if (token === 'mm') {
      return padNumber(date.getMinutes(), 2);
    }
    if (token === 'ss') {
      return padNumber(date.getSeconds(), 2);
    }
    throw new Error('FastDateFormat: unsupported pattern token "' + token + '"');
  }
}

let androidIdProvider: (() => string) | null = null;

/** 宿主注入 ANDROID_ID 读取（Harmony 侧可由设备标识/持久化 UUID 提供）；null 还原默认 'null'。 */
export function registerAndroidIdProvider(provider: (() => string) | null): void {
  androidIdProvider = provider;
}

let appInfoProvider: (() => AppInfo) | null = null;

/** 宿主注入版本信息 Provider（bundleManager 实时读 versionName/versionCode）；null 还原 new AppInfo()。 */
export function registerAppInfoProvider(provider: (() => AppInfo) | null): void {
  appInfoProvider = provider;
}

export class AppConst {
  static readonly APP_TAG: string = 'Legado';

  static readonly channelIdDownload: string = 'channel_download';
  static readonly channelIdBookSourceCheck: string = 'channel_book_source_check';
  static readonly channelIdReadAloud: string = 'channel_read_aloud';
  static readonly channelIdWeb: string = 'channel_web';

  /** 既有单源：help/http/HttpClientInterceptors.ets#UA_NAME（值 'User-Agent'） */
  static readonly UA_NAME: string = HTTP_UA_NAME;

  static readonly MAX_THREAD: number = 9;

  /** 上游 -1L（Long → number） */
  static readonly DEFAULT_WEBDAV_ID: number = -1;

  /** 上游私有签名常量（仅登记，不参与判定；variant 由 appInfo provider 给出）。 */
  private static readonly OFFICIAL_SIGNATURE: string =
    '8DACBF25EC667C9B1374DB1450C1A866C2AAA1173016E80BF6AD2F06FABDDC08';
  private static readonly BETA_SIGNATURE: string =
    '93A28468B0F69E8D14C8A99AB45841CEF902BBBA3761BBFEE02E67CBA801563E';

  static readonly timeFormat: FastDateFormat = FastDateFormat.getInstance('HH:mm');
  static readonly dateFormat: FastDateFormat = FastDateFormat.getInstance('yyyy/MM/dd HH:mm');
  static readonly fileNameFormat: FastDateFormat = FastDateFormat.getInstance('yy-MM-dd-HH-mm-ss');

  static readonly imagePathKey: string = 'imagePath';

  static readonly menuViewNames: string[] = [
    'com.android.internal.view.menu.ListMenuItemView',
    'androidx.appcompat.view.menu.ListMenuItemView'
  ];

  /** 上游 Settings.System.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: "null" */
  static get androidId(): string {
    const provider: (() => string) | null = androidIdProvider;
    return provider === null ? 'null' : provider();
  }

  /** 上游 appInfo: AppInfo by lazy（packageManager 读版本 + 签名判定 variant） */
  static get appInfo(): AppInfo {
    const provider: (() => AppInfo) | null = appInfoProvider;
    return provider === null ? new AppInfo() : provider();
  }

  /** 上游 arrayListOf("UTF-8", ...) */
  static readonly charsets: string[] = [
    'UTF-8', 'GB2312', 'GB18030', 'GBK', 'Unicode', 'UTF-16', 'UTF-16LE', 'UTF-16BE', 'ASCII'
  ];

  /** 上游 BuildConfig.APPLICATION_ID + ".fileProvider" */
  static readonly authority: string = APPLICATION_ID + '.fileProvider';
}
