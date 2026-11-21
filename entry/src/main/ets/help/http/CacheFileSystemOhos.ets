/**
 * CacheFileSystem 的鸿蒙实现：@ohos.file.fs 递归统计/删除缓存目录。
 *
 * 上游对应点（HttpHelper.kt）：
 *   fun getHttpCacheSize(type) = dir.walkTopDown().filter { it.isFile }.sumOf { it.length() }
 *   clearHttpCache(type) { okHttpClient.cache?.delete() }（okhttp Cache.delete() 会删掉整个目录树）
 * 这里用同样的遍历语义（只统计普通文件，忽略目录本身的大小）。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { CacheFileSystem } from './HttpCache';
import { Logger } from '../../utils/AppLog';

export class OhosCacheFileSystem implements CacheFileSystem {
  async directorySize(directory: string): Promise<number> {
    try {
      return await OhosCacheFileSystem.sizeOf(directory);
    } catch (err) {
      // 目录不存在（首次运行）返回 0，与上游 `if (!dir.exists()) return 0` 一致
      return 0;
    }
  }

  async deleteDirectory(directory: string): Promise<void> {
    try {
      await fs.rmdir(directory);
    } catch (err) {
      Logger.warn('clearHttpCache 删除失败(可忽略): ' + directory + ' ' + String(err));
    }
  }

  private static async sizeOf(directory: string): Promise<number> {
    const names: string[] = await fs.listFile(directory);
    let total: number = 0;
    for (const name of names) {
      const path: string = directory + '/' + name;
      const stat: fs.Stat = await fs.stat(path);
      if (stat.isDirectory()) {
        total += await OhosCacheFileSystem.sizeOf(path);
        continue;
      }
      total += stat.size;
    }
    return total;
  }
}
