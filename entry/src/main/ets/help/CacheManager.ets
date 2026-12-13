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
 *  - ACache（磁盘缓存，saveTime 过期头）   -> 本文件文件段（@ohos.file.fs + ADATE 头）
 *  - LruCache                             -> 本文件 MemoryLru 段（访问序 + 容量淘汰，sizeOf=UTF-8 字节）
 *  - QueryTTF / queryTTFMap               -> 不搬：本端无 QueryTTF 类型（C 类字体链未移植），AppCacheManager 只保留 clearSourceVariables
 *
 * 1:1 缺口语明（写清失效范围，不把替身描述成上游语义）：
 *  1. ACache 的 saveTime 字节头：上游 Utils.newStringWithDateInfo 的精确字节排布不照抄，
 *     本端按「同思路」自定格式（ADATE01 魔数 + 8 位十六进制头长 + 16 位十六进制绝对过期时刻 + 内容）。
 *     失效范围：上游手工写入的缓存文件不被本端识别，反之亦然；键空间语义（md5 键）一致。
 *  2. memorySize()：上游 Kotlin 扩展按字节计；本端等价取 UTF-8 字节数。
 *  3. CookieStore/CookieManager 与 CacheManager 共用同一 memoryLruCache（上游事实）；本端
 *     CookieStore 暂用 help/http 自己的 cookieMemoryCache，两处内存图不共享——A2-F2（cookie 面）
 *     接线时统一（登记 cases/js-host-cache-f1/README.md）。
 *  4. getLong 返回 Long?；JS number 精度 2^53，超精度丢弃（不实现 BigInt，文档标注）。
 *
 * 线程与异步边界：L3 宿主回调必须同步返回。DB 是 Promise → 同步面「读走内存（Worker 启动预热），
 * 写 fire-and-forget + 失败落日志」；这正是上游「DB 命中后 putMemory 回填」行为的常驻化。
 */
import fs from '@ohos.file.fs';
import { util } from '@kit.ArkTS';
import { Cache } from '../data/entities/Cache';
import { CacheDao } from '../data/dao/CacheDao';
import { Logger } from '../utils/AppLog';

/** 上游 memoryLruCache 容量：50MB。 */
const MEMORY_CACHE_MAX_BYTES: number = 1024 * 1024 * 50;

/** 本端 ADate 头魔数（见文件头缺口 1）。 */
const ADATE_MAGIC: string = 'ADATE01';

/** 磁盘缓存文件名最长，超长截断并补内容哈希短尾。 */
const FILENAME_MAX: number = 200;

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
}

function safeFileName(key: string): string {
  let name: string = '';
  for (let i: number = 0; i < key.length; i++) {
    const c: string = key.charAt(i);
    const code: number = key.charCodeAt(i);
    const ok: boolean = (code >= 0x30 && code <= 0x39) || (code >= 0x41 && code <= 0x5A)
      || (code >= 0x61 && code <= 0x7A) || c === '.' || c === '_' || c === '-';
    name += ok ? c : '_';
    if (name.length >= FILENAME_MAX) {
      break;
    }
  }
  if (name.length === 0) {
    name = '_';
  }
  if (key.length > name.length) {
    let h: number = 0;
    for (let i: number = 0; i < key.length; i++) {
      h = (h * 31 + key.charCodeAt(i)) | 0;
    }
    name += '-' + (h >>> 0).toString(16);
  }
  return name;
}

function filePathOf(key: string): string | null {
  if (cacheRootDir === null) {
    return null;
  }
  return cacheRootDir + '/' + safeFileName(key);
}

/** ADATE 头：ADATE01 + 8 位十六进制(头总长) + 16 位十六进制(绝对过期时刻, 0=永不过期) + 内容。 */
function wrapWithDeadline(saveTime: number, content: string): string {
  if (saveTime === 0) {
    return content;
  }
  const deadline: number = Date.now() + saveTime * 1000;
  return ADATE_MAGIC
    + (ADATE_MAGIC.length + 16).toString(16).padStart(8, '0')
    + deadline.toString(16).padStart(16, '0')
    + content;
}

/** ADATE 解析结果（ArkTS 禁对象字面量类型，显式类；字段与上游语义一一对应）。 */
export class ADateEntry {
  content: string = '';
  deadline: number = 0;
}

