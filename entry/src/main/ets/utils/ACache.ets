/**
 * 上游 utils/ACache.kt（783 行）1:1 落地：本地磁盘缓存（字符串/JSON/字节/位图/可序列化，过期头，容量淘汰）。
 *
 * 平台边界（B 档平台替身，登记见 docs/known-deviations.md 与 cases/utils-u6-network-cache-log-thread/README.md）：
 *  - java.io.File → 路径字符串 + @kit.CoreFileKit fileIo（同步 API）；文件名仍是 `key.hashCode().toString()`
 *    （javaStringHashCode 按 Java 32 位溢出语义复刻）；原始 46 行日期头 `<13 位毫秒>-<秒> ` 逐字节一致，
 *    可与上游缓存文件互通（不再用 help/CacheManager 旧 ADATE01 头）。
 *  - android.os.Process.myPid() → registerPidProvider（默认 "0"，构成 mInstanceMap 键后缀）。
 *  - splitties.init.appCtx.cacheDir / filesDir → registerAppCacheDirs 注入；未注册时 ACache.get() 显式抛错。
 *  - 计算 cacheSize/cacheCount 的 Thread → 构造时同步扫描（失效范围：大目录冷启动一次同步 IO）。
 *  - android.graphics.Bitmap/Drawable + java.io.Serializable 序列化 → 字节透传：putBitmap/putDrawable/putSerializable
 *    只负责按 ACache 字节/过期头存取，PNG 编解码与 Java 对象序列化由调用方负责（本端无 Java 序列化）；
 *    getAsBitmap/getAsDrawable/getAsObject 返回 Uint8Array。失效范围：跨端读上游 Bitmap/Serializable 文件时
 *    内容不再按 PNG/Java 序列化格式解释。
 *  - org.json.JSONObject/JSONArray → Record<string, Object>/Object[] + JSON.parse/JSON.stringify（紧凑格式）。
 *  - DebugLog.i / printOnDebug → utils/AppLog.ets#Logger.error（日志措辞不同，异常仍吞掉返回 null/false）。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { Logger } from './AppLog';

export class ACacheDirs {
  cacheDir: string = '';
  filesDir: string = '';
}

let appDirsProvider: (() => ACacheDirs) | null = null;
let pidProvider: (() => string) | null = null;

/** 宿主注入 cacheDir/filesDir（上游 appCtx.cacheDir / appCtx.filesDir）；null 还原未注册（get() 抛错）。 */
export function registerAppCacheDirs(provider: (() => ACacheDirs) | null): void {
  appDirsProvider = provider;
}

/** 宿主/测试注入进程号（上游 android.os.Process.myPid）；null 还原 "0"。 */
export function registerPidProvider(provider: (() => string) | null): void {
  pidProvider = provider;
}

function fileExists(path: string): boolean {
  try {
    return fs.accessSync(path);
  } catch (e) {
    return false;
  }
}

function deleteFileQuiet(path: string): boolean {
  try {
    fs.unlinkSync(path);
    return true;
  } catch (e) {
    return false;
  }
}

function writeCacheText(path: string, content: string): void {
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(file.fd, content);
  } finally {
    fs.closeSync(file);
  }
}

function readCacheText(path: string): string {
  return fs.readTextSync(path);
}

function toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  const copy: Uint8Array = new Uint8Array(bytes.length);
  copy.set(bytes);
  return copy.buffer;
}

function writeCacheBytes(path: string, bytes: Uint8Array): void {
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    fs.writeSync(file.fd, toArrayBuffer(bytes));
  } finally {
    fs.closeSync(file);
  }
}

function readCacheBytes(path: string): Uint8Array {
  const size: number = fs.statSync(path).size;
  if (size <= 0) {
    return new Uint8Array(0);
  }
  const buffer: ArrayBuffer = new ArrayBuffer(size);
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
  try {
    const readLen: number = fs.readSync(file.fd, buffer);
    const view: Uint8Array = new Uint8Array(buffer);
    return view.slice(0, readLen);
  } finally {
    fs.closeSync(file);
  }
}

