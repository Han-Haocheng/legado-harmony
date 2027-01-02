/**
 * 上游 help/storage/BackupAES.kt（10 行）1:1 落地：备份加密器。
 *
 *   class BackupAES : SymmetricCryptoAndroid(
 *       "AES",
 *       MD5Utils.md5Encode(LocalConfig.password ?: "").encodeToByteArray(0, 16)
 *   )
 *
 * 逐项对齐：算法固定 "AES"（→ AES/ECB/PKCS5Padding）；密钥 = MD5(本地密码) 的 32 位小写 hex 字符串的
 * UTF-8 字节前 16 字节（16 字节 = AES-128 密钥）。MD5 复用 utils/MD5Utils.ets#md5Encode（canonical），
 * UTF-8 复用 utils/Charsets.ets#utf8Encode（canonical），不另写第二份。
 * LocalConfig 复用 help/config/LocalConfig.ets（#728 H3 落地）；password 为 null 时按 "" 取 MD5（同上游 ?:）。
 *
 * 证据边界：golden cases/help-h4-crypto 场景 backupAes（k1=test-password / null / 空串 / k2），
 * golden 侧 LocalConfig 为最小 stub（仅 password var），不等于真实 Android SharedPreferences/DataStore。
 */
import { SymmetricCryptoAndroid } from '../crypto/SymmetricCryptoAndroid';
import { LocalConfig } from '../config/LocalConfig';
import { md5Encode } from '../../utils/MD5Utils';
import { utf8Encode } from '../../utils/Charsets';

function deriveBackupKey(): Uint8Array {
  const password: string | null = LocalConfig.password;
  const digestHex: string = md5Encode(password === null ? '' : password);
  return utf8Encode(digestHex).slice(0, 16);
}

export class BackupAES extends SymmetricCryptoAndroid {
  constructor() {
    super('AES', deriveBackupKey());
  }
}
