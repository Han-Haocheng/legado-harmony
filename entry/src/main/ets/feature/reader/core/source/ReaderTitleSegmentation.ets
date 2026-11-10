/**
 * Kotlin 源: feature/reader/core/source/ReaderTitleSegmentation.kt（41 行）
 *
 * 逐行对齐：type 分支（0/1/2/3/其它）、distance 的 `1 until title.length` 开闭区间、
 * 分隔符列表的 trim/isNotEmpty 过滤、非法正则 runCatching 兜底（不让导入的坏表达式毁掉整章）、
 * subtitleScale 只作用于 index > 0 的段。
 */

import { ktTake, ktTrim, ktIsBlank } from "../../../../utils/kt/KtText";
import { escapeRegexLiteral, splitByRegex } from "../../../../utils/kt/KtRegex";
import { ReaderChapterSourceBlockText } from "./ReaderChapterSource";
import type { ReaderChapterSourceBlockTextOptions } from "./ReaderChapterSource";

/** Persisted title options, captured once for a pagination pass. */
export interface ReaderTitleSegmentationOptions {
  type?: number;
  distance?: number;
  delimiter?: string;
  /** // F32: Kotlin Float */
  subtitleScale?: number;
}

export class ReaderTitleSegmentation {
  readonly type: number;
  readonly distance: number;
  readonly delimiter: string;
  /** // F32: Kotlin Float */
  readonly subtitleScale: number;

  constructor(options?: ReaderTitleSegmentationOptions) {
    const value: ReaderTitleSegmentationOptions = options === undefined ? {} : options;
    this.type = value.type ?? 0;
    this.distance = value.distance ?? 4;
    this.delimiter = value.delimiter ?? "";
    this.subtitleScale = value.subtitleScale ?? 1;
  }

  blocks(title: string): ReaderChapterSourceBlockText[] {
    let position: number = 0;
    const result: ReaderChapterSourceBlockText[] = [];
    // Kotlin: title.split('\n').map(String::trim).filter(String::isNotBlank).flatMap { line -> ... }
    for (const rawLine of title.split("\n")) {
      const line: string = ktTrim(rawLine);
      if (ktIsBlank(line)) continue;
      const parts: string[] = this.split(line);
      for (let index = 0; index < parts.length; index++) {
        const text: string = parts[index];
        const options: ReaderChapterSourceBlockTextOptions = {
          value: text,
          chapterPosition: position,
          isTitle: true,
          fontSizeScale: index === 0 ? 1 : this.subtitleScale,
          isSubtitle: index > 0,
        };
        result.push(new ReaderChapterSourceBlockText(options));
        position += text.length + 1;
      }
    }
    return result;
  }

  private split(title: string): string[] {
    if (this.type === 1) {
      // Kotlin: if (distance in 1 until title.length)
      if (this.distance >= 1 && this.distance < title.length) {
        return [ktTake(title, this.distance), title.substring(this.distance)];
      }
      return [title];
    }
    if (this.type === 2 || this.type === 3) {
      let pattern: string;
      if (this.type === 3) {
        pattern = this.delimiter;
      } else {
        // Kotlin: delimiter.split(',').map(String::trim).filter(String::isNotEmpty).joinToString("|", transform = Regex::escape)
        const escaped: string[] = [];
        for (const part of this.delimiter.split(",")) {
          const trimmed: string = ktTrim(part);
          if (trimmed.length > 0) escaped.push(escapeRegexLiteral(trimmed));
        }
        pattern = escaped.join("|");
      }
      if (pattern.length === 0) return [title];
      // A malformed imported expression must not make the chapter unreadable.
      let regex: RegExp | null = null;
      try {
        regex = new RegExp("(?<=" + pattern + ")");
      } catch (error) {
        regex = null;
      }
      if (regex === null) return [title];
      const parts: string[] = [];
      for (const part of splitByRegex(title, regex)) {
        const trimmed: string = ktTrim(part);
        if (trimmed.length > 0) parts.push(trimmed);
      }
      return parts;
    }
    return [title];
  }
}
