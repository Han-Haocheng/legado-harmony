/**
 * 上游 utils/TTSCacheUtils.kt（15 行）1:1 落地：
 *
 *   object TTSCacheUtils {
 *       fun clearTtsCache() {
 *           val baseDir = appCtx.externalCacheDir ?: appCtx.cacheDir
 *           FileUtils.delete(baseDir.absolutePath + File.separator + "httpTTS")
 *           FileUtils.delete(baseDir.absolutePath + File.separator + "httpTTS_cache")
 *       }
 *   }
 *
 * 平台边界（档 4 替身）：
 *  - splitties.init.appCtx.externalCacheDir ?: cacheDir → 由装配层经 registerTtsCacheDirs() 注入两个
 *    provider（externalCacheDir 返回 string | null，cacheDir 返回 string）；未注入时显式抛错，不猜路径。
 *  - File.separator（Android/Linux 恒 "/"）→ '/' 字面量。
 *  - FileUtils.delete(String) 是上游 String 重载（deleteRootDir 默认 true，与 File 重载默认 false 不同）→
 *    本端对应 utils/FileUtils.ets#deleteByPath(path)（默认 deleteRootDir=true，递归删除含根目录）。
 */
import { FileUtils } from './FileUtils';

let externalCacheDirProvider: (() => string | null) | null = null;
let cacheDirProvider: (() => string) | null = null;

/** 装配层注入 appCtx.externalCacheDir / appCtx.cacheDir 的读取源 */
export function registerTtsCacheDirs(externalCacheDir: () => string | null, cacheDir: () => string): void {
  externalCacheDirProvider = externalCacheDir;
  cacheDirProvider = cacheDir;
}

export class TTSCacheUtils {
  /** 上游 fun clearTtsCache()：清理 httpTTS 与 httpTTS_cache 两个子目录 */
  static clearTtsCache(): void {
    const external: string | null = externalCacheDirProvider !== null ? externalCacheDirProvider() : null;
    const baseDir: string = external !== null
      ? external
      : (cacheDirProvider !== null ? cacheDirProvider() : '');
    if (baseDir.length === 0) {
      throw new Error('TTSCacheUtils.clearTtsCache: 未注册 externalCacheDir/cacheDir provider（appCtx 无对应物）');
    }
    FileUtils.deleteByPath(baseDir + '/' + 'httpTTS');
    FileUtils.deleteByPath(baseDir + '/' + 'httpTTS_cache');
  }
}
