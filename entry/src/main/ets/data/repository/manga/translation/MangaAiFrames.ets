/**
 * MangaAiFrames —— 上游 MangaAiFrames.kt（19 行）逐项复刻。
 * 校验 AI 返回的坐标属于同一张图帧（不同图帧绝不能被静默重定基）。
 *
 * TODO(依赖 kotlinx.serialization)：上游用 MangaTranslationPlan.json 解析响应、取 frame 再
 * decodeFromJsonElement<MangaAiFrame> 与 expected 比较。产品侧的解码层同样是 TODO
 * （domain/model/manga/MangaTranslation.ets 的 parse/translateDetected），这里不能用手写 JSON.parse 冒充：
 * 宽松解码语义（未知键、缺省值、往返相等）不一致会让「旧短响应仍可读」这条规则失效。
 * 已实现：代码围栏剥离 stripMangaAiFence（纯字符串，与上游一致）。
 */

export class MangaAiFrame {
  readonly id: string;
  readonly width: number;
  readonly height: number;

  constructor(id: string, width: number, height: number) {
    this.id = id;
    this.width = width;
    this.height = height;
  }

  equals(other: MangaAiFrame): boolean {
    return this.id === other.id && this.width === other.width && this.height === other.height;
  }
}

/** 上游 clean：trim 后若以 ``` 开头，取首个换行之后到最后一个 ``` 之前。 */
export function stripMangaAiFence(response: string): string {
  const trimmed = response.trim();
  if (!trimmed.startsWith('```')) {
    return trimmed;
  }
  const newlineIndex = trimmed.indexOf('\n');
  const body = newlineIndex < 0 ? '' : trimmed.substring(newlineIndex + 1);
  const lastFence = body.lastIndexOf('```');
  return (lastFence < 0 ? body : body.substring(0, lastFence)).trim();
}

export function validateMangaAiFrame(response: string, expected: MangaAiFrame): void {
  const clean = stripMangaAiFence(response);
  if (clean.length === 0) {
    return;
  }
  // TODO(依赖 kotlinx.serialization)：取 clean 的 frame 字段；缺省或 JsonNull 放行，存在则必须与 expected 相等，
  // 否则抛 'AI coordinates refer to a different image frame'。
  throw new Error('TODO: validateMangaAiFrame 依赖 MangaTranslationPlan.json（kotlinx.serialization），尚未落地');
}
