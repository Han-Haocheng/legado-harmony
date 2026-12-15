import { Logger } from '../../../../utils/AppLog';

/**
 * 章节标题朗读（上游 BaseReadAloudService.shouldReadChapterTitle 的 ArkTS 等价物）。
 *
 * 上游对照：service/BaseReadAloudService.kt:483,548-565 ——
 *   val startsAtChapterBeginning = preparedReadAloudNumber == 0
 *   val shouldReadChapterTitle = !moveToLast && startsAtChapterBeginning &&
 *           preparedChapter.title.isNotBlank()
 *   if (shouldReadChapterTitle) {
 *       preparedContentList = listOf(preparedChapter.title.trim()) + preparedContentList
 *       preparedContentChapterPositions = listOf(null) + preparedContentChapterPositions
 *       preparedNowSpeak = 0; preparedParagraphStartPos = 0; preparedReadAloudNumber = 0
 *   }
 *
 * 本端差异（平台替身，登记见 docs/known-deviations.md「朗读后台通知/锁屏键」节）：
 *   上游用 List<Int?> 里的 null 标「这一条是标题、没有章节坐标」；ArkTS 不支持元素级
 *   可空数字数组，改成同形的 titleCueCount 计数 + 首条 titleCue 标记，语义等价：
 *   位置数组仍只含正文条目的坐标，ctl/进度换算时按 titleCueCount 平移。
 *
 * 上游没有独立的「念章节标题」偏好键（pref_config_aloud.xml 无此项，
 * PreferKey.kt 也无对应常量），所以本端不新造偏好键：开关语义 = 上游的
 * shouldReadChapterTitle（见 assertShouldReadChapterTitle，由 case 对拍）。
 */

/** 上游 moveToLast（toLast）为真时跳到章末，不念标题。 */
export const MOVE_TO_LAST_TITLE_CUE: boolean = false;

/**
 * 上游 shouldReadChapterTitle 的三项判据（纯函数）。
 *
 * @param startsAtChapterBeginning 上游 preparedReadAloudNumber == 0
 * @param chapterTitle 上游 preparedChapter.title
 * @param moveToLast 上游 toLast
 */
export function shouldReadChapterTitle(startsAtChapterBeginning: boolean,
  chapterTitle: string, moveToLast: boolean): boolean {
  return !moveToLast && startsAtChapterBeginning && chapterTitle.trim().length > 0;
}

/** 一条朗读单元在章节内的坐标；titleCue=true 表示这是章首标题条，不占正文坐标。 */
export class ReadAloudTitleCueUnit {
  text: string = '';
  chapterPosition: number = -1;
  titleCue: boolean = false;
}

/** 上游 withChapterTitle / listOf(title) + listOf(null) 的结果。 */
export class ReadAloudTitleCuePlan {
  contentList: string[] = [];
  paragraphPositions: number[] = [];
  /** 前置的标题条数量（0 或 1）。 */
  titleCueCount: number = 0;
  nowSpeak: number = 0;
  paragraphStartPos: number = 0;
  readAloudNumber: number = 0;
}

/**
 * 上游 :548-565 的等价实现：章首起播且标题非空时，把标题作为第一条朗读单元插到最前面。
 *
 * @param contentList 上游 preparedContentList（正文条目，去标记由调用方负责）
 * @param paragraphPositions 上游 preparedContentChapterPositions（正文坐标，与 contentList 等长）
 * @param startPosition 上游 preparedReadAloudNumber（章内绝对起始位置）
 */
export function buildChapterTitleCue(contentList: string[], paragraphPositions: number[],
  chapterTitle: string, startPosition: number, moveToLast: boolean): ReadAloudTitleCuePlan {
  const plan = new ReadAloudTitleCuePlan();
  const startsAtChapterBeginning: boolean = startPosition === 0;
  const readTitle: boolean = shouldReadChapterTitle(startsAtChapterBeginning,
    chapterTitle, moveToLast);
  if (!readTitle) {
    plan.contentList = contentList;
    plan.paragraphPositions = paragraphPositions;
    return plan;
  }
  const trimmed: string = chapterTitle.trim();
  const merged: string[] = [trimmed];
  for (const text of contentList) {
    merged.push(text);
  }
  plan.contentList = merged;
  plan.paragraphPositions = paragraphPositions;
  plan.titleCueCount = 1;
  plan.nowSpeak = 0;
  plan.paragraphStartPos = 0;
  plan.readAloudNumber = 0;
  Logger.info('ReadAloud: 章首朗读标题 title=' + trimmed);
  return plan;
}

/** 上游 isChapterTitleAt(nowSpeak)：当前朗读条是不是章首标题条。 */
export function isChapterTitleAt(nowSpeak: number, titleCueCount: number): boolean {
  return titleCueCount > 0 && nowSpeak === 0;
}

/** 上游 contentChapterPositions[index] 的等价读取；标题条返回 null（无正文坐标）。 */
export function titleCueChapterPositionAt(index: number, titleCueCount: number,
  paragraphPositions: number[]): number | null {
  if (isChapterTitleAt(index, titleCueCount)) {
    return null;
  }
  const bodyIndex: number = index - titleCueCount;
  if (bodyIndex < 0 || bodyIndex >= paragraphPositions.length) {
    return null;
  }
  return paragraphPositions[bodyIndex];
}
