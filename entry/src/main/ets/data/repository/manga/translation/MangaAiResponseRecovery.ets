/**
 * MangaAiResponseRecovery —— 上游 MangaAiResponseRecovery.kt（48 行）逐项复刻。
 * 修复可以补全被截断的响应，但**不能丢弃或改写已经读出的可用文本**；
 * 无效 ID 只有在源文本唯一匹配时才允许模型重新绑定，绝不按数组位置把未知 ID 映射到本地候选。
 *
 * 依赖已就位：JSON 树读取用 `domain/model/manga/MangaJsonElement.ets`（`mangaParseJsonElement`，
 * 宽容降级返回 null、保留数字原文、区分 isString），不再依赖 kotlinx。
 *
 * 静默数值差异 / 语义陷阱（不会报错只会计错，审计先看这里）：
 *  1. `index >= previousIndex` 用的是**原始 regions 下标**，不是过滤后序号；写成过滤序号会放过乱序。
 *  2. `matches.size == 1` 是「唯一匹配」硬约束，改成 `>= 1` 会让歧义时静默选中第一个。
 *  3. `idCounts[id] == 1` 只统计 blocks 内出现次数，不是全局唯一。
 *  4. 换行归一化顺序：先 `\r\n`→`\n` 再 `\r`→`\n`；反过来 CRLF 会变两个换行。
 *  5. `root["regions"] ?: root["translations"]` 是**取到 null 才回退**，不是取空数组才回退。
 *  6. 空 blocks + noText=true 是**唯一**允许 after.noText 的分支，其余情况不校验 noText。
 *  7. 代码块剥离：`substringAfter('\n')` 没有换行时返回**原串本身**（Kotlin 语义），不是空串。
 *
 * 形态差异：`require(x) { msg }` -> `if (!(x)) throw new Error(msg)`；`groupingBy {}.eachCount()` -> Map 手动聚合；
 * `?.let` 链 -> 显式 null 判定；`region.translation.lines()` -> 共享的 `mangaSplitLines`（与 MangaSourceColumns 同一实现）。
 */
import {
  MangaAiTypesetting,
} from '../../../../domain/model/manga/MangaAiTypesetting';
import {
  MangaJsonArray,
  MangaJsonElement,
  MangaJsonKind,
  MangaJsonObject,
  MangaJsonPrimitive,
  mangaParseJsonElement,
} from '../../../../domain/model/manga/MangaJsonElement';
import { mangaAiLinesPreserveText } from '../../../../domain/model/manga/MangaAiTypesetting';
import { MangaTranslatedRegion, MangaTranslationPlan } from '../../../../domain/model/manga/MangaTranslation';
import { mangaSplitLines } from './MangaSourceColumns';

/** 上游 `JsonObject.string(key)`：非空白字符串才返回值。 */
function blockString(block: MangaJsonObject, key: string): string | null {
  const element = block.get(key);
  if (element === null || element.kind !== MangaJsonKind.STRING) {
    return null;
  }
  const content = (element as MangaJsonPrimitive).content;
  return content.trim().length > 0 ? content : null;
}

