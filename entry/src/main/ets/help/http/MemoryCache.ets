/**
 * 上游 help/CacheManager.kt 中「内存 LruCache」部分的等价切片。
 *
 * 为什么在这里复制一份而不是 import help/CacheManager：
 *  - 上游 CookieManager / CookieStore 用的只有三个方法（putMemory / getFromMemory / deleteMemory），
 *    键形如 `<domain>_cookie`、`<domain>_session_cookie`、`<domain>_cookieJar`；
 *  - 鸿蒙端 help/CacheManager.ets 归 help/ 根域（不在本层文件域内），本层先自带同语义实现，
 *    等 help/CacheManager.ets 落地后把 import 换过去即可（接口已按它的签名裁剪）。
 *
 * 语义与上游一致：LRU，按 value.toString().memorySize() 估算体积，超过 50MB 淘汰最久未用。
 */
export class MemoryCache {
  private readonly maxSizeBytes: number;
  private readonly entries: Map<string, string> = new Map<string, string>();
  private sizeBytes: number = 0;

  constructor(maxSizeBytes: number = 50 * 1024 * 1024) {
    this.maxSizeBytes = maxSizeBytes;
  }

  /** 上游 CacheManager.putMemory(key, value)（值统一按 String 存，cookie 场景本来就都是串） */
  putMemory(key: string, value: string): void {
    const existing: string | undefined = this.entries.get(key);
    if (existing !== undefined) {
      this.sizeBytes -= memorySize(existing);
      this.entries.delete(key);
    }
    this.entries.set(key, value);
    this.sizeBytes += memorySize(value);
    this.trim();
  }

  /** 上游 CacheManager.getFromMemory(key): Any? */
  getFromMemory(key: string): string | null {
    const value: string | undefined = this.entries.get(key);
    if (value === undefined) {
      return null;
    }
    // LruCache 语义：命中即续到队尾
    this.entries.delete(key);
    this.entries.set(key, value);
    return value;
  }

  /** 上游 CacheManager.deleteMemory(key) */
  deleteMemory(key: string): void {
    const existing: string | undefined = this.entries.get(key);
    if (existing === undefined) {
      return;
    }
    this.sizeBytes -= memorySize(existing);
    this.entries.delete(key);
  }

  /** 上游 CacheManager.clearSourceVariables 之外没有全清接口；这里补一个仅供测试/登出使用 */
  clear(): void {
    this.entries.clear();
    this.sizeBytes = 0;
  }

  size(): number {
    return this.sizeBytes;
  }

  private trim(): void {
    const keys: string[] = Array.from(this.entries.keys());
    let index: number = 0;
    while (this.sizeBytes > this.maxSizeBytes && index < keys.length) {
      const key: string = keys[index];
      index++;
      const value: string | undefined = this.entries.get(key);
      if (value === undefined) {
        continue;
      }
      this.sizeBytes -= memorySize(value);
      this.entries.delete(key);
    }
  }
}

/** 上游 utils/memorySize：字符串按 UTF-8 字节数 + 对象头近似（这里取 UTF-8 字节数 * 2） */
function memorySize(value: string): number {
  let bytes: number = 0;
  for (let i = 0; i < value.length; i++) {
    const code: number = value.charCodeAt(i);
    bytes += code < 0x80 ? 1 : (code < 0x800 ? 2 : 3);
  }
  return bytes * 2;
}

/** 进程内共享实例（对应上游 object CacheManager 的 memoryLruCache） */
export const cookieMemoryCache: MemoryCache = new MemoryCache();
