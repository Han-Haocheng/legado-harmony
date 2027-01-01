/**
 * 上游：app/src/main/java/io/legado/app/help/IntentData.kt（31 行）
 *
 * Intent 大对象暂存 map。1:1：object IntentData → 静态类；put(key, data) / put(data) / get(key)
 * 的语义（null 数据不写 map 但仍返回 key；get 读取后移除；key 为 null 返回 null）。
 *
 * 平台边界：
 *  - Kotlin 重载 put(key, data) / put(data) → ArkTS 无重载，第二个拆名 putData(data)；
 *  - System.currentTimeMillis() → Date.now()（毫秒时间戳字符串）；
 *  - @Synchronized → ArkTS 单线程事件循环下不再加锁；
 *  - 泛型 <T> get<T>(key): T? → 擦除为 Object | null（调用方自行转型，与 Kotlin 擦除后 as? T 同义）。
 */
export class IntentData {
  private static bigData: Map<string, Object> = new Map<string, Object>();

  /** 上游 @Synchronized fun put(key: String, data: Any?): String */
  static put(key: string, data: Object | null): string {
    if (data !== null) {
      IntentData.bigData.set(key, data);
    }
    return key;
  }

  /** 上游 @Synchronized fun put(data: Any?): String（key = System.currentTimeMillis().toString()） */
  static putData(data: Object | null): string {
    const key: string = Date.now().toString();
    if (data !== null) {
      IntentData.bigData.set(key, data);
    }
    return key;
  }

  /** 上游 @Synchronized fun <T> get(key: String?): T?（读取后移除） */
  static get(key: string | null): Object | null {
    if (key === null) {
      return null;
    }
    const data: Object | null = IntentData.bigData.has(key) ? IntentData.bigData.get(key) as Object : null;
    IntentData.bigData.delete(key);
    return data;
  }
}
