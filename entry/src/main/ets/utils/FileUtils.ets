import { fileIo as fs } from '@kit.CoreFileKit';

/**
 * 上游 utils/FileUtils.kt（822 行 object）的**已用子集**转写 —— 只落上游真被调用的方法，
 * 不做泛化。调用点频次（上游全仓 grep 实测）：delete 55、getPath 41、createFileIfNotExist 38、
 * createFolderIfNotExist 10、getCachePath 5、exist 4、writeTextAtomic 3、listDirsAndFiles 3、
 * getMimeType 3、createFileWithReplace 3、copyFileAtomic 3、resolveAssetFile 2、
 * writeInputStream 1、writeBytes 1、getNameExcludeExtension 1、getName 1。
 *
 * 形状映射（java.io.File → 路径字符串 + @kit.CoreFileKit 的 fileIo）：
 *   - 上游返回 File 的方法 → 返回 path（string）；返回 File? → string | null。
 *   - 上游靠「同名不同参」重载的两组方法，本端按 ArkTS 规则拆名：
 *       getPath(rootPath: String, vararg)      → getPath(rootPath, subDirFiles[])        （不重复补分隔符）
 *       getPath(root: File, vararg)            → getPathFromRoot(root, subDirFiles[])     （总是补分隔符）
 *       createFileIfNotExist(root, vararg)     → createFileIfNotExistIn(root, subDirFiles[])
 *       createFolderIfNotExist(root, subDirFiles) → createFolderIfNotExistIn(root, subDirFiles[])
 *   - vararg → 数组；ByteArray → Uint8Array；InputStream → Uint8Array（本端没有流）。
 *
 * 平台差异（C 类替身，写清可证/失效范围）：
 *   - 上游 delete() 里有 EBUSY 规避（先 rename 再删）。鸿蒙沙箱内没有等价 EBUSY 场景（rename 仍可作
 *     兜底但语义不同），本端**不做** rename 兜底，直接删；失效范围：个别文件系统上的 busy 文件删不掉
 *     时返回 false 而不是「改名后可删」。
 *   - 上游 createFolderIfNotExist 用 mkdirs()；本端 mkdirSync(path, true) 语义等价。
 *
 * TODO(缺 Platform context)：
 *   - getCachePath()：上游返回 appCtx.externalCache 绝对路径。本端没有全局 ApplicationContext，
 *     调用方应显式传缓存目录（ReadStyleRepository 已经这么做了：构造参数 filesDir）。
 *     保留同名方法只是为了 1:1 对得上，方法体显式抛错，避免返回空串被当成合法路径。
 *   - getMimeType()：上游用 android.webkit.MimeTypeMap（系统内置扩展名→MIME 表）。鸿蒙没有等价内置表；
 *     自己造一张表就是发明上游没有的行为，故留 TODO 抛错。
 *   - resolveAssetFile()：上游读 APK assets；鸿蒙侧资源走 rawfile，且调用点（书源/主题包）尚未接入，
 *     留 TODO 抛错。
 */

/** 上游 object FileUtils 的静态方法集合（ArkTS 用 class + static 保持同名调用形式） */
export class FileUtils {
  /**
   * 上游 fun writeTextAtomic(filePath: String, text: String)
   * 先写同目录临时文件再 rename 覆盖：目标要么完整旧内容、要么完整新内容（不做 fsync，与上游一致）。
   */
  static writeTextAtomic(filePath: string, text: string): void {
    FileUtils.replaceAtomic(filePath, (tmpPath: string) => {
      FileUtils.writeText(tmpPath, text);
    });
  }

  /**
   * 上游 fun copyFileAtomic(source: File, targetPath: String)
   * 理由同 writeTextAtomic：恢复备份时避免删掉旧配置后复制失败，落得两头空。
   */
  static copyFileAtomic(source: string, targetPath: string): void {
    FileUtils.replaceAtomic(targetPath, (tmpPath: string) => {
      fs.copyFileSync(source, tmpPath);
    });
  }

  /** 上游 private inline fun replaceAtomic(targetPath, produce) */
  private static replaceAtomic(targetPath: string, produce: (tmpPath: string) => void): void {
    const tmpPath: string = targetPath + '.tmp';
    const parent: string = FileUtils.parentOf(targetPath);
    if (parent.length > 0) {
      FileUtils.createFolderIfNotExist(parent);
    }
    produce(tmpPath);
    try {
      fs.renameSync(tmpPath, targetPath);
    } catch (err) {
      // 个别文件系统的 rename 不覆盖已存在的目标（上游同样有这条退回路径）
      produce(targetPath);
      FileUtils.deleteFileQuietly(tmpPath);
    }
  }

