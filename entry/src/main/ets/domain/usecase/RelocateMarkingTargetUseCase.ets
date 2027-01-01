import { TextProcessAnchor } from '../model/BookContentProcessModels';

/**
 * 上游 domain/usecase/RelocateMarkingTargetUseCase.kt（46 行）的 1:1 落地。
 *
 * 形态差异（ArkTS 无嵌套类）：上游嵌套 data class Candidate / Target 与私有 Match
 * 顶层化为 RelocateMarkingCandidate / RelocateMarkingTarget / RelocateMatch，字段名与顺序不变。
 */
export class RelocateMarkingCandidate {
  readonly chapterIndex: number;
  readonly content: string;

  constructor(chapterIndex: number, content: string) {
    this.chapterIndex = chapterIndex;
    this.content = content;
  }
}

export class RelocateMarkingTarget {
  readonly chapterIndex: number;
  readonly chapterPosition: number;

  constructor(chapterIndex: number, chapterPosition: number) {
    this.chapterIndex = chapterIndex;
    this.chapterPosition = chapterPosition;
  }
}

class RelocateMatch {
  readonly target: RelocateMarkingTarget;
  readonly score: number;

  constructor(target: RelocateMarkingTarget, score: number) {
    this.target = target;
    this.score = score;
  }
}

/** Resolves a marking against content from the currently selected source. */
export class RelocateMarkingTargetUseCase {

  /** Returns only a unique best match, leaving ambiguous targets for user confirmation. */
  locate(anchor: TextProcessAnchor, candidates: RelocateMarkingCandidate[]): RelocateMarkingTarget | null {
    const matches: RelocateMatch[] = [];
    for (const candidate of candidates) {
      const positions: number[] = RelocateMarkingTargetUseCase.occurrences(candidate.content, anchor.selectedText);
      for (const position of positions) {
        matches.push(new RelocateMatch(
          new RelocateMarkingTarget(candidate.chapterIndex, position),
          RelocateMarkingTargetUseCase.score(candidate, position, anchor)));
      }
    }
    if (matches.length === 0) {
      return null;
    }
    let best: RelocateMatch = matches[0];
    for (const match of matches) {
      if (match.score > best.score) {
        best = match;
      }
    }
    let bestCount: number = 0;
    for (const match of matches) {
      if (match.score === best.score) {
        bestCount++;
      }
    }
    return bestCount === 1 ? best.target : null;
  }

  private static occurrences(content: string, text: string): number[] {
    const result: number[] = [];
    if (text.trim().length === 0) {
      return result;
    }
    let position: number = content.indexOf(text);
    while (position >= 0) {
      result.push(position);
      position = content.indexOf(text, position + text.length);
    }
    return result;
  }

  private static score(candidate: RelocateMarkingCandidate, position: number, anchor: TextProcessAnchor): number {
    const end: number = position + anchor.selectedText.length;
    let score: number = 0;
    if (anchor.contextBefore.trim().length > 0
      && candidate.content.substring(0, position).endsWith(anchor.contextBefore)) {
      score += 4;
    }
    if (anchor.contextAfter.trim().length > 0
      && candidate.content.substring(end).startsWith(anchor.contextAfter)) {
      score += 4;
    }
    return score;
  }
}
