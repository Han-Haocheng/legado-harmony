/**
 * BaseBook — 上游 data/entities/BaseBook.kt 的接口骨架（52 行）。
 *
 * 上游形态：`interface BaseBook : RuleDataInterface`，被 Book / SearchBook 等实体实现。
 * 本端只搬**数据面契约**（字段 + 方法签名 + 纯计算），方法体依赖缺失层的按方法留 TODO。
 *
 * 依赖缺口（逐个方法见 TODO）：
 *  1. `RuleDataInterface`：上游父接口（variableMap / getVariable / putVariable / bigVariable），本端未落地 →
 *     四个变量读写方法只能声明，不能给实现。
 *  2. `GSON`（io.legado.app.utils.GSON）：本端 JSON 走内置 `JSON.stringify/parse`，没有 Gson 的
 *     `toJson(variableMap)` 语义（Gson 会跳过 null 字段）→ putVariable 的写回留 TODO。
 *  3. `RuleBigDataHelp`：上游把大变量落到文件，本端没有该存储层 → putBigVariable / getBigVariable 留 TODO。
 *  4. `splitNotBlank`：上游按 "," 与 "\n" 切分并去空白；本端没有该扩展函数，用下方纯函数
 *     baseBookKindList 等价实现（无依赖，已可直接用）。
 *
 * 说明：接口方法在 ArkTS 里不能带默认实现，所以上游的默认方法（getKindList）落成同文件的导出函数；
 * 其余带默认实现的方法只保留签名 + TODO，等依赖层落地后由实现类补齐，**不在此造替身**。
 */
export interface BaseBook {
  name: string;
  author: string;
  bookUrl: string;
  kind: string | null;
  wordCount: string | null;
  variable: string | null;
  infoHtml: string | null;
  tocHtml: string | null;

  /** TODO(依赖 RuleDataInterface + GSON): 上游 putVariable 先调父接口写 variableMap，再用 GSON 序列化写回 variable。
   * 本端缺 variableMap 存储与 Gson 语义，实现前不要用 JSON.stringify 冒充（Gson 跳过 null 键，行为不同）。 */
  putVariable(key: string, value: string | null): boolean;

  /** TODO(依赖 putVariable): 上游 putCustomVariable(value) = putVariable("custom", value)。 */
  putCustomVariable(value: string | null): void;

  /** TODO(依赖 RuleDataInterface.getVariable): 上游 getCustomVariable() = getVariable("custom")。 */
  getCustomVariable(): string;

  /** TODO(依赖 RuleBigDataHelp): 上游把大变量按 bookUrl 落到文件存储。 */
  putBigVariable(key: string, value: string | null): void;

  /** TODO(依赖 RuleBigDataHelp): 同上，读取侧。 */
  getBigVariable(key: string): string | null;
}

/**
 * 上游 BaseBook.getKindList() 的等价实现（纯计算，无依赖）：
 * wordCount 非空白则入列，kind 按 "," 与换行切分后追加，保持上游顺序。
 */
export function baseBookKindList(wordCount: string | null, kind: string | null): string[] {
  const kindList: string[] = [];
  if (wordCount !== null && wordCount.trim().length > 0) {
    kindList.push(wordCount);
  }
  if (kind !== null) {
    for (const part of kind.split(/[,\n]/)) {
      const item = part.trim();
      if (item.length > 0) {
        kindList.push(item);
      }
    }
  }
  return kindList;
}
