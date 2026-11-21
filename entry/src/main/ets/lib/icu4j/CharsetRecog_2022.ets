import { CharsetMatch } from './CharsetMatch';
import { CharsetRecognizer } from './CharsetRecognizer';
import type { DetectorView } from './DetectorView';

// Java: abstract class CharsetRecog_2022 extends CharsetRecognizer
// 2022 家族：数出合法的 escape sequence 占比，再按 hits+shifts 的样本量打折。
export abstract class CharsetRecog_2022 extends CharsetRecognizer {
  matchEscapes(text: number[], textLen: number, escapeSequences: number[][]): number {
    let hits: number = 0;
    let misses: number = 0;
    let shifts: number = 0;
    let quality: number;
    let i: number = 0;
    while (i < textLen) {
      if (text[i] === 0x1b) {
        let matched = false;
        for (let escN = 0; escN < escapeSequences.length; escN++) {
          const seq: number[] = escapeSequences[escN];

          if (textLen - i < seq.length) {
            continue;
          }

          let j: number = 1;
          while (j < seq.length) {
            if (seq[j] !== text[i + j]) {
              break;
            }
            j++;
          }
          if (j === seq.length) {
            hits++;
            i += seq.length - 1;
            matched = true;
            break;
          }
        }
        if (matched) {
          // Java 的 continue scanInput 会跳过对本轮 i 的 shift 检查，再执行 for 的 i++。
          i++;
          continue;
        }
        misses++;
      }

      if (text[i] === 0x0e || text[i] === 0x0f) {
        // Shift in/out
        shifts++;
      }
      i++;
    }

    if (hits === 0) {
      return 0;
    }

    //
    // Initial quality is based on relative proportion of recongized vs.
    //   unrecognized escape sequences.
    //   All good:  quality = 100;
    //   half or less good: quality = 0;
    //   linear inbetween.
    quality = Math.trunc((100 * hits - 100 * misses) / (hits + misses));

    // Back off quality if there were too few escape sequences seen.
    //   Include shifts in this computation, so that KR does not get penalized
    //   for having only a single Escape sequence, but many shifts.
    if (hits + shifts < 5) {
      quality -= (5 - (hits + shifts)) * 10;
    }

    if (quality < 0) {
      quality = 0;
    }
    return quality;
  }
}

const ESCAPE_SEQUENCES_2022JP: number[][] = [
  [0x1b, 0x24, 0x28, 0x43], // KS X 1001:1992
  [0x1b, 0x24, 0x28, 0x44], // JIS X 212-1990
  [0x1b, 0x24, 0x40], // JIS C 6226-1978
  [0x1b, 0x24, 0x41], // GB 2312-80
  [0x1b, 0x24, 0x42], // JIS X 208-1983
  [0x1b, 0x26, 0x40], // JIS X 208 1990, 1997
  [0x1b, 0x28, 0x42], // ASCII
  [0x1b, 0x28, 0x48], // JIS-Roman
  [0x1b, 0x28, 0x49], // Half-width katakana
  [0x1b, 0x28, 0x4a], // JIS-Roman
  [0x1b, 0x2e, 0x41], // ISO 8859-1
  [0x1b, 0x2e, 0x46], // ISO 8859-7
];

const ESCAPE_SEQUENCES_2022KR: number[][] = [[0x1b, 0x24, 0x29, 0x43]];

const ESCAPE_SEQUENCES_2022CN: number[][] = [
  [0x1b, 0x24, 0x29, 0x41], // GB 2312-80
  [0x1b, 0x24, 0x29, 0x47], // CNS 11643-1992 Plane 1
  [0x1b, 0x24, 0x2a, 0x48], // CNS 11643-1992 Plane 2
  [0x1b, 0x24, 0x29, 0x45], // ISO-IR-165
  [0x1b, 0x24, 0x2b, 0x49], // CNS 11643-1992 Plane 3
  [0x1b, 0x24, 0x2b, 0x4a], // CNS 11643-1992 Plane 4
  [0x1b, 0x24, 0x2b, 0x4b], // CNS 11643-1992 Plane 5
  [0x1b, 0x24, 0x2b, 0x4c], // CNS 11643-1992 Plane 6
  [0x1b, 0x24, 0x2b, 0x4d], // CNS 11643-1992 Plane 7
  [0x1b, 0x4e], // SS2
  [0x1b, 0x4f], // SS3
];

export class CharsetRecog_2022JP extends CharsetRecog_2022 {
  getName(): string {
    return 'ISO-2022-JP';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchEscapes(det.fInputBytes, det.fInputLen, ESCAPE_SEQUENCES_2022JP);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export class CharsetRecog_2022KR extends CharsetRecog_2022 {
  getName(): string {
    return 'ISO-2022-KR';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchEscapes(det.fInputBytes, det.fInputLen, ESCAPE_SEQUENCES_2022KR);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export class CharsetRecog_2022CN extends CharsetRecog_2022 {
  getName(): string {
    return 'ISO-2022-CN';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchEscapes(det.fInputBytes, det.fInputLen, ESCAPE_SEQUENCES_2022CN);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}