export function validateMangaAiResponseCorrection(before: string, after: MangaTranslationPlan,
  knownIds: Set<string> | null = null): void {
  const trimmed = before.trim();
  let clean = trimmed;
  if (trimmed.startsWith('```')) {
    // 上游 substringAfter('\n')：没有换行时返回原串本身
    const newline = trimmed.indexOf('\n');
    const body = newline < 0 ? trimmed : trimmed.substring(newline + 1);
    const lastFence = body.lastIndexOf('```');
    clean = (lastFence < 0 ? body : body.substring(0, lastFence)).trim();
  }
  const rootElement = mangaParseJsonElement(clean);
  if (rootElement === null || rootElement.kind !== MangaJsonKind.OBJECT) {
    // 语法上被截断的响应没有可锁定的文本契约：放行，交给正常解析器与本地身份检查
    return;
  }
  const root = rootElement as MangaJsonObject;
  const regionsElement = root.get('regions') !== null ? root.get('regions') : root.get('translations');
  if (regionsElement === null || regionsElement.kind !== MangaJsonKind.ARRAY) {
    return;
  }
  const blocks: MangaJsonObject[] = [];
  for (const item of (regionsElement as MangaJsonArray).items) {
    if (item.kind === MangaJsonKind.OBJECT) {
      blocks.push(item as MangaJsonObject);
    }
  }
  if (blocks.length === 0) {
    const noTextElement = root.get('noText');
    let noTextTrue = false;
    if (noTextElement !== null && noTextElement.kind === MangaJsonKind.BOOLEAN) {
      noTextTrue = (noTextElement as MangaJsonPrimitive).booleanOrNull() === true;
    }
    if (noTextTrue && !after.noText) {
      throw new Error('AI correction changed no-text result');
    }
  }
  const idCounts = new Map<string, number>();
  for (const block of blocks) {
    const id = blockString(block, 'id');
    if (id === null) {
      continue;
    }
    const count = idCounts.get(id);
    idCounts.set(id, count === undefined ? 1 : count + 1);
  }
  let previousIndex = -1;
  for (const block of blocks) {
    const original = blockString(block, 'original');
    const translation = blockString(block, 'translation') !== null
      ? blockString(block, 'translation')
      : typesettingLines(block);
    if (original === null && translation === null) {
      continue;
    }
    const id = blockString(block, 'id');
    const count = id === null ? 0 : (idCounts.get(id) === undefined ? 0 : idCounts.get(id) as number);
    const fixedId = id !== null && count === 1 &&
      (knownIds === null || knownIds.has(id) || id.startsWith('free-'));
    const matches: number[] = [];
    for (let index = 0; index < after.regions.length; index++) {
      const region: MangaTranslatedRegion = after.regions[index];
      if (fixedId) {
        if (region.id === id) {
          matches.push(index);
        }
        continue;
      }
      if (original !== null && mangaAiLinesPreserveText([region.original], original)) {
        matches.push(index);
      }
    }
    if (matches.length !== 1) {
      throw new Error('AI correction changed text region IDs or omitted completed source');
    }
    const index = matches[0];
    const region = after.regions[index];
    if (index < previousIndex) {
      throw new Error('AI correction changed text reading order');
    }
    previousIndex = index;
    if (original !== null && !mangaAiLinesPreserveText([region.original], original)) {
      throw new Error('AI correction changed source text');
    }
    if (translation !== null) {
      const typesetting: MangaAiTypesetting | null = region.typesetting;
      const current = typesetting === null ? mangaSplitLines(region.translation) : typesetting.lines;
      if (!mangaAiLinesPreserveText(current, translation)) {
        throw new Error('AI correction changed text or omitted translation');
      }
    }
  }
}

/** 上游 `block["typesetting"]["lines"]` 的取值与归一化。 */
function typesettingLines(block: MangaJsonObject): string | null {
  const typesetting = block.get('typesetting');
  if (typesetting === null || typesetting.kind !== MangaJsonKind.OBJECT) {
    return null;
  }
  const raw = (typesetting as MangaJsonObject).get('lines');
  if (raw === null) {
    return null;
  }
  let joined: string | null = null;
  if (raw.kind === MangaJsonKind.STRING) {
    joined = (raw as MangaJsonPrimitive).content;
  } else if (raw.kind === MangaJsonKind.ARRAY) {
    const items = (raw as MangaJsonArray).items;
    const parts: string[] = [];
    let allStrings = true;
    for (const item of items) {
      if (item.kind !== MangaJsonKind.STRING) {
        allStrings = false;
        break;
      }
      parts.push((item as MangaJsonPrimitive).content);
    }
    if (allStrings) {
      joined = parts.join('\n');
    }
  }
  if (joined === null) {
    return null;
  }
  // 先 CRLF 再 CR：反过来 CRLF 会变成两个换行
  let normalized = joined.split('\r\n').join('\n');
  normalized = normalized.split('\r').join('\n');
  normalized = normalized.split('\t').join(' ');
  return normalized;
}

