import { CharsetMatch } from './CharsetMatch';
import { CharsetRecognizer } from './CharsetRecognizer';
import type { DetectorView } from './DetectorView';
import {
  COMMON_CHARS_SJIS,
  COMMON_CHARS_BIG5,
  COMMON_CHARS_EUC_JP,
  COMMON_CHARS_EUC_KR,
  COMMON_CHARS_GB_18030,
} from './Tables';

/**
 * java.util.Arrays.binarySearch(int[], int) 的逐行等价物。
 * 注意这是 Java 的返回值语义（未命中返回 -(insertionPoint+1)），不是“是否找到”。
 */
function javaBinarySearch(a: number[], key: number): number {
  let low: number = 0;
  let high: number = a.length - 1;
  while (low <= high) {
    const mid: number = (low + high) >>> 1;
    const midVal: number = a[mid];
    if (midVal < key) {
      low = mid + 1;
    } else if (midVal > key) {
      high = mid - 1;
    } else {
      return mid;
    }
  }
  return -(low + 1);
}

// Java: static class iteratedChar
export class iteratedChar {
  charValue: number = 0; // 1-4 bytes from the raw input data
  nextIndex: number = 0;
  error: boolean = false;
  done: boolean = false;

  reset(): void {
    this.charValue = 0;
    this.nextIndex = 0;
    this.error = false;
    this.done = false;
  }

  nextByte(det: DetectorView): number {
    if (this.nextIndex >= det.fRawLength) {
      this.done = true;
      return -1;
    }
    return det.fRawInput[this.nextIndex++] & 0x00ff;
  }
}

// Java: abstract class CharsetRecog_mbcs extends CharsetRecognizer
export abstract class CharsetRecog_mbcs extends CharsetRecognizer {
  abstract getName(): string;

  abstract nextChar(it: iteratedChar, det: DetectorView): boolean;

  /**
   * Java 用 detectBlock 标号块 + break 提前结束；这里用 bail 标志保持同样的出口，
   * 每个 break detectBlock 都对应一次 return/赋值，分支顺序未改。
   */
  matchCommon(det: DetectorView, commonChars: number[] | null): number {
    let singleByteCharCount: number = 0; // TODO Do we really need this?
    let doubleByteCharCount: number = 0;
    let commonCharCount: number = 0;
    let badCharCount: number = 0;
    let totalCharCount: number = 0;
    let confidence: number = 0;
    const iter: iteratedChar = new iteratedChar();
    let bail: boolean = false;

    iter.reset();
    while (this.nextChar(iter, det)) {
      totalCharCount++;
      if (iter.error) {
        badCharCount++;
      } else {
        const cv: number = iter.charValue >>> 0;

        if (cv <= 0xff) {
          singleByteCharCount++;
        } else {
          doubleByteCharCount++;
          if (commonChars !== null) {
            // NOTE: This assumes that there are no 4-byte common chars.
            if (javaBinarySearch(commonChars, iter.charValue) >= 0) {
              commonCharCount++;
            }
          }
        }
      }
      if (badCharCount >= 2 && badCharCount * 5 >= doubleByteCharCount) {
        // Bail out early if the byte data is not matching the encoding scheme.
        bail = true;
        break;
      }
    }

    if (!bail) {
      if (doubleByteCharCount <= 10 && badCharCount === 0) {
        // Not many multi-byte chars.
        if (doubleByteCharCount === 0 && totalCharCount < 10) {
          // There weren't any multibyte sequences, and there was a low density of non-ASCII single bytes.
          // We don't have enough data to have any confidence.
          // Statistical analysis of single byte non-ASCII charcters would probably help here.
          confidence = 0;
        } else {
          //   ASCII or ISO file?  It's probably not our encoding,
          //   but is not incompatible with our encoding, so don't give it a zero.
          confidence = 10;
        }
        bail = true;
      } else if (doubleByteCharCount < 20 * badCharCount) {
        //
        //  No match if there are too many characters that don't fit the encoding scheme.
        //    (should we have zero tolerance for these?)
        //
        confidence = 0;
        bail = true;
      } else if (commonChars === null) {
        // We have no statistics on frequently occuring characters.
        //  Assess confidence purely on having a reasonable number of
        //  multi-byte characters (the more the better
        confidence = 30 + doubleByteCharCount - 20 * badCharCount;
        if (confidence > 100) {
          confidence = 100;
        }
      } else {
        //
        // Frequency of occurence statistics exist.
        //
        const maxVal: number = Math.log(doubleByteCharCount / 4);
        const scaleFactor: number = 90.0 / maxVal;
        confidence = Math.trunc(Math.log(commonCharCount + 1) * scaleFactor + 10);
        confidence = Math.min(confidence, 100);
      }
    }

    return confidence;
  }
}

/**
 * Shift-JIS charset recognizer.
 */
