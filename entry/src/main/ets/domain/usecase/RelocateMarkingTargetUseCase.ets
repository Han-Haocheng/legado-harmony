import { TextProcessAnchor } from './SaveMarkingUseCase';

/**
 * 上游 domain/usecase/RelocateMarkingTargetUseCase.kt（46 行）的 1:1 落地。
 * 命中上下文加分后必须唯一最高分才返回目标，模糊命中留给用户确认（上游注释语义）。
 */
export class RelocateCandidate {
  chapterIndex: number;
  content: string;

  constructor(chapterIndex: number, content: string) {
    this.chapterIndex = chapterIndex;
    this.content = content;
  }
}

export class RelocateTarget {
  chapterIndex: number;
  chapterPosition: number;

  constructor(chapterIndex: number, chapterPosition: number) {
    this.chapterIndex = chapterIndex;
    this.chapterPosition = chapterPosition;
  }
}

/** 上游 private data class Match */
class RelocateMatch {
  target: RelocateTarget;
  score: number;

  constructor(target: RelocateTarget, score: number) {
    this.target = target;
    this.score = score;
  }
}

export class RelocateMarkingTargetUseCase {

  /** 只返回唯一最优匹配；不唯一返回 null。 */
  locate(anchor: TextProcessAnchor, candidates: RelocateCandidate[]): RelocateTarget | null {
    const matches: RelocateMatch[] = [];
    for (const candidate of candidates) {
      const positions: number[] = this.occurrences(candidate.content, anchor.selectedText);
      for (const position of positions) {
        matches.push(new RelocateMatch(new RelocateTarget(candidate.chapterIndex, position),
          this.score(candidate, position, anchor)));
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

  private occurrences(content: string, text: string): number[] {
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

  private score(candidate: RelocateCandidate, position: number, anchor: TextProcessAnchor): number {
    const end: number = position + anchor.selectedText.length;
    let score: number = 0;
    if (anchor.contextBefore.trim().length > 0 &&
      candidate.content.substring(0, position).endsWith(anchor.contextBefore)) {
      score += 4;
    }
    if (anchor.contextAfter.trim().length > 0 &&
      candidate.content.substring(end).startsWith(anchor.contextAfter)) {
      score += 4;
    }
    return score;
  }
}
