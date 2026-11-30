/**
 * 上游 lib/webdav/WebDavException.kt（8 行）的 1:1 落地。
 *
 * 上游 fillInStackTrace() 返回 this（不收集栈）是为了让网络异常保持轻量；
 * ArkTS 的 Error 不能覆盖栈收集行为，本端只保留类型判别点（instanceof）。
 */
export class WebDavException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'WebDavException';
  }
}

/** 上游 class ObjectNotFoundException(msg: String) : WebDavException(msg) */
export class ObjectNotFoundException extends WebDavException {
  constructor(message: string) {
    super(message);
    this.name = 'ObjectNotFoundException';
  }
}
