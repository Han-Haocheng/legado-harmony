import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { FileUtils } from './FileUtils';

/**
 * 上游 utils/compress/ZipUtils.kt（398 行 object）的**已用子集**转写。
 * 上游调用点（全仓 grep 实测）：unZipToPath 6 次、zipFiles 3 次、zipByteArray 3 次、zipFile 2 次。
 *
 * 平台 API 取证（动手前查过官方文档，不靠试错）：
 *   - 模块：`@ohos.zlib (Zip模块)`，导入方式 `import { zlib } from '@kit.BasicServicesKit'`；
 *     文档：OpenHarmony docs `zh-cn/application-dev/reference/apis-basic-services-kit/js-apis-zlib.md`
 *     （华为文档中心同页：https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-zlib）
 *   - 接口版本：`zipFile` / `unzipFile` 自 API 7 起、**自 API 9 起废弃**；`compressFile` 与解压接口自 API 9 起。
 *     故本端只用 `compressFile` / 解压接口；解压接口在本仓的**唯一调用点** = 下方 `unzipToDir`。
 *   - 参数约束（文档原文要点）：inFile/outFile 必须是**沙箱路径**；自 API 13 起不允许含 "../"（否则 900001/900002）；
 *     解压接口的 inFile 必须以 .zip 结尾、outFile 必须是**已存在**的目录（不存在则解压失败）；
 *     `compressFile` 的 inFile 可以是文件或文件夹（待压文件夹不可为空）。
 *
 * 关键能力差异（决定了下面的实现策略）：
 *   鸿蒙的 `compressFile` **只接受单一路径**（一个文件或一个文件夹），
 *   没有「把多个任意路径打进一个 zip」的入口，也没有「从内存字节建 zip」的入口；
 *   上游 java.util.zip 的 ZipOutputStream 可以逐条 putNextEntry。
 *   → 因此多源 / 内存字节这两类上游方法改成**暂存目录策略**：
 *     把待压内容先按目标条目名落进临时目录（保持相对路径），再对临时目录调 compressFile，
 *     最后删临时目录。条目名因此变成「相对公共父目录的路径」，这是与上游最接近的等价行为。
 *     TODO(条目名保真)：若将来某调用点依赖上游那种「绝对路径去根再写条目」的行为，
 *     这里要对不上，需要按调用点显式传 rootPath（届时改成参数化的 entryName 计算）。
 *
 * TODO(缺 comment 支持)：上游 zipFiles/zipFile 有 comment 参数（zip 注释）。鸿蒙 compressFile 没有注释入口，
 *   本端保留参数位并在有值时记 TODO 说明注释不会被写入产物（不静默假装写了）。
 */

/** 上游同时支持文件与目录；两处 options 用上游默认档（DEFAULT_COMPRESSION / DEFAULT memLevel / DEFAULT strategy） */
function defaultOptions(): zlib.Options {
  const options: zlib.Options = {
    level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION,
    memLevel: zlib.MemLevel.MEM_LEVEL_DEFAULT,
    strategy: zlib.CompressStrategy.COMPRESS_STRATEGY_DEFAULT_STRATEGY
  };
  return options;
}

export class ZipUtils {
  /**
   * **canonical（issue #393 归并）**：本仓唯一调用 `@ohos.zlib` 解压接口的出口。
   *
   * 参数语义（必须与历史调用点逐一对齐）：
   *   - options 传 null → 走 defaultOptions()：level/memLevel/strategy 写死为各自**文档默认值**
   *     （取证：官方 `Options` 表 level 默认 COMPRESS_LEVEL_DEFAULT_COMPRESSION、memLevel 默认 MEM_LEVEL_DEFAULT、
   *      strategy 默认 COMPRESS_STRATEGY_DEFAULT_STRATEGY；其余档位不写 → 仍取平台默认），
   *      故此形态等价于历史的两参调用；
   *   - options 传对象 → **原样透传**给平台（不补齐、不覆写任何字段），等价于历史的显式 options 调用。
   * 平台约束（文件头已取证）：outFile 必须是已存在目录（这里先补建）；inFile 必须以 .zip 结尾。
   * 异常：平台抛出的错误原样向上传播，本方法不捕获、不改写。
   */
  static async unzipToDir(zipFilePath: string, destDirPath: string, options: zlib.Options | null = null): Promise<void> {
    // 文档约束：outFile 必须是已存在目录
    FileUtils.createFolderIfNotExist(destDirPath);
    const effective: zlib.Options = options === null ? defaultOptions() : options;
    await zlib.decompressFile(zipFilePath, destDirPath, effective);
  }

  /**
   * 上游 fun unZipToPath(file: File, path: String, filter: ((String) -> Boolean)? = null): List<File>
   * 本端：返回解压出的文件路径列表（按解压后目录递归列出），filter 未移植见下方 TODO。
   * 解压本体走 canonical `unzipToDir`；本方法只多一层「递归列出产物」。
   *
   * TODO(缺 filter)：上游可按条目名过滤。鸿蒙解压接口没有过滤入口，
   *   只能整包解压后再筛；当前调用点（主题包/备份恢复）都用整包，故先不提供该参数。
   */
  static async unZipToPath(zipFilePath: string, destDirPath: string): Promise<string[]> {
    await ZipUtils.unzipToDir(zipFilePath, destDirPath);
    return ZipUtils.collectFiles(destDirPath);
  }

