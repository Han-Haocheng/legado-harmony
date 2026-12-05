import { fileIo as fs } from '@kit.CoreFileKit';

/**
 * 上游：app/src/main/java/io/legado/app/help/config/AtomicTextFileStore.kt（150 行）
 *
 * 1:1：类名/字段名/方法名/参数顺序与默认值逐字对齐；FileExchange、NioFileExchange、
 * AtomicFileRestoreException 与上游一样定义在同一个文件里。
 *
 * 允许不同的部分：
 *   - File → 绝对路径 string（鸿蒙 fileIo 没有 File 对象）；FileOutputStream+fd.sync → openSync/writeSync/fsyncSync。
 *   - Kotlin 的 synchronized(pathLock) 在 ArkTS 单线程模型下由调用方串行化，本类不再持锁（C 类：并发语义由事件循环保证）。
 */
export interface FileExchange {
  move(source: string, target: string): void;

  delete(file: string): void;
}

/** 上游 internal object NioFileExchange：目标已存在直接失败，移动失败时退化为普通 rename。 */
export class NioFileExchange implements FileExchange {
  move(source: string, target: string): void {
    if (fs.accessSync(target)) {
      throw new Error('target already exists: ' + target);
    }
    fs.renameSync(source, target);
  }

  delete(file: string): void {
    if (fs.accessSync(file)) {
      fs.unlinkSync(file);
    }
  }
}

/** 上游 AtomicFileRestoreException：恢复失败时保留 backup。 */
export class AtomicFileRestoreException extends Error {
  readonly backupFile: string;

  /** C 类：上游 `(msg, cause)` 的 cause 在 ArkTS Error 上不存在，改为可读的 reason 文本（异常链丢失）。 */
  readonly reason: string;

  constructor(backupFile: string, cause: Error) {
    super('failed to restore atomic file; backup kept at ' + backupFile);
    this.backupFile = backupFile;
    this.reason = cause.message;
  }
}

function parentDir(path: string): string {
  const index: number = path.lastIndexOf('/');
  return index <= 0 ? '/' : path.substring(0, index);
}

function baseName(path: string): string {
  const index: number = path.lastIndexOf('/');
  return index < 0 ? path : path.substring(index + 1);
}

function exists(path: string): boolean {
  return fs.accessSync(path);
}

export class AtomicTextFileStore {
  private readonly target: string;
  private readonly exchange: FileExchange;
  private readonly staging: string;
  private readonly backup: string;

  constructor(target: string, exchange: FileExchange = new NioFileExchange()) {
    this.target = target;
    this.exchange = exchange;
    const parent: string = parentDir(target);
    this.staging = parent + '/.' + baseName(target) + '.staging';
    this.backup = parent + '/.' + baseName(target) + '.backup';
  }

  writeVerified(text: string, verify: (value: string) => boolean): void {
    this.recoverInterruptedCommitUnlocked();
    const parent: string = parentDir(this.target);
    if (!exists(parent)) {
      try {
        fs.mkdirSync(parent, true);
      } catch (error) {
        throw new Error('failed to create ' + parent);
      }
    }
    this.deleteRequired(this.staging);
    let backupCreated: boolean = false;
    try {
      this.writeSynced(this.staging, text);
      const staged: string = this.readText(this.staging);
      if (!verify(staged)) {
        throw new Error('failed to verify ' + this.staging);
      }
      if (exists(this.target)) {
        this.deleteRequired(this.backup);
        this.exchange.move(this.target, this.backup);
        backupCreated = true;
      }
      try {
        this.exchange.move(this.staging, this.target);
      } catch (installError) {
        if (backupCreated) {
          try {
            this.exchange.move(this.backup, this.target);
            backupCreated = false;
          } catch (restoreError) {
            throw new AtomicFileRestoreException(this.backup, restoreError as Error);
          }
        }
        throw installError as Error;
      }
      if (backupCreated) {
        this.deleteBestEffort(this.backup);
      }
    } finally {
      this.deleteBestEffort(this.staging);
    }
  }

  recoverInterruptedCommit(): void {
    this.recoverInterruptedCommitUnlocked();
  }

  /**
   * 删除本 store 原子状态里的所有文件（先 backup 再 staging 再 target，避免恢复把用户主动删掉的配置复活）。
   * @return 已提交值的可用大小
   */
  delete(): number {
    let committedSize: number = 0;
    if (this.isFile(this.target)) {
      committedSize = fs.statSync(this.target).size;
    } else if (this.isFile(this.backup)) {
      committedSize = fs.statSync(this.backup).size;
    }
    this.deleteRequired(this.backup);
    this.deleteRequired(this.staging);
    this.deleteRequired(this.target);
    return committedSize;
  }

  private recoverInterruptedCommitUnlocked(): void {
    if (exists(this.target)) {
      this.deleteBestEffort(this.backup);
    } else if (exists(this.backup)) {
      this.exchange.move(this.backup, this.target);
    }
    this.deleteBestEffort(this.staging);
  }

  private writeSynced(file: string, text: string): void {
    const handle: fs.File = fs.openSync(file, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(handle.fd, text);
      fs.fsyncSync(handle.fd);
    } finally {
      fs.closeSync(handle);
    }
  }

  private readText(file: string): string {
    return fs.readTextSync(file);
  }

  private isFile(file: string): boolean {
    try {
      return exists(file) && fs.statSync(file).isFile();
    } catch (error) {
      return false;
    }
  }

  private deleteRequired(file: string): void {
    if (exists(file)) {
      this.exchange.delete(file);
    }
  }

  private deleteBestEffort(file: string): void {
    try {
      if (exists(file)) {
        this.exchange.delete(file);
      }
    } catch (error) {
      // 尽力而为
    }
  }
}