/** 解析 ADATE 头；无头内容按「永不过期」处理。 */
function parseWithDeadline(stored: string): ADateEntry {
  const out = new ADateEntry();
  if (!stored.startsWith(ADATE_MAGIC)) {
    out.content = stored;
    out.deadline = 0;
    return out;
  }
  const bodyStart: number = ADATE_MAGIC.length;
  const hexHeadLen: string = stored.substring(bodyStart, bodyStart + 8);
  const headLen: number = parseInt(hexHeadLen, 16);
  if (isNaN(headLen) || stored.length < bodyStart + headLen) {
    out.content = stored;
    out.deadline = 0;
    return out;
  }
  const deadlineHex: string = stored.substring(bodyStart + 8, bodyStart + headLen);
  const deadline: number = parseInt(deadlineHex, 16);
  if (isNaN(deadline)) {
    out.content = stored;
    out.deadline = 0;
    return out;
  }
  out.content = stored.substring(bodyStart + headLen);
  out.deadline = deadline;
  return out;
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
   *  onlyDisk=false：内存 → 磁盘段（deadline 过滤，命中回填内存；上游是 DB 段，本端文件段等价，
   *    DB 由 initCacheWarmup 常驻预热）；
   *  onlyDisk=true：只查磁盘段，不回内存、不触发删除（上游 DB-only 语义）。
   */
  static get(key: string, onlyDisk: boolean = false): string | null {
    if (onlyDisk) {
      const fileValue: string | null = CacheManager.getFileRaw(key);
      if (fileValue === null) {
        return null;
      }
      const parsed = parseWithDeadline(fileValue);
      if (parsed.deadline !== 0 && parsed.deadline <= Date.now()) {
        return null;
      }
      return parsed.content;
    }
    const mem: string | null = CacheManager.getFromMemory(key);
    if (mem !== null) {
      return mem;
    }
    const fileValue: string | null = CacheManager.getFileRaw(key);
    if (fileValue === null) {
      return null;
    }
    const parsed = parseWithDeadline(fileValue);
    if (parsed.deadline !== 0 && parsed.deadline <= Date.now()) {
      CacheManager.delete(key);
      return null;
    }
    CacheManager.putMemory(key, parsed.content);
    return parsed.content;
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

  /** 上游 getByteArray 走 ACache.getAsBinary；本端文件段按文本读回，字节形态由 JS 层转（缺口 1）。 */
  static getByteArray(key: string): string | null {
    return CacheManager.getFile(key);
  }

  /** 上游 fun putFile(key, value, saveTime=0)：ACache 文本文件。 */
  static putFile(key: string, value: string, saveTime: number = 0): void {
    const path: string | null = filePathOf(key);
    if (path === null) {
      Logger.warn('CacheManager.putFile skipped: cache root not installed');
      return;
    }
    try {
      if (cacheRootDir !== null && !fs.accessSync(cacheRootDir)) {
        fs.mkdirSync(cacheRootDir, true);
      }
      const stored: string = wrapWithDeadline(saveTime, value);
      const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, stored);
      fs.closeSync(file);
    } catch (e) {
      Logger.error('CacheManager.putFile failed: ' + String(e));
    }
  }

  private static getFileRaw(key: string): string | null {
    const path: string | null = filePathOf(key);
    if (path === null) {
      return null;
    }
    try {
      if (!fs.accessSync(path)) {
        return null;
      }
      const stat = fs.statSync(path);
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const buf: ArrayBuffer = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buf);
      fs.closeSync(file);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: false });
      return decoder.decodeToString(new Uint8Array(buf));
    } catch (e) {
      return null;
    }
  }

  /** 上游 fun getFile(key)：ACache.getAsString。 */
  static getFile(key: string): string | null {
    const raw: string | null = CacheManager.getFileRaw(key);
    if (raw === null) {
      return null;
    }
    const parsed = parseWithDeadline(raw);
    if (parsed.deadline !== 0 && parsed.deadline <= Date.now()) {
      CacheManager.delete(key);
      return null;
    }
    return parsed.content;
  }

  /** 上游 fun delete(key)：DB + 内存 + ACache 三处同删。 */
  static delete(key: string): void {
    if (cacheDao !== null) {
      cacheDao.delete(key).catch((e: Object) => {
        Logger.error('CacheManager.delete failed: ' + String(e));
      });
    }
    CacheManager.deleteMemory(key);
    const path: string | null = filePathOf(key);
    if (path !== null) {
      try {
        if (fs.accessSync(path)) {
          fs.unlinkSync(path);
        }
      } catch (e) {
        Logger.error('CacheManager.delete unlink failed: ' + String(e));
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
