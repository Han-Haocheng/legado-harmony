/**
 * 上游 help/storage/Backup.kt 里与文件系统无关的两段判定，抽成零依赖模块：
 *  - getNowZipFileName()（Backup.kt:109-118）：backup + yyyy-MM-dd + [设备名] + .zip，再过 normalizeFileName；
 *  - backup() 里两处内联 mode 判定（Backup.kt:332 / :347）。
 *
 * 为什么单独成文件：这两段没有平台依赖，`cases/webdav-backup-chain` 按 replay-plan 原样复制成 .ts 后
 * 在 Node 里逐项对拍；留在 Backup.ets 里会被 `@kit.*` import 挡住（同 help/http/OhosHttpMethod.ets
 * 从 OhosHttpEngine.ets 抽出的既有先例）。抽取本身不改判定，只是把纯函数挪到可重放的边界。
 */

import { normalizeFileName } from '../../utils/StringExtensions';

/** 上游 getNowZipFileName()：nowMillis 显式传入，便于按固定时间基准断言。 */
export function backupZipFileName(deviceName: string, nowMillis: number): string {
  const date = new Date(nowMillis);
  const day: string = date.getFullYear().toString() + '-'
    + pad2(date.getMonth() + 1) + '-' + pad2(date.getDate());
  const raw: string = deviceName.length > 0
    ? 'backup' + day + '-' + deviceName + '.zip'
    : 'backup' + day + '.zip';
  // 上游 getNowZipFileName() 末尾的 .normalizeFileName()（Backup.kt:117）
  return normalizeFileName(raw);
}

function pad2(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

/** 上游 backup() 两条模式分支的判定结果（Backup.kt:332 的 mode=="both"||"local"、:347 的 "webdav"） */
export class BackupModeTargets {
  readonly local: boolean;
  readonly webdav: boolean;

  constructor(local: boolean, webdav: boolean) {
    this.local = local;
    this.webdav = webdav;
  }
}

/**
 * 上游只认 "both" / "local" / "webdav" 三个字面量，其余值两条分支都不走（与上游一致）。
 */
export function backupModeTargets(mode: string): BackupModeTargets {
  return new BackupModeTargets(
    mode === 'both' || mode === 'local',
    mode === 'both' || mode === 'webdav');
}