  /** 上游 fun createFileIfNotExist(root: File, vararg subDirFiles) */
  static createFileIfNotExistIn(root: string, subDirFiles: string[]): string {
    return FileUtils.createFileIfNotExist(FileUtils.getPathFromRoot(root, subDirFiles));
  }

  /** 上游 fun createFolderIfNotExist(root: File, vararg subDirs) */
  static createFolderIfNotExistIn(root: string, subDirs: string[]): string {
    return FileUtils.createFolderIfNotExist(FileUtils.getPathFromRoot(root, subDirs));
  }

  /** 上游 fun createFolderIfNotExist(filePath: String): File（不存在则 mkdirs） */
  static createFolderIfNotExist(filePath: string): string {
    try {
      fs.mkdirSync(filePath, true);
    } catch (err) {
      // 已存在（含并发创建）视为成功，与上游 file.exists() 判定一致
    }
    return filePath;
  }

  /** 上游 @Synchronized fun createFileIfNotExist(filePath: String): File（父目录 + 空文件） */
  static createFileIfNotExist(filePath: string): string {
    try {
      if (!FileUtils.exist(filePath)) {
        const parent: string = FileUtils.parentOf(filePath);
        if (parent.length > 0) {
          FileUtils.createFolderIfNotExist(parent);
        }
        const file = fs.openSync(filePath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
        fs.closeSync(file);
      }
    } catch (err) {
      // 上游 catch(IOException) 后 printOnDebug 并返回 file，本端同样吞掉（返回值是 path）
    }
    return filePath;
  }

  /** 上游 fun createFileWithReplace(filePath: String): File（存在则先删再建） */
  static createFileWithReplace(filePath: string): string {
    if (FileUtils.exist(filePath)) {
      FileUtils.deleteFileQuietly(filePath);
    } else {
      const parent: string = FileUtils.parentOf(filePath);
      if (parent.length > 0) {
        FileUtils.createFolderIfNotExist(parent);
      }
    }
    FileUtils.createFileIfNotExist(filePath);
    return filePath;
  }

  /** 上游 fun getPath(rootPath: String, vararg subDirFiles): String（结尾已是分隔符则不重复补） */
  static getPath(rootPath: string, subDirFiles: string[]): string {
    let path: string = rootPath;
    for (let i: number = 0; i < subDirFiles.length; i++) {
      const part: string = subDirFiles[i];
      if (part.length === 0) {
        continue;
      }
      if (!path.endsWith('/')) {
        path += '/';
      }
      path += part;
    }
    return path;
  }

  /** 上游 fun getPath(root: File, vararg subDirFiles): String（总是补分隔符） */
  static getPathFromRoot(root: string, subDirFiles: string[]): string {
    let path: string = root;
    for (let i: number = 0; i < subDirFiles.length; i++) {
      const part: string = subDirFiles[i];
      if (part.length === 0) {
        continue;
      }
      path += '/' + part;
    }
    return path;
  }

  /** 上游 fun getCachePath(): String（见类注释 TODO：本端没有全局 context） */
  static getCachePath(): string {
    throw new Error('FileUtils.getCachePath: 本端没有全局 ApplicationContext，上游 appCtx.externalCache 无对应物；调用方请显式传缓存目录');
  }

  /** 上游 fun exist(path: String): Boolean */
  static exist(path: string): boolean {
    try {
      fs.accessSync(path);
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 上游 @JvmOverloads fun delete(file: File, deleteRootDir: Boolean = false): Boolean */
  static delete(filePath: string, deleteRootDir: boolean = false): boolean {
    let result: boolean = false;
    if (!FileUtils.exist(filePath)) {
      return false;
    }
    if (FileUtils.isDirectory(filePath)) {
      const names: string[] = FileUtils.listNames(filePath);
      if (names.length === 0) {
        result = deleteRootDir ? FileUtils.deletePath(filePath) : false;
      } else {
        for (let i: number = 0; i < names.length; i++) {
          const child: string = filePath + '/' + names[i];
          FileUtils.delete(child, deleteRootDir);
          result = FileUtils.deletePath(child);
        }
      }
      if (deleteRootDir) {
        result = FileUtils.deletePath(filePath);
      }
    } else {
      result = FileUtils.deletePath(filePath);
    }
    return result;
  }

  /** 上游 @JvmOverloads fun delete(path: String, deleteRootDir: Boolean = true): Boolean */
  static deleteByPath(path: string, deleteRootDir: boolean = true): boolean {
    if (!FileUtils.exist(path)) {
      return false;
    }
    return FileUtils.delete(path, deleteRootDir);
  }

  /** 上游 fun copy(src: String, tar: String): Boolean */
  static copy(src: string, tar: string): boolean {
    if (!FileUtils.exist(src)) {
      return false;
    }
    return FileUtils.copyTo(src, tar);
  }

  /** 上游 fun copy(src: File, tar: File): Boolean（文件 → 覆盖复制；目录 → 递归建目录后逐项复制） */
  static copyTo(src: string, tar: string): boolean {
    try {
      if (FileUtils.isDirectory(src)) {
        FileUtils.createFolderIfNotExist(tar);
        const names: string[] = FileUtils.listNames(src);
        for (let i: number = 0; i < names.length; i++) {
          FileUtils.copyTo(src + '/' + names[i], tar + '/' + names[i]);
        }
      } else {
        fs.copyFileSync(src, tar);
      }
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 上游 fun move(src: String, tar: String): Boolean（= rename） */
  static move(src: string, tar: string): boolean {
    return FileUtils.rename(src, tar);
  }

  /** 上游 fun rename(oldPath: String, newPath: String): Boolean */
  static rename(src: string, tar: string): boolean {
    try {
      fs.renameSync(src, tar);
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 上游 @JvmOverloads fun readText(filepath: String, charset: String = "utf-8"): String（失败返回空串，结果 trim） */
  static readText(filepath: string, charset: string = 'utf-8'): string {
    try {
      const text: string = fs.readTextSync(filepath, { encoding: charset });
      return text.trim();
    } catch (err) {
      return '';
    }
  }

  /** 上游 fun readBytes(filepath: String): ByteArray?（失败返回 null） */
  static readBytes(filepath: string): Uint8Array | null {
    try {
      const stat = fs.statSync(filepath);
      const size: number = stat.size;
      const file = fs.openSync(filepath, fs.OpenMode.READ_ONLY);
      try {
        if (size <= 0) {
          return new Uint8Array(0);
        }
        const buffer: ArrayBuffer = new ArrayBuffer(size);
        const readLen: number = fs.readSync(file.fd, buffer);
        return new Uint8Array(buffer, 0, readLen);
      } finally {
        fs.closeSync(file);
      }
    } catch (err) {
      return null;
    }
  }

  /** 上游 fun writeBytes(filepath: String, data: ByteArray): Boolean */
  static writeBytes(filepath: string, data: Uint8Array): boolean {
    try {
      const parent: string = FileUtils.parentOf(filepath);
      if (!FileUtils.exist(filepath)) {
        if (parent.length > 0) {
          FileUtils.createFolderIfNotExist(parent);
        }
        FileUtils.createFileIfNotExist(filepath);
      }
      const file = fs.openSync(filepath, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength));
      } finally {
        fs.closeSync(file);
      }
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 上游 fun writeInputStream(filepath: String, data: InputStream): Boolean（InputStream → 字节） */
  static writeInputStream(filepath: string, data: Uint8Array): boolean {
    return FileUtils.writeBytes(filepath, data);
  }

  /**
   * 上游 @JvmOverloads fun listFiles(startDirPath: String, filterPattern: Regex? = null,
   *   sortType: Int = BY_NAME_ASC): Array<File>
   * 本端只落默认分支（BY_NAME_ASC）+ 扩展名过滤两个重载，其它 SortType 上游只有书源/主题包在用，等到调用点接入再补。
   */
  static listFiles(startDirPath: string, allowExtensions: string[] | null = null): string[] {
    const out: string[] = [];
    if (!FileUtils.isDirectory(startDirPath)) {
      return out;
    }
    const names: string[] = FileUtils.listNames(startDirPath);
    for (let i: number = 0; i < names.length; i++) {
      const child: string = startDirPath + '/' + names[i];
      if (FileUtils.isDirectory(child)) {
        continue;
      }
      if (allowExtensions !== null && !allowExtensions.includes(FileUtils.getExtension(names[i]))) {
        continue;
      }
      out.push(child);
    }
    out.sort((a: string, b: string): number => FileUtils.getName(a).localeCompare(FileUtils.getName(b)));
    return out;
  }

  /** 上游 fun listDirsAndFiles(startDirPath, allowExtensions?): Array<File>?（目录在前 + 文件，与上游 dirs + files 顺序一致） */
  static listDirsAndFiles(startDirPath: string, allowExtensions: string[] | null = null): string[] | null {
    const dirs: string[] = FileUtils.listDirs(startDirPath);
    const files: string[] = FileUtils.listFiles(startDirPath, allowExtensions);
    return dirs.concat(files);
  }

  /** 上游 listDirs(startDirPath)（listDirs 在 179 行，未被 ReadStyle 族直接用到，但 listDirsAndFiles 依赖它） */
  static listDirs(startDirPath: string): string[] {
    const out: string[] = [];
    if (!FileUtils.isDirectory(startDirPath)) {
      return out;
    }
    const names: string[] = FileUtils.listNames(startDirPath);
    for (let i: number = 0; i < names.length; i++) {
      const child: string = startDirPath + '/' + names[i];
      if (FileUtils.isDirectory(child)) {
        out.push(child);
      }
    }
    out.sort((a: string, b: string): number => FileUtils.getName(a).localeCompare(FileUtils.getName(b)));
    return out;
  }

  /** 上游 fun getName(path: String?): String（取最后一段） */
  static getName(path: string | null): string {
    if (path === null) {
      return '';
    }
    const pos: number = path.lastIndexOf('/');
    return pos >= 0 ? path.substring(pos + 1) : path;
  }

  /** 上游 fun getNameExcludeExtension(path: String): String */
  static getNameExcludeExtension(path: string): string {
    try {
      let fileName: string = FileUtils.getName(path);
      const dot: number = fileName.lastIndexOf('.');
      if (dot !== -1) {
        fileName = fileName.substring(0, dot);
      }
      return fileName;
    } catch (err) {
      return '';
    }
  }

  /** 上游 fun getExtension(pathOrUrl: String): String（无点号时返回 "ext"） */
  static getExtension(pathOrUrl: string): string {
    const dotPos: number = pathOrUrl.lastIndexOf('.');
    return dotPos >= 0 ? pathOrUrl.substring(dotPos + 1) : 'ext';
  }

  /**
   * 本地绝对路径 → Image 组件可用的 file URI（check-no-dup 的 fileUrl 族 canonical）。
   *
   * 上游各处直接写 `"file://" + path`；`data/repository/manga/LocalMangaLoader.ets:113` 是上游 1:1 转写、
   * 保持原样，ui/ 与 feature/ 侧统一走本方法，不再各自拼串。
   */
  static fileUrl(path: string): string {
    return 'file://' + path;
  }

  /** 上游 fun getMimeType(pathOrUrl: String): String（见类注释 TODO：鸿蒙没有内置 MimeTypeMap 等价物） */
  static getMimeType(_pathOrUrl: string): string {
    throw new Error('FileUtils.getMimeType: android.webkit.MimeTypeMap 在鸿蒙无等价内置表；需要时由调用方按扩展名自备映射');
  }

  /** 上游 fun resolveAssetFile(path: String): File?（见类注释 TODO：APK assets → 鸿蒙 rawfile） */
  static resolveAssetFile(_path: string): string | null {
    throw new Error('FileUtils.resolveAssetFile: 鸿蒙侧资源走 rawfile，Android assets 无对应物');
  }

  // ---- 内部私有 --------------------------------------------------------------

  private static writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, text);
    } finally {
      fs.closeSync(file);
    }
  }

  private static isDirectory(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (err) {
      return false;
    }
  }

  private static listNames(dirPath: string): string[] {
    try {
      return fs.listFileSync(dirPath);
    } catch (err) {
      return [];
    }
  }

  /** 删单一路径（文件 unlink / 目录 rmdir），失败返回 false（对应上游 to.delete() 的布尔结果） */
  private static deletePath(path: string): boolean {
    try {
      if (FileUtils.isDirectory(path)) {
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
      return true;
    } catch (err) {
      return false;
    }
  }

  private static deleteFileQuietly(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (err) {
      // 不存在即视为成功（与 File.delete() 的返回布尔语义一致）
    }
  }

  /**
   * 父目录串（check-no-dup 的 parentOf 族 canonical）。
   *
   * 上游 object FileUtils 的同名 helper；`data/**`、`service/**`、`lib/**` 里 1:1 转写的副本保留，
   * ui/ 与 feature/ 侧统一走这里。
   */
  static parentOf(path: string): string {
    const pos: number = path.lastIndexOf('/');
    return pos > 0 ? path.substring(0, pos) : '';
  }
}