  /**
   * 上游 @JvmOverloads suspend fun zipFiles(srcFilePaths: Array<String>?, zipFilePath: String?, comment: String?): Boolean
   * 暂存策略：把每个源按「相对公共父目录」的相对路径复制进临时目录 → 压缩临时目录 → 清理。
   */
  static async zipFiles(srcFilePaths: string[], zipFilePath: string, comment: string | null = null): Promise<boolean> {
    if (srcFilePaths.length === 0) {
      return false;
    }
    // 上游对 comment 的处理见类注释 TODO
    const staging: string = ZipUtils.stagingDirFor(zipFilePath);
    try {
      FileUtils.createFolderIfNotExist(staging);
      const root: string = ZipUtils.commonParent(srcFilePaths);
      for (let i: number = 0; i < srcFilePaths.length; i++) {
        const src: string = srcFilePaths[i];
        const relative: string = root.length > 0 && src.startsWith(root + '/')
          ? src.substring(root.length + 1) : FileUtils.getName(src);
        const target: string = staging + '/' + relative;
        if (FileUtils.exist(target)) {
          continue;
        }
        if (!FileUtils.copyTo(src, target)) {
          return false;
        }
      }
      await zlib.compressFile(staging, zipFilePath, defaultOptions());
      return true;
    } catch (err) {
      return false;
    } finally {
      FileUtils.deleteByPath(staging);
      if (comment !== null) {
        // 见类注释 TODO：注释不会写进产物
      }
    }
  }

  /**
   * 上游 fun zipFile(srcFilePath: String, zipFilePath: String, comment: String): Boolean
   * 无 comment 分支：单源可以直接压（文件或目录都支持），不经过暂存。
   */
  static async zipFile(srcFilePath: string, zipFilePath: string, comment: string | null = null): Promise<boolean> {
    if (comment !== null) {
      // 见类注释 TODO：鸿蒙没有 zip 注释入口
    }
    try {
      await zlib.compressFile(srcFilePath, zipFilePath, defaultOptions());
      return true;
    } catch (err) {
      return false;
    }
  }

  /**
   * 上游 fun zipByteArray(byteArray: ByteArray, fileName: String): ByteArray
   * 暂存策略：把内存字节写成临时目录里的 fileName → 压成临时 zip → 读回字节 → 清理。
   * 上游是同步的；本端 zlib 只有异步接口，故返回 Promise（调用方 await）。
   */
  static async zipByteArray(byteArray: Uint8Array, fileName: string): Promise<Uint8Array> {
    const staging: string = ZipUtils.stagingDirFor(fileName);
    const tempZip: string = staging + '.zip';
    try {
      FileUtils.createFolderIfNotExist(staging);
      const entryPath: string = staging + '/' + fileName;
      if (!FileUtils.writeBytes(entryPath, byteArray)) {
        return new Uint8Array(0);
      }
      await zlib.compressFile(staging, tempZip, defaultOptions());
      const bytes: Uint8Array | null = FileUtils.readBytes(tempZip);
      return bytes === null ? new Uint8Array(0) : bytes;
    } catch (err) {
      return new Uint8Array(0);
    } finally {
      FileUtils.deleteByPath(staging);
      FileUtils.deleteByPath(tempZip);
    }
  }

  /**
   * 列出目录下所有文件（递归）。上游用 ZipInputStream 逐条读条目；本端先解到目录再递归列，
   * 这个入口就是其等价物（ReadStyleRepository.importStylesIfBundle 用它找内层 .zip）。
   */
  static listFilesRecursive(dirPath: string): string[] {
    return ZipUtils.collectFiles(dirPath);
  }

  // ---- 内部 ------------------------------------------------------------------

  /** 递归收集目录下所有文件路径（对应上游 unZipToPath 的 List<File> 返回值形状） */
  private static collectFiles(dirPath: string): string[] {
    const out: string[] = [];
    const names: string[] = fs.listFileSync(dirPath);
    for (let i: number = 0; i < names.length; i++) {
      const child: string = dirPath + '/' + names[i];
      if (fs.statSync(child).isDirectory()) {
        out.push(...ZipUtils.collectFiles(child));
      } else {
        out.push(child);
      }
    }
    return out;
  }

  /** 暂存目录：放在产物同目录下，保证与产物同处应用沙箱（zlib 要求沙箱路径） */
  private static stagingDirFor(targetPath: string): string {
    const parent: string = targetPath.substring(0, Math.max(targetPath.lastIndexOf('/'), 0));
    return parent + '/.zip-staging-' + Date.now() + '-' + Math.floor(Math.random() * 1000);
  }

  /** 一组路径的公共父目录（用于让 zip 条目名尽量贴近上游的相对路径语义） */
  private static commonParent(paths: string[]): string {
    let prefix: string = paths[0];
    for (let i: number = 1; i < paths.length; i++) {
      const path: string = paths[i];
      while (prefix.length > 0 && !path.startsWith(prefix)) {
        const slash: number = prefix.lastIndexOf('/');
        prefix = slash > 0 ? prefix.substring(0, slash) : '';
      }
    }
    const slash: number = prefix.lastIndexOf('/');
    return slash > 0 ? prefix.substring(0, slash) : '';
  }
}
