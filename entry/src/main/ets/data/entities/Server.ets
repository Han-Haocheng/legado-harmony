/**
 * Server — 上游 data/entities/Server.kt（57 行）的数据类逐项复刻（字段名、顺序、默认值）+ 方法面。
 * Room 表 servers；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游 TYPE 枚举在本端沿用既有 string 口径（'WEBDAV'，与 RemoteBookScreen/config JSON 同值）。
 */
export class Server {
  id: number = Date.now();
  name: string = '';
  /** 上游 TYPE.WEBDAV */
  type: string = 'WEBDAV';
  config: string | null = null;
  sortNumber: number = 0;

  /**
   * 上游 fun getWebDavConfig(): WebDavConfig?（Server.kt:46-48）：
   *   if (type == TYPE.WEBDAV) GSON.fromJsonObject<WebDavConfig>(config).getOrNull() else null
   * 本端 JSON.parse 等价：非 WEBDAV / config 缺失 / 非 JSON 对象一律 null；字段缺失按空串（见 README 口径）。
   */
  getWebDavConfig(): WebDavConfig | null {
    if (this.type !== Server.TYPE_WEBDAV) {
      return null;
    }
    const json: string | null = this.config;
    if (json === null) {
      return null;
    }
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(json) as Record<string, Object>;
    } catch (err) {
      return null;
    }
    if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return null;
    }
    return new WebDavConfig(readString(parsed, 'url'), readString(parsed, 'username'),
      readString(parsed, 'password'));
  }

  /** 上游 enum class TYPE { WEBDAV } 的值（本端字段类型沿用 string） */
  static readonly TYPE_WEBDAV: string = 'WEBDAV';
}

/** 上游 data class WebDavConfig(var url: String, var username: String, var password: String)（Server.kt:50-55） */
export class WebDavConfig {
  url: string;
  username: string;
  password: string;

  constructor(url: string, username: string, password: string) {
    this.url = url;
    this.username = username;
    this.password = password;
  }
}

function readString(json: Record<string, Object>, key: string): string {
  const value: Object = json[key];
  if (typeof value === 'string') {
    return value as string;
  }
  return '';
}
