// 上游 app/src/main/java/io/legado/app/lib/mobi/utils/BitwiseExtensions.kt（7 行）逐条转写。
//
// 上游是 3 条 internal infix 扩展：
//   internal infix fun Byte.and(mask: Int): Int = toInt() and mask
//   internal infix fun Short.and(mask: Int): Int = toInt() and mask
//   internal infix fun Int.and(mask: Long): Long = toLong() and mask
// ArkTS 不支持 infix，也不能在同一模块按接收者类型重载 3 个同名函数；因此接收者类型进函数名：
//   Byte.and(Int) -> byteAnd(value, mask)；Short.and(Int) -> shortAnd(value, mask)；
//   Int.and(Long) -> intAnd(value, mask)。函数体逐条对应，不做行为改动。

/** 上游 Byte.and(mask: Int)：toInt() 对 Byte 做符号扩展后与 Int 按位与。 */
export function byteAnd(value: number, mask: number): number {
  return ((value << 24) >> 24) & mask;
}

/** 上游 Short.and(mask: Int)：toInt() 对 Short 做符号扩展后与 Int 按位与。 */
export function shortAnd(value: number, mask: number): number {
  return ((value << 16) >> 16) & mask;
}

/** 上游 Int.and(mask: Long)：toLong() 符号扩展成 64 位后与 Long 按位与（Long 用 bigint）。 */
export function intAnd(value: number, mask: bigint): bigint {
  return BigInt(value | 0) & mask;
}