export class CharsetRecog_sjis extends CharsetRecog_mbcs {
  nextChar(it: iteratedChar, det: DetectorView): boolean {
    it.error = false;
    let firstByte: number;
    firstByte = it.charValue = it.nextByte(det);
    if (firstByte < 0) {
      return false;
    }

    if (firstByte <= 0x7f || (firstByte > 0xa0 && firstByte <= 0xdf)) {
      return true;
    }

    const secondByte: number = it.nextByte(det);
    if (secondByte < 0) {
      return false;
    }
    it.charValue = (firstByte << 8) | secondByte;
    if (!((secondByte >= 0x40 && secondByte <= 0x7f) || (secondByte >= 0x80 && secondByte <= 0xff))) {
      // Illegal second byte value.
      it.error = true;
    }
    return true;
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchCommon(det, COMMON_CHARS_SJIS);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getName(): string {
    return 'Shift_JIS';
  }

  getLanguage(): string | null {
    return 'ja';
  }
}

/**
 * Big5 charset recognizer.
 */
export class CharsetRecog_big5 extends CharsetRecog_mbcs {
  nextChar(it: iteratedChar, det: DetectorView): boolean {
    it.error = false;
    let firstByte: number;
    firstByte = it.charValue = it.nextByte(det);
    if (firstByte < 0) {
      return false;
    }

    if (firstByte <= 0x7f || firstByte === 0xff) {
      // single byte character.
      return true;
    }

    const secondByte: number = it.nextByte(det);
    if (secondByte < 0) {
      return false;
    }
    it.charValue = (it.charValue << 8) | secondByte;

    if (secondByte < 0x40 || secondByte === 0x7f || secondByte === 0xff) {
      it.error = true;
    }
    return true;
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchCommon(det, COMMON_CHARS_BIG5);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getName(): string {
    return 'Big5';
  }

  getLanguage(): string | null {
    return 'zh';
  }
}

/**
 * EUC charset recognizers.  One abstract class that provides the common function
 * for getting the next character according to the EUC encoding scheme,
 * and nested derived classes for EUC_KR, EUC_JP, EUC_CN.
 */
export abstract class CharsetRecog_euc extends CharsetRecog_mbcs {
  /*
   *  Get the next character value for EUC based encodings.
   *  Character "value" is simply the raw bytes that make up the character
   *     packed into an int.
   */
  nextChar(it: iteratedChar, det: DetectorView): boolean {
    it.error = false;
    let firstByte: number;
    let secondByte: number;
    let thirdByte: number;

    firstByte = it.charValue = it.nextByte(det);
    if (firstByte < 0) {
      // Ran off the end of the input data
      it.done = true;
      return !it.done;
    }
    if (firstByte <= 0x8d) {
      // single byte char
      return !it.done;
    }

    secondByte = it.nextByte(det);
    it.charValue = (it.charValue << 8) | secondByte;

    if (firstByte >= 0xa1 && firstByte <= 0xfe) {
      // Two byte Char
      if (secondByte < 0xa1) {
        it.error = true;
      }
      return !it.done;
    }
    if (firstByte === 0x8e) {
      // Code Set 2.
      //   In EUC-JP, total char size is 2 bytes, only one byte of actual char value.
      //   In EUC-TW, total char size is 4 bytes, three bytes contribute to char value.
      // We don't know which we've got.
      // Treat it like EUC-JP.  If the data really was EUC-TW, the following two
      //   bytes will look like a well formed 2 byte char.
      if (secondByte < 0xa1) {
        it.error = true;
      }
      return !it.done;
    }

    if (firstByte === 0x8f) {
      // Code set 3.
      // Three byte total char size, two bytes of actual char value.
      thirdByte = it.nextByte(det);
      it.charValue = (it.charValue << 8) | thirdByte;
      if (thirdByte < 0xa1) {
        it.error = true;
      }
    }

    return !it.done;
  }
}

export class CharsetRecog_euc_jp extends CharsetRecog_euc {
  getName(): string {
    return 'EUC-JP';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchCommon(det, COMMON_CHARS_EUC_JP);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getLanguage(): string | null {
    return 'ja';
  }
}

export class CharsetRecog_euc_kr extends CharsetRecog_euc {
  getName(): string {
    return 'EUC-KR';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchCommon(det, COMMON_CHARS_EUC_KR);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getLanguage(): string | null {
    return 'ko';
  }
}

/**
 * GB-18030 recognizer. Uses simplified Chinese statistics.
 */
export class CharsetRecog_gb_18030 extends CharsetRecog_mbcs {
  nextChar(it: iteratedChar, det: DetectorView): boolean {
    it.error = false;
    let firstByte: number;
    let secondByte: number;
    let thirdByte: number;
    let fourthByte: number;

    firstByte = it.charValue = it.nextByte(det);

    if (firstByte < 0) {
      // Ran off the end of the input data
      it.done = true;
      return !it.done;
    }

    if (firstByte <= 0x80) {
      // single byte char
      return !it.done;
    }

    secondByte = it.nextByte(det);
    it.charValue = (it.charValue << 8) | secondByte;

    if (firstByte >= 0x81 && firstByte <= 0xfe) {
      // Two byte Char
      if ((secondByte >= 0x40 && secondByte <= 0x7e) || (secondByte >= 80 && secondByte <= 0xfe)) {
        return !it.done;
      }

      // Four byte char
      if (secondByte >= 0x30 && secondByte <= 0x39) {
        thirdByte = it.nextByte(det);

        if (thirdByte >= 0x81 && thirdByte <= 0xfe) {
          fourthByte = it.nextByte(det);

          if (fourthByte >= 0x30 && fourthByte <= 0x39) {
            it.charValue = (it.charValue << 16) | (thirdByte << 8) | fourthByte;
            return !it.done;
          }
        }
      }

      it.error = true;
    }

    return !it.done;
  }

  getName(): string {
    return 'GB18030';
  }

  match(det: DetectorView): CharsetMatch | null {
    const confidence: number = this.matchCommon(det, COMMON_CHARS_GB_18030);
    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }

  getLanguage(): string | null {
    return 'zh';
  }
}