/** Java String.hashCode()：h = 31*h + char，32 位补码溢出。 */
export function javaStringHashCode(key: string): number {
  let h: number = 0;
  for (let i: number = 0; i < key.length; i++) {
    h = (h * 31 + key.charCodeAt(i)) | 0;
  }
  return h;
}

/** Java String.getBytes(UTF_8) 的等价编码（未配对代理项按 Java 编码器替换为 '?' = 0x3F）。 */
function utf8Bytes(value: string): Uint8Array {
  const out: number[] = [];
  for (let i: number = 0; i < value.length; i++) {
    const code: number = value.charCodeAt(i);
    if (code < 0x80) {
      out.push(code);
    } else if (code < 0x800) {
      out.push(0xC0 | (code >> 6));
      out.push(0x80 | (code & 0x3f));
    } else if (code >= 0xD800 && code <= 0xDBFF) {
      const next: number = i + 1 < value.length ? value.charCodeAt(i + 1) : 0;
      if (next >= 0xDC00 && next <= 0xDFFF) {
        const cp: number = ((code - 0xD800) << 10) + (next - 0xDC00) + 0x10000;
        out.push(0xF0 | (cp >> 18));
        out.push(0x80 | ((cp >> 12) & 0x3f));
        out.push(0x80 | ((cp >> 6) & 0x3f));
        out.push(0x80 | (cp & 0x3f));
        i++;
      } else {
        out.push(0x3F);
      }
    } else if (code >= 0xDC00 && code <= 0xDFFF) {
      out.push(0x3F);
    } else {
      out.push(0xE0 | (code >> 12));
      out.push(0x80 | ((code >> 6) & 0x3f));
      out.push(0x80 | (code & 0x3f));
    }
  }
  return new Uint8Array(out);
}

function asciiString(data: Uint8Array): string {
  let out: string = '';
  for (let i: number = 0; i < data.length; i++) {
    out += String.fromCharCode(data[i]);
  }
  return out;
}

/** 上游 ACache.Utils（private object Utils，mSeparator = ' '）。 */
class ACacheUtils {
  static readonly mSeparator: string = ' ';

  static isDueText(str: string): boolean {
    return ACacheUtils.isDueBytes(utf8Bytes(str));
  }

  static isDueBytes(data: Uint8Array): boolean {
    try {
      const text: string[] | null = ACacheUtils.getDateInfoFromDate(data);
      if (text !== null && text.length === 2) {
        let saveTimeStr: string = text[0];
        while (saveTimeStr.startsWith('0')) {
          saveTimeStr = saveTimeStr.substring(1);
        }
        const saveTime: number = parseLongStrict(saveTimeStr);
        const deleteAfter: number = parseLongStrict(text[1]);
        if (Date.now() > saveTime + deleteAfter * 1000) {
          return true;
        }
      }
    } catch (e) {
      // 上游 catch 后 printOnDebug（调试才打）；本端静默
    }
    return false;
  }

  static newStringWithDateInfo(second: number, strInfo: string): string {
    return ACacheUtils.createDateInfo(second) + strInfo;
  }

  static newByteArrayWithDateInfo(second: number, data2: Uint8Array): Uint8Array {
    const data1: Uint8Array = utf8Bytes(ACacheUtils.createDateInfo(second));
    const retData: Uint8Array = new Uint8Array(data1.length + data2.length);
    retData.set(data1, 0);
    retData.set(data2, data1.length);
    return retData;
  }

  static clearDateInfoText(strInfo: string | null): string | null {
    if (strInfo === null) {
      return null;
    }
    if (ACacheUtils.hasDateInfo(utf8Bytes(strInfo))) {
      return strInfo.substring(strInfo.indexOf(ACacheUtils.mSeparator) + 1);
    }
    return strInfo;
  }

