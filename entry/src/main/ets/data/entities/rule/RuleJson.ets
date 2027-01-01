/**
 * 规则实体 JSON 传输辅助（7 个 rule 实体共用）。
 *
 * 上游没有 ArkTS 侧的等价物，下述三条语义由 Gson 侧承担：
 *  - 字段是 String?，GSON 注册了 StringJsonDeserializer（utils/GsonExtensions.kt:123-133）：
 *    JSON 字符串取内容、数字/布尔取 asString、对象/数组取 json.toString()、null / 缺字段 → null。
 *  - 每个 rule 类的 jsonDeserializer：JsonObject → 反射绑定；JsonPrimitive → INITIAL_GSON.fromJson(asString, Rule)
 *    （primitive 的内容本身是 JSON 文本）；其余（JsonNull / JsonArray）→ null。
 *  - 列文本入口是 GSON.fromJsonObject<Rule>(text)（BookSource.Converters）：坏 JSON / null / 空串
 *    一律 runCatching.getOrNull() → null；实体侧 parse(text) = JSON.parse → fromJsonElement。
 *
 * 边界：对象/数组字段取 JSON.stringify（与 Gson JsonElement.toString() 同为紧凑 JSON）；
 * 非法 primitive 内容按「没有该规则」返回 null（上游 fromJsonObject 也捕获成 null）。
 */

/** 规则字段值 → Gson StringJsonDeserializer 口径的 string | null */
export function ruleFieldText(value: Object | null | undefined): string | null {
  if (value === null || value === undefined) {
    return null;
  }
  if (typeof value === 'string') {
    return value as string;
  }
  if (typeof value === 'number') {
    return String(value as number);
  }
  if (typeof value === 'boolean') {
    return String(value as boolean);
  }
  return JSON.stringify(value);
}

/**
 * 规则元素 → 绑定的 JSON 对象（7 个 rule 类 jsonDeserializer 的公共分派）：
 *  JsonObject → 原样返回；JsonPrimitive 字符串 → INITIAL_GSON.fromJson(asString, Rule)（内容再解析成 JSON，
 *  内容仍是字符串 / 标量 / 数组 / 坏 JSON → null）；JsonNull / JsonArray / 数字 / 布尔 → null。
 *  与上游差别：上游数字 / 布尔 primitive 走 INITIAL_GSON.fromJson 会抛 JsonSyntaxException（列文本入口由
 *  fromJsonObject 捕获成 null；bookSource.json 顶层字段上游会抛），本端统一返回 null。
 */
export function ruleJsonElementObject(element: Object | null | undefined): Object | null {
  if (element === null || element === undefined) {
    return null;
  }
  if (typeof element === 'string') {
    try {
      const inner: Object = JSON.parse(element as string) as Object;
      if (inner !== null && typeof inner === 'object' && !Array.isArray(inner)) {
        return inner;
      }
      return null;
    } catch (err) {
      return null;
    }
  }
  if (typeof element === 'object' && !Array.isArray(element)) {
    return element;
  }
  return null;
}

/** 规则字段值 → 上游 toJson 口径：null 折成 undefined，交给 JSON.stringify 跳过该键（Gson 不写 null） */
export function ruleFieldJson(value: string | null): string | undefined {
  return value === null ? undefined : value;
}
