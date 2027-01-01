/**
 * CacheManager — 上游 help/CacheManager.kt 的数据面对应物（CacheManager + AppCacheManager + WebCacheManager）。
 *
 * 上游结构（app/src/main/java/io/legado/app/help/CacheManager.kt，205 行）：
 *  - memoryLruCache：LruCache<String, Any>(50MB)，sizeOf = value.toString().memorySize()
 *  - AppCacheManager：QueryTTF 专用 LRU + clearSourceVariables（只清 v_/userInfo_/loginHeader_/sourceVariable_ 前缀）
 *  - CacheManager：put/get/get(onlyDisk)/getInt/getLong/getDouble/getFloat/getByteArray/
 *                  putFile/getFile/delete/putMemory/getFromMemory/deleteMemory
 *  - WebCacheManager：同一批方法的 @JavascriptInterface 同步门面（JS bindings["cache"] 的可见面）
 *
 * 上游依赖 → 本端对应：
 *  - appDb.cacheDao（Room 同步）          -> data/dao/CacheDao（Promise 形态，见 installCacheManagerDao）
 *  - ACache（磁盘缓存，saveTime 过期头）   -> utils/ACache.ets（1:1：key.hashCode() 文件名 + 原样日期头；
 *    2027-01-02 #686 收口：本文件原 ADATE01/safeFileName 私有文件段删除，改走 ACache.getByDir）
 *  - LruCache                             -> 本文件 MemoryLru 段（访问序 + 容量淘汰，sizeOf=UTF-8 字节）
 *  - QueryTTF / queryTTFMap               -> 不搬：本端无 QueryTTF 类型（C 类字体链未移植），AppCacheManager 只保留 clearSourceVariables
 *
 * 1:1 缺口语明（写清失效范围，不把替身描述成上游语义）：
 *  1. ACache 文件段字节头已与上游逐字节一致（<13 位毫秒>-<秒> + 空格；见 utils/ACache.ets）；
 *     失效范围：上游 ACache 的 Bitmap/Drawable/Serializable 重载以字节透传承载，跨端读取这些类型仍需调用方编解码。
 *  2. memorySize()：上游 Kotlin 扩展按字节计；本端等价取 UTF-8 字节数。
 *  3. CookieStore/CookieManager 与 CacheManager 共用同一 memoryLruCache（上游事实）；本端
 *     CookieStore 暂用 help/http 自己的 cookieMemoryCache，两处内存图不共享——A2-F2（cookie 面）
 *     接线时统一（登记 cases/js-host-cache-f1/README.md）。
 *  4. getLong 返回 Long?；JS number 精度 2^53，超精度丢弃（不实现 BigInt，文档标注）。
 *
 * 线程与异步边界：L3 宿主回调必须同步返回。DB 是 Promise → 同步面「读走内存（Worker 启动预热），
 * 写 fire-and-forget + 失败落日志」；这正是上游「DB 命中后 putMemory 回填」行为的常驻化。
 */
import { util } from '@kit.ArkTS';
import { ACache } from '../utils/ACache';
import { Cache } from '../data/entities/Cache';
import { CacheDao } from '../data/dao/CacheDao';
import { Logger } from '../utils/AppLog';

/** 上游 memoryLruCache 容量：50MB。 */
const MEMORY_CACHE_MAX_BYTES: number = 1024 * 1024 * 50;

/** ACache 实例缓存（cacheRootDir 变更后清空，下次 getFileCache 重建）。 */
let fileCache: ACache | null = null;

/** 内存 LRU（访问序）：Map 保插入序，get/put 刷新到尾部，超容量从最旧端淘汰。 */
class MemoryLru {
  private readonly map: Map<string, string> = new Map<string, string>();
  private totalBytes: number = 0;

  /** 上游 value.toString().memorySize() 的等价口径：UTF-8 字节数。 */
  private static sizeOf(value: string): number {
    let bytes: number = 0;
    for (let i: number = 0; i < value.length; i++) {
      const c: number = value.charCodeAt(i);
      if (c < 0x80) {
        bytes += 1;
      } else if (c < 0x800) {
        bytes += 2;
      } else if (c >= 0xD800 && c <= 0xDBFF) {
        bytes += 4;
        i++;
      } else {
        bytes += 3;
      }
    }
    return bytes;
  }

  get(key: string): string | null {
    const v: string | undefined = this.map.get(key);
    if (v === undefined) {
      return null;
    }
    this.map.delete(key);
    this.map.set(key, v);
    return v;
  }

  put(key: string, value: string): void {
    const old: string | undefined = this.map.get(key);
    if (old !== undefined) {
      this.totalBytes -= MemoryLru.sizeOf(old);
      this.map.delete(key);
    }
    this.map.set(key, value);
    this.totalBytes += MemoryLru.sizeOf(value);
    while (this.totalBytes > MEMORY_CACHE_MAX_BYTES && this.map.size > 1) {
      const oldestKey: string | undefined = this.map.keys().next().value;
      if (oldestKey === undefined) {
        break;
      }
      const oldest: string | undefined = this.map.get(oldestKey);
      if (oldest !== undefined) {
        this.totalBytes -= MemoryLru.sizeOf(oldest);
      }
      this.map.delete(oldestKey);
    }
  }

