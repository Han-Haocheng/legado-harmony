/**
 * 上游 utils/ByteArrayExtensions.kt（45 行）1:1 落地：KMP 子串查找。
 *
 * 逐行对应：
 *  - indexOf(pattern, start = 0, stop = size)：computeFailure 建前缀表 → 双指针扫描 → 命中返回起始下标，否则 -1。
 *  - computeFailure(pattern)：模式串自匹配的 failure 函数。
 *
 * 类型映射：JVM ByteArray → Uint8Array（仓内字节数组约定：UTF-8 / 文件 / 协议统一 Uint8Array）；
 * 字节相等比较不受符号位影响。
 *
 * 上游 bug 照抄边界：空 pattern 且 start < stop 时，上游在 `pattern[j]`（j=0）处抛
 * ArrayIndexOutOfBoundsException；这里保留「抛错」语义（错误类型属内部实现允许不同），
 * 该输入不进 golden 矩阵（见 case README）。start/stop 须在 [0, data.length] 内（上游越界同样抛错）。
 */
export function indexOf(data: Uint8Array, pattern: Uint8Array, start: number = 0, stop: number = data.length): number {
  const failure: Int32Array = computeFailure(pattern);
  let j: number = 0;
  for (let i: number = start; i < stop; i++) {
    while (j > 0 && pattern[j] !== data[i]) {
      j = failure[j - 1];
    }
    if (pattern.length === 0) {
      // 上游在此访问 pattern[0] 越界抛 ArrayIndexOutOfBoundsException；空 pattern 无有效匹配语义。
      throw new RangeError("ArrayIndexOutOfBoundsException: Index 0 out of bounds for length 0");
    }
    if (pattern[j] === data[i]) {
      j++;
    }
    if (j === pattern.length) {
      return i - pattern.length + 1;
    }
  }
  return -1;
}

/** 上游 private fun computeFailure(pattern: ByteArray): IntArray。 */
function computeFailure(pattern: Uint8Array): Int32Array {
  const failure: Int32Array = new Int32Array(pattern.length);
  let j: number = 0;
  for (let i: number = 1; i < pattern.length; i++) {
    while (j > 0 && pattern[j] !== pattern[i]) {
      j = failure[j - 1];
    }
    if (pattern[j] === pattern[i]) {
      j++;
    }
    failure[i] = j;
  }
  return failure;
}
