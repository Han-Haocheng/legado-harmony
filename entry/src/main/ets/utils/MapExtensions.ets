/**
 * 上游 utils/MapExtensions.kt（32 行）1:1 落地。
 *
 *  - has / get：按 `key.equals(item.key, ignoreCase)` 扫描，ignoreCase 默认 false；
 *    Java String.equals(ignoreCase) 是逐 char 的 toUpperCase → toLowerCase 比较，这里逐 UTF-16 code unit 复刻。
 *  - getOrPutLimit：先查 containsKey（命中直接返回已存值，不调 defaultValue）；未命中才调 defaultValue()，
 *    且仅在 size < maxSize 时 put（未存入时仍返回新算的值）——顺序与上游一致。
 *
 * 类型映射：Kotlin HashMap<String, *> / HashMap<String, T> → ArkTS Map<string, V>；
 * ArkTS 无扩展函数，接收者作首参（仓内 replaceMapped 等同类约定）。
 *
 * 边界：多个键仅大小写不同（ignoreCase 命中多行）时结果取决于迭代顺序——JVM HashMap 与 JS Map 顺序不同，
 * 该输入不在 golden 矩阵（矩阵中每个 Map 至多一个 ignoreCase 命中键）；
 * 特殊 Unicode 大小写折叠（İ、ß、代理对）未逐字复刻，矩阵只覆盖 ASCII 与简单 Latin-1。
 */
function equalsIgnoreCase(left: string, right: string): boolean {
  if (left.length !== right.length) {
    return false;
  }
  for (let i: number = 0; i < left.length; i++) {
    const c1: number = left.charCodeAt(i);
    const c2: number = right.charCodeAt(i);
    if (c1 === c2) {
      continue;
    }
    const upper1: string = String.fromCharCode(c1).toUpperCase();
    const upper2: string = String.fromCharCode(c2).toUpperCase();
    if (upper1 === upper2) {
      continue;
    }
    if (upper1.toLowerCase() === upper2.toLowerCase()) {
      continue;
    }
    return false;
  }
  return true;
}

function equalsKey(left: string, right: string, ignoreCase: boolean): boolean {
  if (!ignoreCase) {
    return left === right;
  }
  return equalsIgnoreCase(left, right);
}

export function has<V>(map: Map<string, V>, key: string, ignoreCase: boolean = false): boolean {
  for (const entry of map.entries()) {
    if (equalsKey(key, entry[0], ignoreCase)) {
      return true;
    }
  }
  return false;
}

export function get<V>(map: Map<string, V>, key: string, ignoreCase: boolean = false): V | null {
  for (const entry of map.entries()) {
    if (equalsKey(key, entry[0], ignoreCase)) {
      return entry[1];
    }
  }
  return null;
}

export function getOrPutLimit<K, V>(map: Map<K, V>, key: K, maxSize: number, defaultValue: () => V): V {
  if (map.has(key)) {
    return map.get(key) as V;
  }
  const value: V = defaultValue();
  if (map.size < maxSize) {
    map.set(key, value);
  }
  return value;
}
