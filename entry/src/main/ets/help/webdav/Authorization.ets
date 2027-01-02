/**
 * 上游 lib/webdav/Authorization.kt（29 行）的 1:1 落地。
 *
 * 差异（平台边界）：
 *  - 上游用 okhttp3.Credentials.basic(username, password, charset)，默认字符集 ISO_8859_1
 *    （Authorization.kt:9-13）。ArkTS 没有 okhttp Credentials，本文件自己按 ISO-8859-1
 *    逐字符取低 8 位再 Base64，字节与上游一致（非 ASCII 用户名按上游语义截断，不抛错）。
 *  - 上游两个次构造（serverID / WebDavConfig，Authorization.kt:24-31）：ArkTS 无构造重载，
 *    由调用方（RemoteBookRepository）先取 Server.getWebDavConfig() 再以 username/password 构造；
 *    serverID 形态（查 appDb.serverDao）同样走调用方查表，本类保持纯值对象。
 *  - Base64：@kit.ArkTS 的 util.Base64Helper（/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/
 *    @ohos.util.d.ts:1739 class Base64Helper、:1790 encodeToStringSync）。
 */
import { util } from '@kit.ArkTS';

export class Authorization {
  readonly username: string;
  readonly password: string;
  /** 上游 var name = "Authorization" */
  readonly name: string = 'Authorization';
  /** 上游 val data: String = Credentials.basic(username, password, ISO_8859_1) */
  readonly data: string;

  constructor(username: string, password: string) {
    this.username = username;
    this.password = password;
    this.data = 'Basic ' + encodeBase64(iso88591Bytes(username + ':' + password));
  }

  /** 上游 override fun toString() = "$username:$password" */
  toString(): string {
    return this.username + ':' + this.password;
  }
}

/** java Charset ISO_8859_1 编码：每个 UTF-16 码元取低 8 位（与 Java String.getBytes(ISO_8859_1) 一致） */
function iso88591Bytes(text: string): Uint8Array {
  const out: Uint8Array = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) {
    out[i] = text.charCodeAt(i) & 0xFF;
  }
  return out;
}

function encodeBase64(bytes: Uint8Array): string {
  return new util.Base64Helper().encodeToStringSync(bytes);
}
