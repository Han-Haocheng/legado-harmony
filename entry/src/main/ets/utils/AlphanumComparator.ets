/**
 * 上游 utils/AlphanumComparator.kt（81 行）的 1:1 落地：自然序比较（数字段按数值比，其余按字典序）。
 *
 * 唯一的调用方是 AppWebDav.getBackupNames / lastBackUp 对备份文件名的排序
 * （upstream AppWebDav.kt:201-203 sortedWith { AlphanumComparator.compare(...) }.reversed()）。
 *
 * 与上游的逐项对应：
 *  - compare(s1, s2)：getChunk 切块 → 两块都以数字开头时先比长度再逐字符比 → 否则整块字典序比
 *    → 全等时比两串长度；未提前 return 的分支（数字块等长且逐字符相等）继续下一轮循环，照抄。
 *  - getChunk(string, length, marker)：首字符进块；是数字就吃到非数字为止，否则吃到数字为止。
 *  - Kotlin 的 String.compareTo 是 UTF-16 码元序；ArkTS 的 `<` 比较同样是码元序，故逐字符比较用
 *    charCodeAt 差值表达，等价于上游的 `thisChunk[i] - thatChunk[i]`（两者都是 Char - Char）。
 */
export class AlphanumComparator {
  /** 上游 object AlphanumComparator : Comparator<String> 的 compare(s1, s2) */
  static compare(s1: string, s2: string): number {
    let thisMarker: number = 0;
    let thatMarker: number = 0;
    const s1Length: number = s1.length;
    const s2Length: number = s2.length;

    while (thisMarker < s1Length && thatMarker < s2Length) {
      const thisChunk: string = AlphanumComparator.getChunk(s1, s1Length, thisMarker);
      thisMarker += thisChunk.length;

      const thatChunk: string = AlphanumComparator.getChunk(s2, s2Length, thatMarker);
      thatMarker += thatChunk.length;

      let result: number;
      if (AlphanumComparator.isDigit(thisChunk.charAt(0))
        && AlphanumComparator.isDigit(thatChunk.charAt(0))) {
        // 数字块：先比长度（短的是小数）
        const thisChunkLength: number = thisChunk.length;
        result = thisChunkLength - thatChunk.length;
        if (result === 0) {
          for (let i = 0; i < thisChunkLength; i++) {
            result = thisChunk.charCodeAt(i) - thatChunk.charCodeAt(i);
            if (result !== 0) {
              return result;
            }
          }
        }
      } else {
        result = AlphanumComparator.compareChunk(thisChunk, thatChunk);
      }

      if (result !== 0) {
        return result;
      }
    }

    return s1Length - s2Length;
  }

  /** 上游 private fun getChunk(string, length, marker): String */
  private static getChunk(text: string, length: number, marker: number): string {
    let current: number = marker;
    let chunk: string = '';
    let c: string = text.charAt(current);
    chunk += c;
    current++;
    if (AlphanumComparator.isDigit(c)) {
      while (current < length) {
        c = text.charAt(current);
        if (!AlphanumComparator.isDigit(c)) {
          break;
        }
        chunk += c;
        current++;
      }
    } else {
      while (current < length) {
        c = text.charAt(current);
        if (AlphanumComparator.isDigit(c)) {
          break;
        }
        chunk += c;
        current++;
      }
    }
    return chunk;
  }

  /** Kotlin String.compareTo 的码元序（ArkTS 的 < 比较同序，这里显式写成差值便于逐项对账） */
  private static compareChunk(left: string, right: string): number {
    const len: number = Math.min(left.length, right.length);
    for (let i = 0; i < len; i++) {
      const diff: number = left.charCodeAt(i) - right.charCodeAt(i);
      if (diff !== 0) {
        return diff;
      }
    }
    return left.length - right.length;
  }

  private static isDigit(ch: string): boolean {
    return ch >= '0' && ch <= '9';
  }
}
