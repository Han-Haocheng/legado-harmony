/**
 * MangaAiResponseRecovery —— 上游 MangaAiResponseRecovery.kt（48 行）的**签名 + 契约**落地。
 * 修复可以补全被截断的响应，但**不能丢弃或改写已经读出的可用文本**；
 * 无效 ID 只有在源文本唯一匹配时才允许模型重新绑定，绝不按数组位置把未知 ID 映射到本地候选。
 *
 * 为什么是 TODO 而不是实现（与 `domain/model/manga/MangaAiTypesetting.ets` 同一裁决）：
 * 上游整段依赖 `kotlinx.serialization.json` 的 `JsonElement / JsonObject / JsonArray / JsonPrimitive` 树形读取
 * （`MangaTranslationPlan.json.parseToJsonElement(clean) as? JsonObject`），并对异常做 `catch (_: IllegalArgumentException) { null }`
 * 的宽容降级。本端没有这层宽松解码；用 `JSON.parse` 替代会改变失败面（不是宽容降级而是抛异常）与字面量语义
 * （`JsonPrimitive.isString` / `booleanOrNull` 在 `JSON.parse` 后无对应物），属于会静默改行为的替身，故只落契约。
 *
 * 依赖清单（落地前提，缺一不可）：
 *  ① JsonElement 树形读取（`parseToJsonElement` 等价物）+ `JsonObject.get` 可空取值；
 *  ② `JsonPrimitive.isString` / `.content` / `.booleanOrNull` 三件语义；
 *  ③ 宽容降级：解析失败返回 null 而不是抛错（上游 `catch (_: IllegalArgumentException)`）；
 *  ④ `mangaAiLinesPreserveText(lines, text)` —— 已实现，在 `domain/model/manga/MangaAiTypesetting.ets:153`。
 *
 * 上游行为（逐条抄录，补齐时照此实现，不要凭印象）：
 *  1. `clean = before.trim()`；若以 ``` 开头，取首个换行之后、最后一个 ``` 之前，再 trim；
 *  2. 解析失败或根不是 JsonObject -> 直接 return（不校验，放行）；
 *  3. `blocks = (root["regions"] ?: root["translations"]) as? JsonArray` 的 JsonObject 元素；取不到 -> return；
 *  4. 若 blocks 为空且 `root["noText"]` 布尔为 true -> `require(after.noText)`，否则抛 'AI correction changed no-text result'；
 *  5. `idCounts` = 各 block 的 id 出现次数；`previousIndex = -1`；
 *  6. 逐 block：original = string("original")（非空白字符串才算）；
 *     rawLines = block["typesetting"]["lines"]，JsonPrimitive 字符串则取 content，JsonArray 且元素全为字符串则 join("\n")，否则 null；
 *     再把 `\r\n`→`\n`、`\r`→`\n`、`\t`→空格；
 *     translation = string("translation") ?: lines（需非空白）；
 *  7. original 与 translation 都为 null -> 跳过该 block；
 *  8. fixedId = id 存在 && idCounts[id]==1 && (knownIds==null || id in knownIds || id 以 "free-" 开头)；
 *  9. matches = after.regions 中（fixedId 时 region.id==id；否则 original!=null 且 mangaAiLinesPreserveText([region.original], original)）的下标；
 * 10. `require(matches.size == 1)` 否则抛 'AI correction changed text region IDs or omitted completed source'；
 * 11. `require(index >= previousIndex)` 否则抛 'AI correction changed text reading order'；previousIndex = index；
 * 12. `require(original == null || preserve([region.original], original))` 否则抛 'AI correction changed source text'；
 * 13. `require(translation == null || preserve(region.typesetting?.lines ?: region.translation.lines(), translation))`
 *     否则抛 'AI correction changed text or omitted translation'。
 *
 * 静默数值差异 / 语义陷阱（不会报错只会计错，审计先看这里）：
 *  - `index >= previousIndex` 用的是**原始 regions 下标**，不是输出顺序；写成过滤后序号会放过乱序；
 *  - `matches.size == 1` 是「唯一匹配」硬约束，改成 `>= 1` 会让重绑定在歧义时静默选中第一个；
 *  - `idCounts[id] == 1` 只统计 blocks 内出现的次数，不是全局唯一；
 *  - 换行归一化顺序：先把 `\r\n` 换成 `\n` 再换 `\r`，反过来会把 CRLF 变成两个换行；
 *  - 空 blocks + noText 为 true 是**唯一**允许 after.noText 的分支，其余情况不校验 noText。
 */
import { MangaTranslationPlan } from '../../../../domain/model/manga/MangaTranslation';

export function validateMangaAiResponseCorrection(before: string, after: MangaTranslationPlan,
  knownIds: Set<string> | null = null): void {
  throw new Error('TODO: validateMangaAiResponseCorrection 依赖 kotlinx JsonElement 树形读取（宽松降级 + isString/booleanOrNull 语义），'
    + '尚未落地；见文件头依赖清单，不要用 JSON.parse 顶替');
}

