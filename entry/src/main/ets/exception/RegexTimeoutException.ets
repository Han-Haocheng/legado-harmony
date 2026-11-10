// Kotlin 源: app/src/main/java/io/legado/app/exception/RegexTimeoutException.kt
export class RegexTimeoutException extends Error {
  constructor(message: string = "") {
    super(message);
    this.name = "RegexTimeoutException";
  }
}
