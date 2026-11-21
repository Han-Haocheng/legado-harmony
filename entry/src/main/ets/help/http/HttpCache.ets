/**
 * okhttp3.Cache 的用点子集（HttpHelper 里 okHttpClient.cache?.delete() 与缓存大小统计）。
 *
 * 上游：Cache(File(appCtx.cacheDir, "http_cache"), 100MB)，缓存条目由 okhttp 自己管理，
 * 这里只保留「目录 + 容量 + 删除 + 大小统计」这四件事，真正的 HTTP 缓存由平台 HTTP 栈承担
 * （OhosHttpEngine 打开 usingCache）。
 *
 * 文件系统能力通过 CacheFileSystem 注入：
 *  - 真机由 HttpHelper 注入 @ohos.file.fs 实现；
 *  - 离线重放（.refs/http-layer）注入内存实现，整层逻辑可测。
 */
export interface CacheFileSystem {
  /** 递归统计目录下所有文件的字节数（目录不存在返回 0） */
  directorySize(directory: string): Promise<number>;

  /** 删除整个目录（不存在时静默成功） */
  deleteDirectory(directory: string): Promise<void>;
}

export class HttpCache {
  readonly directory: string;
  readonly maxSize: number;
  private readonly fileSystem: CacheFileSystem;

  constructor(directory: string, maxSize: number, fileSystem: CacheFileSystem) {
    this.directory = directory;
    this.maxSize = maxSize;
    this.fileSystem = fileSystem;
  }

  /** okhttp Cache.directory() */
  directoryPath(): string {
    return this.directory;
  }

  /** 当前缓存占用的字节数（对应 upstream getHttpCacheSize 的目录扫描） */
  async size(): Promise<number> {
    return this.fileSystem.directorySize(this.directory);
  }

  /** okhttp Cache.delete() */
  async delete(): Promise<void> {
    await this.fileSystem.deleteDirectory(this.directory);
  }
}