  remove(key: string): void {
    const old: string | undefined = this.map.get(key);
    if (old !== undefined) {
      this.totalBytes -= MemoryLru.sizeOf(old);
      this.map.delete(key);
    }
  }

  keys(): string[] {
    return Array.from(this.map.keys());
  }
}

/** 上游 private val memoryLruCache。 */
const memoryLruCache: MemoryLru = new MemoryLru();

/** DB 注入（上游 appDb.cacheDao 全局等价物）；未注入时 DB 读写跳过、内存/文件段仍可用。 */
let cacheDao: CacheDao | null = null;

export function installCacheManagerDao(dao: CacheDao): void {
  cacheDao = dao;
}

/** 磁盘缓存根目录注入（上游 ACache.get() 的 cacheDir 等价物）；未注入时文件段 no-op。 */
let cacheRootDir: string | null = null;

export function installCacheRoot(dir: string): void {
  cacheRootDir = dir;
  fileCache = null;
}

/** 文件段 = utils/ACache.ets 的 canonical 实例（目录 <cacheRoot>/ACache，与上游 ACache.get() 子目录同名）。 */
function getFileCache(): ACache | null {
  if (cacheRootDir === null) {
    return null;
  }
  if (fileCache === null) {
    fileCache = ACache.getByDir(cacheRootDir + '/ACache');
  }
  return fileCache;
}

export class CacheManager {
  /**
   * 上游 fun put(key, value, saveTime=0)：ByteArray 走 ACache，其余 toString 后
   * 内存 + DB（deadline = saveTime==0 ? 0 : now + saveTime*1000）。内存存原值（上游 LruCache 不过期），
   * 过期判定只在 DB 读取路径（上游 CacheManager.get 的 Room SQL where deadline=0 or deadline>now）。
   * 本端 JS 面只传字符串（上游 JS 侧 value 也以字符串为主）。
   */
  static put(key: string, value: string, saveTime: number = 0): void {
    CacheManager.putMemory(key, value);
    const deadline: number = saveTime === 0 ? 0 : Date.now() + saveTime * 1000;
    const row = new Cache();
    row.key = key;
    row.value = value;
    row.deadline = deadline;
    if (cacheDao !== null) {
      cacheDao.insert(row).catch((e: Object) => {
        Logger.error('CacheManager.put insert failed: ' + String(e));
      });
    }
  }

  /** 上游 fun putMemory(key, value)：只进内存。 */
  static putMemory(key: string, value: string): void {
    memoryLruCache.put(key, value);
  }

  /** 上游 fun getFromMemory(key)。 */
  static getFromMemory(key: string): string | null {
    return memoryLruCache.get(key);
  }

  /** 上游 fun deleteMemory(key)。 */
  static deleteMemory(key: string): void {
    memoryLruCache.remove(key);
  }

  /**
   * 上游 get(key) 与 get(key, onlyDisk) 两个重载在 ArkTS 里合并为可选参（JS 类语义下同名方法
   * 会互相覆盖，两份定义必死循环——AGENTS §4「重载→可选参」教训）。行为逐字对齐：
   *  onlyDisk=false：内存 → 磁盘段（ACache.getAsString，命中回填内存；上游是 DB 段，本端文件段等价，
   *    DB 由 initCacheWarmup 常驻预热）；
   *  onlyDisk=true：只查磁盘段，不回内存、不触发删除（上游 DB-only 语义）。
   */
  static get(key: string, onlyDisk: boolean = false): string | null {
    if (onlyDisk) {
      const cache: ACache | null = getFileCache();
      if (cache === null) {
        return null;
      }
      return cache.getAsString(key);
    }
    const mem: string | null = CacheManager.getFromMemory(key);
    if (mem !== null) {
      return mem;
    }
    const cache: ACache | null = getFileCache();
    if (cache === null) {
      return null;
    }
    const fileValue: string | null = cache.getAsString(key);
    if (fileValue === null) {
      return null;
    }
    CacheManager.putMemory(key, fileValue);
    return fileValue;
  }

  /** Worker 启动时由宿主调用：把 DB 里未过期的键预热进内存（上游按需查 DB 的等价替代）。 */
  static initCacheWarmup(keys: string[]): void {
    const dao = cacheDao;
    if (dao === null) {
      return;
    }
    const now: number = Date.now();
    for (const key of keys) {
      dao.getValue(key, now).then((value: string | null) => {
        if (value !== null) {
          CacheManager.putMemory(key, value);
        }
      }).catch((e: Object) => {
        Logger.error('CacheManager warmup failed: ' + String(e));
      });
    }
  }

