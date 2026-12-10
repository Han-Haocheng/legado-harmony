import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { FileExchange, NioFileExchange } from './AtomicTextFileStore';

/**
 * 上游：app/src/main/java/io/legado/app/help/config/BubbleDirectoryTransaction.kt（93 行）
 *
 * 1:1：类名/方法名/参数顺序/默认值逐字对齐；BubbleDirectoryRestoreException 与上游一样放在同一文件。
 * 允许不同的部分：File → 路径 string；异常用 Error 子类（ArkTS 无 IOException 层次），
 * 但**消息文本与触发条件逐字保留**（"failed to restore bubble package; backup kept at …" /
 * "failed to remove newly installed bubble package" / "failed to delete …"）。
 */
export class BubbleDirectoryRestoreException extends Error {
  readonly backupDir: string;

  /** C 类：上游 `(msg, cause)` 的 cause 在 ArkTS Error 上不存在，改为可读的 reason 文本（异常链丢失）。 */
  readonly reason: string;

  constructor(backupDir: string, cause: Error) {
    super('failed to restore bubble package; backup kept at ' + backupDir);
    this.backupDir = backupDir;
    this.reason = cause.message;
  }
}

function exists(path: string): boolean {
  return fs.accessSync(path);
}

function isDirectory(path: string): boolean {
  try {
    return fs.statSync(path).isDirectory();
  } catch (error) {
    return false;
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

function randomUuid(): string {
  return util.generateRandomUUID(false);
}

export class BubbleDirectoryTransaction {
  private readonly exchange: FileExchange;

  constructor(exchange: FileExchange = new NioFileExchange()) {
    this.exchange = exchange;
  }

  install<T>(targetDir: string, stagingDir: string, backupDir: string, afterInstall: (dir: string) => T): T {
    let backupCreated: boolean = false;
    try {
      if (exists(targetDir)) {
        this.exchange.move(targetDir, backupDir);
        backupCreated = true;
      }
      try {
        this.exchange.move(stagingDir, targetDir);
      } catch (installError) {
        if (backupCreated) {
          this.restoreBackup(backupDir, targetDir, installError as Error);
        }
        throw installError as Error;
      }
      let result: T;
      try {
        result = afterInstall(targetDir);
      } catch (commitError) {
        this.rollbackInstalled(targetDir, backupCreated ? backupDir : null, commitError as Error);
        throw commitError as Error;
      }
      if (backupCreated) {
        this.deleteBestEffort(backupDir);
      }
      return result;
    } finally {
      this.deleteBestEffort(stagingDir);
    }
  }

  private restoreBackup(backupDir: string, targetDir: string, originalError: Error): void {
    try {
      this.exchange.move(backupDir, targetDir);
    } catch (restoreError) {
      throw new BubbleDirectoryRestoreException(backupDir, originalError);
    }
  }

  private rollbackInstalled(targetDir: string, backupDir: string | null, originalError: Error): void {
    if (backupDir === null) {
      this.deleteRequired(targetDir, originalError);
      return;
    }
    const failedDir: string = parentDir(targetDir) + '/.' + baseName(targetDir) + '.failed-' + randomUuid();
    try {
      if (exists(targetDir)) {
        this.exchange.move(targetDir, failedDir);
      }
      this.exchange.move(backupDir, targetDir);
      this.deleteBestEffort(failedDir);
    } catch (restoreError) {
      throw new BubbleDirectoryRestoreException(backupDir, originalError);
    }
  }

  private deleteRequired(file: string, cause: Error): void {
    try {
      this.deletePath(file);
    } catch (deleteError) {
      throw new Error('failed to remove newly installed bubble package');
    }
  }

  private deleteBestEffort(file: string): void {
    try {
      this.deletePath(file);
    } catch (error) {
      // 尽力而为
    }
  }

  private deletePath(file: string): void {
    if (!exists(file)) {
      return;
    }
    if (isDirectory(file)) {
      this.deleteTree(file);
      if (exists(file)) {
        throw new Error('failed to delete ' + file);
      }
    } else {
      this.exchange.delete(file);
    }
  }

  /** 上游 deleteRecursively：目录自底向上删空后再 rmdir。 */
  private deleteTree(dir: string): void {
    const names: string[] = fs.listFileSync(dir);
    for (const name of names) {
      const child: string = dir + '/' + name;
      if (isDirectory(child)) {
        this.deleteTree(child);
      } else {
        this.exchange.delete(child);
      }
    }
    fs.rmdirSync(dir);
  }
}