  static clearDateInfoBytes(data: Uint8Array): Uint8Array {
    if (ACacheUtils.hasDateInfo(data)) {
      return ACacheUtils.copyOfRange(data, ACacheUtils.indexOf(data, ACacheUtils.mSeparator) + 1, data.length);
    }
    return data;
  }

  static hasDateInfo(data: Uint8Array | null): boolean {
    return data !== null && data.length > 15 && data[13] === 0x2d
      && ACacheUtils.indexOf(data, ACacheUtils.mSeparator) > 14;
  }

  static getDateInfoFromDate(data: Uint8Array): string[] | null {
    if (ACacheUtils.hasDateInfo(data)) {
      const saveDate: string = asciiString(ACacheUtils.copyOfRange(data, 0, 13));
      const deleteAfter: string = asciiString(
        ACacheUtils.copyOfRange(data, 14, ACacheUtils.indexOf(data, ACacheUtils.mSeparator)));
      return [saveDate, deleteAfter];
    }
    return null;
  }

  static indexOf(data: Uint8Array, c: string): number {
    const target: number = c.charCodeAt(0);
    for (let i: number = 0; i < data.length; i++) {
      if (data[i] === target) {
        return i;
      }
    }
    return -1;
  }

  static copyOfRange(original: Uint8Array, from: number, to: number): Uint8Array {
    const newLength: number = to - from;
    if (newLength < 0) {
      throw new Error(from.toString() + ' > ' + to.toString());
    }
    const copy: Uint8Array = new Uint8Array(newLength);
    const available: number = Math.min(original.length - from, newLength);
    for (let i: number = 0; i < available; i++) {
      if (from + i >= 0 && from + i < original.length) {
        copy[i] = original[from + i];
      }
    }
    return copy;
  }

  static createDateInfo(second: number): string {
    let currentTime: string = Date.now().toString();
    while (currentTime.length < 13) {
      currentTime = '0' + currentTime;
    }
    return currentTime + '-' + second.toString() + ACacheUtils.mSeparator;
  }
}

/** Java Long.valueOf 的严格版：非纯数字（含空串）抛错（isDue 的 catch 据此回 false）。 */
function parseLongStrict(text: string): number {
  if (text.length === 0) {
    throw new Error('NumberFormatException: empty');
  }
  for (let i: number = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code < 0x30 || code > 0x39) {
      throw new Error('NumberFormatException: ' + text);
    }
  }
  return Number(text);
}

/** 上游 ACacheManager（缓存容量/条数淘汰 + 最近使用时间表）。 */
export class ACacheManager {
  private readonly cacheDir: string;
  private readonly sizeLimit: number;
  private readonly countLimit: number;
  private cacheSize: number = 0;
  private cacheCount: number = 0;
  private readonly lastUsageDates: Map<string, number> = new Map<string, number>();

  constructor(cacheDir: string, sizeLimit: number, countLimit: number) {
    this.cacheDir = cacheDir;
    this.sizeLimit = sizeLimit;
    this.countLimit = countLimit;
    this.calculateCacheSizeAndCacheCount();
  }

  private calculateCacheSizeAndCacheCount(): void {
    try {
      let size: number = 0;
      let count: number = 0;
      const cachedFiles: string[] = listDirFiles(this.cacheDir);
      for (let i: number = 0; i < cachedFiles.length; i++) {
        const cachedFile: string = cachedFiles[i];
        size += this.calculateSize(cachedFile);
        count += 1;
        let modified: number = 0;
        try {
          modified = fs.statSync(cachedFile).mtime * 1000;
        } catch (e) {
          modified = 0;
        }
        this.lastUsageDates.set(cachedFile, modified);
      }
      this.cacheSize = size;
      this.cacheCount = count;
    } catch (e) {
      Logger.error('ACache calculateCacheSizeAndCacheCount failed: ' + String(e));
    }
  }

