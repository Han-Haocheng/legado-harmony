/**
 * 无书籍目录异常（逻辑层 B 档）。上游：
 * app/src/main/java/io/legado/app/exception/NoBooksDirException.kt（5 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：class NoBooksDirException: NoStackTraceException(appCtx.getString(R.string.no_books_dir))
 * 继承 NoStackTraceException（exception/NoStackTraceException.ets，M-2 已落地）。
 *
 * 平台替身（B 档，登记 docs/known-deviations.md「其余逻辑根批 M-3（issue #734）」）：
 *  - Android 全局 appCtx.getString(R.string.no_books_dir) → 本端默认取上游默认资源
 *    values/strings.xml:1572 的英文串（'There is no book save location set!'）；宿主可经
 *    registerNoBooksDirMessageProvider 注入 resourceManager 按名取串（no_books_dir 三语资源在
 *    base/en_US/zh_CN string.json:11432）以获得本地化文案。未注入 provider 时不随系统 locale 切换。
 *  - 无参构造与上游同签名；消息在构造时解析（与上游每次构造调用 getString 一致）。
 */
import { NoStackTraceException } from './NoStackTraceException';

/** 上游 values/strings.xml:1572 no_books_dir 默认串 */
export const NO_BOOKS_DIR_MESSAGE: string = 'There is no book save location set!';

let noBooksDirMessageProvider: (() => string) | null = null;

/** 宿主注入本地化文案读取（如 resourceManager.getStringByNameSync('no_books_dir')）；null 还原默认英文串。 */
export function registerNoBooksDirMessageProvider(provider: (() => string) | null): void {
  noBooksDirMessageProvider = provider;
}

function resolveNoBooksDirMessage(): string {
  const provider: (() => string) | null = noBooksDirMessageProvider;
  return provider === null ? NO_BOOKS_DIR_MESSAGE : provider();
}

export class NoBooksDirException extends NoStackTraceException {
  constructor() {
    super(resolveNoBooksDirMessage());
    this.name = 'NoBooksDirException';
  }
}
