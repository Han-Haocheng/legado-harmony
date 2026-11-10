/** Kotlin 异常类型在 TS 侧的等价声明：保住类名，便于 golden 逐字对比与日志定位。 */

export class IllegalArgumentException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

export class IllegalStateException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "IllegalStateException";
  }
}

export class IndexOutOfBoundsException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "IndexOutOfBoundsException";
  }
}