  put(filePath: string): void {
    try {
      let curCacheCount: number = this.cacheCount;
      while (curCacheCount + 1 > this.countLimit) {
        const freedSize: number = this.removeNext();
        this.cacheSize = this.cacheSize - freedSize;
        curCacheCount = this.cacheCount - 1;
        this.cacheCount = curCacheCount;
      }
      this.cacheCount += 1;
      const valueSize: number = this.calculateSize(filePath);
      let curCacheSize: number = this.cacheSize;
      while (curCacheSize + valueSize > this.sizeLimit) {
        const freedSize: number = this.removeNext();
        curCacheSize = this.cacheSize - freedSize;
        this.cacheSize = curCacheSize;
      }
      this.cacheSize += valueSize;
      const currentTime: number = Date.now();
      this.lastUsageDates.set(filePath, currentTime);
    } catch (e) {
      Logger.error('ACache manager put failed: ' + String(e));
    }
  }

  get(key: string): string {
    const filePath: string = this.newFile(key);
    const currentTime: number = Date.now();
    this.lastUsageDates.set(filePath, currentTime);
    return filePath;
  }

  newFile(key: string): string {
    return this.cacheDir + '/' + javaStringHashCode(key).toString();
  }

  remove(key: string): boolean {
    const filePath: string = this.get(key);
    return deleteFileQuiet(filePath);
  }

  clear(): void {
    try {
      this.lastUsageDates.clear();
      this.cacheSize = 0;
      const files: string[] = listDirFiles(this.cacheDir);
      for (let i: number = 0; i < files.length; i++) {
        deleteFileQuiet(files[i]);
      }
    } catch (e) {
      Logger.error('ACache manager clear failed: ' + String(e));
    }
  }

  private removeNext(): number {
    try {
      if (this.lastUsageDates.size === 0) {
        return 0;
      }
      let oldestUsage: number = 0;
      let mostLongUsedFile: string | null = null;
      const entries: string[] = [];
      this.lastUsageDates.forEach((_value: number, key: string) => {
        entries.push(key);
      });
      for (let i: number = 0; i < entries.length; i++) {
        const key: string = entries[i];
        const lastValueUsage: number | undefined = this.lastUsageDates.get(key);
        if (lastValueUsage === undefined) {
          continue;
        }
        if (mostLongUsedFile === null || lastValueUsage < oldestUsage) {
          oldestUsage = lastValueUsage;
          mostLongUsedFile = key;
        }
      }
      let fileSize: number = 0;
      if (mostLongUsedFile !== null) {
        fileSize = this.calculateSize(mostLongUsedFile);
        if (deleteFileQuiet(mostLongUsedFile)) {
          this.lastUsageDates.delete(mostLongUsedFile);
        }
      }
      return fileSize;
    } catch (e) {
      Logger.error('ACache removeNext failed: ' + String(e));
      return 0;
    }
  }

  private calculateSize(filePath: string): number {
    try {
      return fs.statSync(filePath).size;
    } catch (e) {
      return 0;
    }
  }
}

function listDirFiles(dir: string): string[] {
  try {
    const names: string[] = fs.listFileSync(dir);
    const out: string[] = [];
    for (let i: number = 0; i < names.length; i++) {
      out.push(dir + '/' + names[i]);
    }
    return out;
  } catch (e) {
    return [];
  }
}

/** 上游 class ACache（private constructor(cacheDir: File, max_size: Long, max_count: Int)）。 */
export class ACache {
  static readonly TIME_HOUR: number = 60 * 60;
  static readonly TIME_DAY: number = ACache.TIME_HOUR * 24;
  private static readonly MAX_SIZE: number = 1000 * 1000 * 50;
  private static readonly MAX_COUNT: number = 2147483647;
  private static readonly mInstanceMap: Map<string, ACache> = new Map<string, ACache>();
  private mCache: ACacheManager | null = null;

