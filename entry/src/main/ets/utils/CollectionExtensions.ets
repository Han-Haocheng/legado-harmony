/**
 * 上游 utils/CollectionExtensions.kt（66 行）1:1 落地。
 *
 * 逐项对应：
 *  - fastSum：Kotlin Float 是 IEEE 754 binary32；ArkTS number 是 double，故每个元素与每次累加都经
 *    Math.fround 舍入到 float32（模拟 `var sum = 0f; sum += this[i]`），返回 float32 位模式对应的 number。
 *  - fastBinarySearch：`(low + high).ushr(1)` → `(low + high) >>> 1`（同为 Int32 溢出后无符号右移）；
 *    校验顺序与三条异常文案逐字照抄上游。
 *  - fastBinarySearchBy：`compareValues(selector(it), key)` 的 number / string 两型实现；
 *    上游 `K : Comparable<K>` 在 ArkTS 类型面记为 number | string（仓内暂无其他 Comparable 键调用方）。
 *  - removeLastElement：空表抛 NoSuchElementException("List is empty.")（Kotlin 原文）。
 *  - move：先移除再按 toIndex 插入；fromIndex == toIndex 直接返回（上游原序）。
 *
 * 边界：move 的越界下标（上游 removeAt/add 抛 IndexOutOfBoundsException）未逐字复刻，属内部错误细节；
 * 有效下标语义一致，越界输入不在 golden 矩阵（见 case README）。
 */
import { IllegalArgumentException, IndexOutOfBoundsException } from "./kt/KtErrors";

/**
 * 上游 `throw NoSuchElementException("List is empty.")` 的类名载体。
 * 不放进 utils/kt/KtErrors.ets：该文件是跨 case 共享依赖（readaloud-bgm-store 等使用但未钉 sha），
 * 本批写域只有 utils/**；本类只服务 removeLastElement，就近声明避免跨 case 依赖漂移。
 */
class NoSuchElementException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "NoSuchElementException";
  }
}

export function fastSum(list: number[]): number {
  let sum: number = 0;
  for (let i: number = 0; i < list.length; i++) {
    sum = Math.fround(sum + Math.fround(list[i]));
  }
  return sum;
}

export function fastBinarySearch<T>(
  list: T[],
  fromIndex: number = 0,
  toIndex: number = list.length,
  comparison: (item: T) => number,
): number {
  if (fromIndex > toIndex) {
    throw new IllegalArgumentException("fromIndex (" + fromIndex + ") is greater than toIndex (" + toIndex + ").");
  }
  if (fromIndex < 0) {
    throw new IndexOutOfBoundsException("fromIndex (" + fromIndex + ") is less than zero.");
  }
  if (toIndex > list.length) {
    throw new IndexOutOfBoundsException("toIndex (" + toIndex + ") is greater than size (" + list.length + ").");
  }
  let low: number = fromIndex;
  let high: number = toIndex - 1;
  while (low <= high) {
    const mid: number = (low + high) >>> 1;
    const midVal: T = list[mid];
    const cmp: number = comparison(midVal);
    if (cmp < 0) {
      low = mid + 1;
    } else if (cmp > 0) {
      high = mid - 1;
    } else {
      return mid;
    }
  }
  return -(low + 1);
}

/** Kotlin compareValues(a, b)：a === b → 0；a 为 null → -1；b 为 null → 1；否则 a.compareTo(b)。 */
function compareValues(a: number | string | null, b: number | string | null): number {
  if (a === b) {
    return 0;
  }
  if (a === null) {
    return -1;
  }
  if (b === null) {
    return 1;
  }
  if (typeof a === "number" && typeof b === "number") {
    if (a < b) {
      return -1;
    }
    if (a > b) {
      return 1;
    }
    return 0;
  }
  if (typeof a === "string" && typeof b === "string") {
    if (a < b) {
      return -1;
    }
    if (a > b) {
      return 1;
    }
    return 0;
  }
  throw new IllegalArgumentException("compareValues: incomparable types");
}

export function fastBinarySearchBy<T>(
  list: T[],
  key: number | string | null,
  fromIndex: number = 0,
  toIndex: number = list.length,
  selector: (item: T) => number | string | null,
): number {
  return fastBinarySearch(list, fromIndex, toIndex, (item: T): number => compareValues(selector(item), key));
}

export function removeLastElement<T>(list: T[]): T {
  if (list.length === 0) {
    throw new NoSuchElementException("List is empty.");
  }
  const index: number = list.length - 1;
  const element: T = list[index];
  list.pop();
  return element;
}

export function move<T>(list: T[], fromIndex: number, toIndex: number): void {
  if (fromIndex === toIndex) {
    return;
  }
  const element: T = list[fromIndex];
  list.splice(fromIndex, 1);
  list.splice(toIndex, 0, element);
}