  static getInt(key: string): number | null {
    // 上游 = 内存 Int/Long/Double 实例快路径（JS 可达面值恒为字符串，快路径不可达）
    // + get(key, true) DB 解析；本端等价：字符串段（内存优先）解析（缺口 3，case README 登记）。
    const v: string | null = CacheManager.get(key);
    if (v === null) {
      return null;
    }
    const n: number = parseInt(v, 10);
    return isNaN(n) ? null : n;
  }

  static getLong(key: string): number | null {
    // 上游 = 内存 Int/Long/Double 实例快路径（JS 可达面值恒为字符串，快路径不可达）
    // + get(key, true) DB 解析；本端等价：字符串段（内存优先）解析（缺口 3，case README 登记）。
    const v: string | null = CacheManager.get(key);
    if (v === null) {
      return null;
    }
    const n: number = parseInt(v, 10);
    return isNaN(n) ? null : n;
  }

  static getDouble(key: string): number | null {
    // 上游 = 内存 Int/Long/Double 实例快路径（JS 可达面值恒为字符串，快路径不可达）
    // + get(key, true) DB 解析；本端等价：字符串段（内存优先）解析（缺口 3，case README 登记）。
    const v: string | null = CacheManager.get(key);
    if (v === null) {
      return null;
    }
    const n: number = parseFloat(v);
    return isNaN(n) ? null : n;
  }

  static getFloat(key: string): number | null {
    // 上游 Float? 与 Double? 在 JS number（双精度）下同值，委托 getDouble。
    return CacheManager.getDouble(key);
  }

  /** 上游 getByteArray 走 ACache.getAsBinary；本端返回 UTF-8 文本解码（JS 面可传字符串）。 */
  static getByteArray(key: string): string | null {
    const cache: ACache | null = getFileCache();
    if (cache === null) {
      return null;
    }
    const bytes: Uint8Array | null = cache.getAsBinary(key);
    if (bytes === null) {
      return null;
    }
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: false });
    return decoder.decodeToString(bytes);
  }

  /** 上游 fun putFile(key, value, saveTime=0)：ACache 文本文件。 */
  static putFile(key: string, value: string, saveTime: number = 0): void {
    const cache: ACache | null = getFileCache();
    if (cache === null) {
      Logger.warn('CacheManager.putFile skipped: cache root not installed');
      return;
    }
    try {
      cache.put(key, value, saveTime);
    } catch (e) {
      Logger.error('CacheManager.putFile failed: ' + String(e));
    }
  }

  /** 上游 fun getFile(key)：ACache.getAsString。 */
  static getFile(key: string): string | null {
    const cache: ACache | null = getFileCache();
    if (cache === null) {
      return null;
    }
    return cache.getAsString(key);
  }

  /** 上游 fun delete(key)：DB + 内存 + ACache 三处同删。 */
  static delete(key: string): void {
    if (cacheDao !== null) {
      cacheDao.delete(key).catch((e: Object) => {
        Logger.error('CacheManager.delete failed: ' + String(e));
      });
    }
    CacheManager.deleteMemory(key);
    const cache: ACache | null = getFileCache();
    if (cache !== null) {
      try {
        cache.remove(key);
      } catch (e) {
        Logger.error('CacheManager.delete remove failed: ' + String(e));
      }
    }
  }
}

/**
 * AppCacheManager — 上游同名对象的 1:1 缺口版：QueryTTF 段不搬（本端无 QueryTTF 类型），
 * clearSourceVariables 的键前缀与上游逐字一致。
 */
export class AppCacheManager {
  /** 上游 clearSourceVariables：只清 v_/userInfo_/loginHeader_/sourceVariable_ 前缀。 */
  static clearSourceVariables(): void {
    for (const key of memoryLruCache.keys()) {
      if (key.startsWith('v_') || key.startsWith('userInfo_')
        || key.startsWith('loginHeader_') || key.startsWith('sourceVariable_')) {
        memoryLruCache.remove(key);
      }
    }
  }
}

/**
 * WebCacheManager — 上游同名对象的同步门面（JS bindings["cache"] 的可见面，方法名逐字对齐；
 * @JavascriptInterface 注解按平台约束不搬——本端无 WebView 注入机制）。
 */
export class WebCacheManager {
  static put(key: string, value: string, saveTime: number = 0): void {
    CacheManager.put(key, value, saveTime);
  }

  static putMemory(key: string, value: string): void {
    memoryLruCache.put(key, value);
  }

  static getFromMemory(key: string): string | null {
    return memoryLruCache.get(key);
  }

  static deleteMemory(key: string): void {
    memoryLruCache.remove(key);
  }

  /** 上游两个 get 重载合并为可选参（同 CacheManager.get 注释）。 */
  static get(key: string, onlyDisk: boolean = false): string | null {
    return CacheManager.get(key, onlyDisk);
  }

  static putFile(key: string, value: string, saveTime: number = 0): void {
    CacheManager.putFile(key, value, saveTime);
  }

  static getFile(key: string): string | null {
    return CacheManager.getFile(key);
  }

  static delete(key: string): void {
    CacheManager.delete(key);
  }
}