  /** 上游 get(cacheName="ACache", maxSize, maxCount, cacheDir=true)：appCtx.cacheDir / filesDir 经 provider。 */
  static get(cacheName: string = 'ACache', maxSize: number = ACache.MAX_SIZE,
    maxCount: number = ACache.MAX_COUNT, useCacheDir: boolean = true): ACache {
    const provider = appDirsProvider;
    if (provider === null) {
      throw new Error('ACache.get: app cacheDir/filesDir provider 未注册（上游 splitties.init.appCtx）');
    }
    const dirs: ACacheDirs = provider();
    const root: string = useCacheDir ? dirs.cacheDir : dirs.filesDir;
    return ACache.getByDir(root + '/' + cacheName, maxSize, maxCount);
  }

  /** 上游 get(cacheDir: File, maxSize, maxCount)：File 重载拆名为 getByDir（路径字符串）。 */
  static getByDir(dirPath: string, maxSize: number = ACache.MAX_SIZE,
    maxCount: number = ACache.MAX_COUNT): ACache {
    const mapKey: string = dirPath + '_' + ACache.myPid();
    let manager: ACache | undefined = ACache.mInstanceMap.get(mapKey);
    if (manager === undefined) {
      manager = new ACache(dirPath, maxSize, maxCount);
      ACache.mInstanceMap.set(mapKey, manager);
    }
    return manager;
  }

  private static myPid(): string {
    return '_' + (pidProvider !== null ? pidProvider() : '0');
  }

  private constructor(cacheDir: string, maxSize: number, maxCount: number) {
    try {
      if (!fileExists(cacheDir) && !ACache.makeDirs(cacheDir)) {
        Logger.error("ACache can't make dirs in " + cacheDir);
      }
      this.mCache = new ACacheManager(cacheDir, maxSize, maxCount);
    } catch (e) {
      Logger.error('ACache init failed: ' + String(e));
    }
  }

  private static makeDirs(dir: string): boolean {
    try {
      fs.mkdirSync(dir, true);
      return true;
    } catch (e) {
      return false;
    }
  }

  /** 上游 put(key, value: String[, saveTime]) / ByteArray / JSONObject / JSONArray 的统一入口。 */
  put(key: string, value: string | Record<string, Object> | Object[] | Uint8Array,
    saveTime: number = 0): void {
    const cache: ACacheManager | null = this.mCache;
    if (cache === null) {
      return;
    }
    try {
      if (typeof value === 'string') {
        const content: string = saveTime === 0 ? value : ACacheUtils.newStringWithDateInfo(saveTime, value);
        const filePath: string = cache.newFile(key);
        writeCacheText(filePath, content);
        cache.put(filePath);
      } else if (value instanceof Uint8Array) {
        const content: Uint8Array = saveTime === 0 ? value : ACacheUtils.newByteArrayWithDateInfo(saveTime, value);
        const filePath: string = cache.newFile(key);
        writeCacheBytes(filePath, content);
        cache.put(filePath);
      } else {
        this.put(key, JSON.stringify(value), saveTime);
      }
    } catch (e) {
      Logger.error('ACache put failed: ' + String(e));
    }
  }

  /** 上游 put(key, value: Serializable, saveTime = -1)：序列化字节透传（Java 序列化由调用方负责）。 */
  putSerializable(key: string, data: Uint8Array, saveTime: number = -1): void {
    if (saveTime !== -1) {
      this.put(key, data, saveTime);
    } else {
      this.put(key, data);
    }
  }

  /** 上游 put(key, value: Bitmap[, saveTime])：PNG 字节透传（编码由调用方负责）。 */
  putBitmap(key: string, pngBytes: Uint8Array, saveTime: number = 0): void {
    this.put(key, pngBytes, saveTime);
  }

  /** 上游 put(key, value: Drawable[, saveTime])：Drawable 字节透传（编码由调用方负责）。 */
  putDrawable(key: string, drawableBytes: Uint8Array, saveTime: number = 0): void {
    this.put(key, drawableBytes, saveTime);
  }

