/** 上游 exception/NoStackTraceException.kt（生产侧从 service/localBook/import/Models 复用，重放侧给同形类） */
export class NoStackTraceException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = "NoStackTraceException";
  }
}
