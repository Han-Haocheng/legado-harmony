import { ConfigEntry, ConfigKind, ConfigValue } from '../../service/backup/model/ConfigValue';
import { PreferKeys } from '../../constant/PreferKeys';

/**
 * 逐行转写上游 `help/storage/RestoreConfigNormalizer.kt`（58 行）。
 *
 * 把 config.xml 解析出的原始键值规整为可直接批量写入设置存储的表：
 * - webDavPassword：AES 解密；解密失败时本地无密码则保留原文，否则丢弃；
 * - Double 转 Float；
 * - 旧版书详情背景模糊键拆分补写两个新背景键（备份中缺新键且未被忽略时）；
 * - 过滤忽略键与空值。
 */
export function normalizeConfigMap(
  map: ConfigEntry[],
  keyIsNotIgnore: (key: string) => boolean,
  decryptWebDavPassword: (raw: string) => string | null,
  hasLocalWebDavPassword: boolean,
): ConfigEntry[] {
  const finalMap = new Map<string, ConfigValue>();
  for (const entry of map) {
    const key = entry.key;
    if (!keyIsNotIgnore(key)) {
      continue;
    }
    if (key === PreferKeys.showBrightnessView || key === PreferKeys.brightnessVwPos) {
      continue;
    }
    if (key === PreferKeys.webDavPassword) {
      const raw = entry.value.plain();
      const decrypted = decryptWebDavPassword(raw);
      const password = decrypted !== null ? decrypted : (hasLocalWebDavPassword ? null : raw);
      if (password !== null) {
        finalMap.set(key, ConfigValue.ofString(password));
      }
      continue;
    }
    const kind = entry.value.kind;
    if (kind === ConfigKind.Double) {
      finalMap.set(key, ConfigValue.ofFloat(entry.value.num));
    } else if (kind === ConfigKind.Int || kind === ConfigKind.Boolean
      || kind === ConfigKind.Long || kind === ConfigKind.Float || kind === ConfigKind.String) {
      finalMap.set(key, entry.value);
    }
  }

  applyLegacyKey(
    map, finalMap, keyIsNotIgnore,
    PreferKeys.showBrightnessView, PreferKeys.readBrightnessMode,
  );
  applyLegacyKey(
    map, finalMap, keyIsNotIgnore,
    PreferKeys.brightnessVwPos, PreferKeys.readBrightnessControlPosition,
  );

  const legacy = findEntry(map, PreferKeys.bookInfoBackgroundBlur);
  if (legacy !== null && legacy.value.kind === ConfigKind.String
    && keyIsNotIgnore(PreferKeys.bookInfoBackgroundBlur)) {
    const newKeys: string[] = [
      PreferKeys.bookInfoNetworkCoverBackground,
      PreferKeys.bookInfoDefaultCoverBackground,
    ];
    for (const newKey of newKeys) {
      if (!containsKey(map, newKey) && keyIsNotIgnore(newKey)) {
        finalMap.set(newKey, ConfigValue.ofString(legacy.value.text));
      }
    }
  }
  return Array.from(finalMap.entries()).map((pair) => new ConfigEntry(pair[0], pair[1]));
}

function applyLegacyKey(
  map: ConfigEntry[],
  finalMap: Map<string, ConfigValue>,
  keyIsNotIgnore: (key: string) => boolean,
  legacyKey: string,
  newKey: string,
): void {
  if (containsKey(map, newKey)) {
    return;
  }
  if (!keyIsNotIgnore(newKey)) {
    return;
  }
  const legacy = findEntry(map, legacyKey);
  if (legacy === null) {
    return;
  }
  if (legacy.value.kind === ConfigKind.String) {
    finalMap.set(newKey, ConfigValue.ofString(legacy.value.text));
  } else if (legacy.value.kind === ConfigKind.Boolean) {
    finalMap.set(newKey, ConfigValue.ofString(legacy.value.flag ? '1' : '0'));
  }
}

function findEntry(map: ConfigEntry[], key: string): ConfigEntry | null {
  for (const entry of map) {
    if (entry.key === key) {
      return entry;
    }
  }
  return null;
}

function containsKey(map: ConfigEntry[], key: string): boolean {
  for (const entry of map) {
    if (entry.key === key) {
      return true;
    }
  }
  return false;
}