  /** 上游 getAsString(key: String): String? */
  getAsString(key: string): string | null {
    const cache: ACacheManager | null = this.mCache;
    if (cache === null) {
      return null;
    }
    const filePath: string = cache.get(key);
    if (!fileExists(filePath)) {
      return null;
    }
    let removeFile: boolean = false;
    try {
      const text: string = readCacheText(filePath);
      if (!ACacheUtils.isDueText(text)) {
        return ACacheUtils.clearDateInfoText(text);
      } else {
        removeFile = true;
      }
    } catch (e) {
      Logger.error('ACache getAsString failed: ' + String(e));
    } finally {
      if (removeFile) {
        this.remove(key);
      }
    }
    return null;
  }

  /** 上游 put(key, value: JSONObject) → put(key, value.toString())；读回 JSONObject。 */
  getAsJSONObject(key: string): Record<string, Object> | null {
    const json: string | null = this.getAsString(key);
    if (json === null) {
      return null;
    }
    try {
      const parsed: Object | null = JSON.parse(json) as Object | null;
      if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return null;
      }
      return parsed as Record<string, Object>;
    } catch (e) {
      return null;
    }
  }

  /** 上游 getAsJSONArray(key: String): JSONArray? */
  getAsJSONArray(key: string): Object[] | null {
    const json: string | null = this.getAsString(key);
    if (json === null) {
      return null;
    }
    try {
      const parsed: Object | null = JSON.parse(json) as Object | null;
      if (!Array.isArray(parsed)) {
        return null;
      }
      return parsed as Object[];
    } catch (e) {
      return null;
    }
  }

  /** 上游 getAsBinary(key: String): ByteArray? */
  getAsBinary(key: string): Uint8Array | null {
    const cache: ACacheManager | null = this.mCache;
    if (cache === null) {
      return null;
    }
    let removeFile: boolean = false;
    try {
      const filePath: string = cache.get(key);
      if (!fileExists(filePath)) {
        return null;
      }
      const bytes: Uint8Array = readCacheBytes(filePath);
      if (!ACacheUtils.isDueBytes(bytes)) {
        return ACacheUtils.clearDateInfoBytes(bytes);
      } else {
        removeFile = true;
      }
    } catch (e) {
      Logger.error('ACache getAsBinary failed: ' + String(e));
    } finally {
      if (removeFile) {
        this.remove(key);
      }
    }
    return null;
  }

  /** 上游 bytes2Bitmap(空数组)→null，经 getAsBinary 读到空字节时返回 null。 */
  getAsBitmap(key: string): Uint8Array | null {
    const bytes: Uint8Array | null = this.getAsBinary(key);
    if (bytes === null || bytes.length === 0) {
      return null;
    }
    return bytes;
  }

  /** 上游 bitmap2Drawable(bytes2Bitmap(空数组))=null，空字节返回 null。 */
  getAsDrawable(key: string): Uint8Array | null {
    const bytes: Uint8Array | null = this.getAsBinary(key);
    if (bytes === null || bytes.length === 0) {
      return null;
    }
    return bytes;
  }

  /** 上游 ObjectInputStream 读空/非序列化字节抛错被吞→null；本端字节透传（失败范围见文件头）。 */
  getAsObject(key: string): Uint8Array | null {
    const bytes: Uint8Array | null = this.getAsBinary(key);
    if (bytes === null || bytes.length === 0) {
      return null;
    }
    return bytes;
  }

  /** 上游 fun file(key: String): File? → 返回缓存文件路径（File 以路径字符串承载）。 */
  file(key: string): string | null {
    const cache: ACacheManager | null = this.mCache;
    if (cache === null) {
      return null;
    }
    try {
      const f: string = cache.newFile(key);
      if (fileExists(f)) {
        return f;
      }
    } catch (e) {
      Logger.error('ACache file failed: ' + String(e));
    }
    return null;
  }

  remove(key: string): boolean {
    const cache: ACacheManager | null = this.mCache;
    return cache !== null ? cache.remove(key) : false;
  }

  clear(): void {
    const cache: ACacheManager | null = this.mCache;
    if (cache !== null) {
      cache.clear();
    }
  }
}
