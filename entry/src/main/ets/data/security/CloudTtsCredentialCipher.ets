import { huks } from '@kit.UniversalKeystoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

/**
 * CloudTtsCredentialCipher —— 上游 data/security/CloudTtsCredentialCipher.kt（65 行）逐项复刻。
 *
 * 用途（上游注释，语义保留）：云 TTS 凭据在进入 Room 或数据库备份之前先加密。
 *
 * 平台替换（C 类，写清可证/失效范围）：
 *  - 上游用 AndroidKeyStore + AES/GCM/NoPadding（密钥不可导出，存于系统 keystore）；
 *    本端用 HUKS（@kit.UniversalKeystoreKit）AES-256-GCM 对称密钥，别名与原 KEY_ALIAS 一致，
 *    密钥同样由系统托管、不落明文——等价替换，不是明文占位。
 *  - 落盘格式：'enc:v1:' + Base64(nonce(12) || ciphertext || tag(16))，与上游 iv||doFinal 同布局
 *    （GCM 的 doFinal 输出末尾即 16 字节 tag）。
 *  - 可证范围：encrypt/decrypt 往返、空串与已加密串直通、解密失败回落空串。
 *    失效范围：与 Android 侧密文互不可解（密钥各自在系统 keystore 内，跨端迁移需重录凭据）。
 *
 * 形态差异：上游 @Synchronized 同步方法返回 String；HUKS 会话是异步 API，本端返回 Promise<string>。
 * 参考：HarmonyOS 加解密(ArkTS) huks-encryption-decryption-arkts（AES/GCM/NoPadding 用例）。
 */
export class CloudTtsCredentialCipher {
  /** 上游 const val PREFIX = "enc:v1:" */
  private static readonly PREFIX: string = 'enc:v1:';
  /** 上游 const val KEY_ALIAS = "legado_cloud_tts_credentials_v1" */
  private static readonly KEY_ALIAS: string = 'legado_cloud_tts_credentials_v1';
  /** 上游 IV_LENGTH_BYTES = 12（GCM 推荐 nonce 长度） */
  private static readonly NONCE_LENGTH: number = 12;
  /** 上游 GCM_TAG_LENGTH_BITS = 128 -> 16 字节 */
  private static readonly TAG_LENGTH: number = 16;

  /**
   * 上游 fun encrypt(value: String): String
   * 空串或已带前缀的串原样返回（幂等，避免重复加密）。
   */
  async encrypt(value: string): Promise<string> {
    if (value.length === 0 || value.startsWith(CloudTtsCredentialCipher.PREFIX)) {
      return value;
    }
    await CloudTtsCredentialCipher.ensureKey();
    const nonce: Uint8Array = cryptoFramework.createRandom()
      .generateRandomSync(CloudTtsCredentialCipher.NONCE_LENGTH).data;
    const plain: Uint8Array = CloudTtsCredentialCipher.stringToBytes(value);
    const parts: huks.HuksParam[] = [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
      { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce }
    ];
    const options: huks.HuksOptions = { properties: parts, inData: plain };
    const session = await huks.initSession(CloudTtsCredentialCipher.KEY_ALIAS, options);
    const result = await huks.finishSession(session.handle, options);
    const sealed: Uint8Array = result.outData as Uint8Array;
    // nonce || (ciphertext + tag)：与上游 iv + doFinal 同布局
    const payload: Uint8Array = new Uint8Array(nonce.length + sealed.length);
    payload.set(nonce, 0);
    payload.set(sealed, nonce.length);
    const b64: string = new util.Base64Helper().encodeToStringSync(payload);
    return CloudTtsCredentialCipher.PREFIX + b64;
  }

  /**
   * 上游 fun decrypt(value: String): String
   * 不以 enc:v1: 开头（含空串）原样返回；解密失败回落空串（上游 runCatching().getOrDefault("")）。
   */
  async decrypt(value: string): Promise<string> {
    if (value.length === 0 || !value.startsWith(CloudTtsCredentialCipher.PREFIX)) {
      return value;
    }
    try {
      await CloudTtsCredentialCipher.ensureKey();
      const body: string = value.substring(CloudTtsCredentialCipher.PREFIX.length);
      const payload: Uint8Array = new util.Base64Helper().decodeSync(body);
      if (payload.length <= CloudTtsCredentialCipher.NONCE_LENGTH + CloudTtsCredentialCipher.TAG_LENGTH) {
        return '';
      }
      const nonce: Uint8Array = payload.slice(0, CloudTtsCredentialCipher.NONCE_LENGTH);
      const tagStart: number = payload.length - CloudTtsCredentialCipher.TAG_LENGTH;
      const sealed: Uint8Array = payload.slice(CloudTtsCredentialCipher.NONCE_LENGTH, tagStart);
      const tag: Uint8Array = payload.slice(tagStart, payload.length);
      const parts: huks.HuksParam[] = [
        { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
        { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
        { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
        { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
        { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
        { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
        { tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: tag }
      ];
      const options: huks.HuksOptions = { properties: parts, inData: sealed };
      const session = await huks.initSession(CloudTtsCredentialCipher.KEY_ALIAS, options);
      const result = await huks.finishSession(session.handle, options);
      return CloudTtsCredentialCipher.bytesToString(result.outData as Uint8Array);
    } catch (error) {
      return '';
    }
  }

  /** 上游 getOrCreateKey()：已有密钥直接复用，否则生成 AES-256-GCM 不可导出密钥（HUKS 托管） */
  private static async ensureKey(): Promise<void> {
    const exists: boolean = await huks.hasKeyItem(CloudTtsCredentialCipher.KEY_ALIAS, { properties: [] });
    if (exists) {
      return;
    }
    const parts: huks.HuksParam[] = [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      {
        tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
      },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM }
    ];
    await huks.generateKeyItem(CloudTtsCredentialCipher.KEY_ALIAS, { properties: parts });
  }

  private static stringToBytes(value: string): Uint8Array {
    const buffer: Uint8Array = new Uint8Array(value.length);
    for (let i = 0; i < value.length; i++) {
      buffer[i] = value.charCodeAt(i) & 0xFF;
    }
    return buffer;
  }

  private static bytesToString(value: Uint8Array): string {
    let text: string = '';
    for (let i = 0; i < value.length; i++) {
      text += String.fromCharCode(value[i]);
    }
    return text;
  }
}
