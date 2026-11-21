import { CharsetMatch } from './CharsetMatch';
import { CharsetRecognizer } from './CharsetRecognizer';
import type { DetectorView } from './DetectorView';

// Java: abstract class CharsetRecog_Unicode extends CharsetRecognizer
export abstract class CharsetRecog_Unicode extends CharsetRecognizer {
  abstract getName(): string;

  abstract match(det: DetectorView): CharsetMatch | null;

  static codeUnit16FromBytes(hi: number, lo: number): number {
    return ((hi & 0xff) << 8) | (lo & 0xff);
  }

  // UTF-16 confidence calculation. Very simple minded, but better than nothing.
  //   Any 8 bit non-control characters bump the confidence up. These have a zero high byte,
  //     and are very likely to be UTF-16, although they could also be part of a UTF-32 code.
  //   NULs are a contra-indication, they will appear commonly if the actual encoding is UTF-32.
  //   NULs should be rare in actual text.
  static adjustConfidence(codeUnit: number, confidence: number): number {
    if (codeUnit === 0) {
      confidence -= 10;
    } else if ((codeUnit >= 0x20 && codeUnit <= 0xff) || codeUnit === 0x0a) {
      confidence += 10;
    }
    if (confidence < 0) {
      confidence = 0;
    } else if (confidence > 100) {
      confidence = 100;
    }
    return confidence;
  }
}

export class CharsetRecog_UTF_16_BE extends CharsetRecog_Unicode {
  getName(): string {
    return 'UTF-16BE';
  }

  match(det: DetectorView): CharsetMatch | null {
    const input: number[] = det.fRawInput;
    let confidence: number = 10;

    const bytesToCheck: number = Math.min(input.length, 30);
    for (let charIndex = 0; charIndex < bytesToCheck - 1; charIndex += 2) {
      const codeUnit: number = CharsetRecog_Unicode.codeUnit16FromBytes(input[charIndex], input[charIndex + 1]);
      if (charIndex === 0 && codeUnit === 0xfeff) {
        confidence = 100;
        break;
      }
      confidence = CharsetRecog_Unicode.adjustConfidence(codeUnit, confidence);
      if (confidence === 0 || confidence === 100) {
        break;
      }
    }
    if (bytesToCheck < 4 && confidence < 100) {
      confidence = 0;
    }
    if (confidence > 0) {
      return new CharsetMatch(det, this, confidence);
    }
    return null;
  }
}

export class CharsetRecog_UTF_16_LE extends CharsetRecog_Unicode {
  getName(): string {
    return 'UTF-16LE';
  }

  match(det: DetectorView): CharsetMatch | null {
    const input: number[] = det.fRawInput;
    let confidence: number = 10;

    const bytesToCheck: number = Math.min(input.length, 30);
    for (let charIndex = 0; charIndex < bytesToCheck - 1; charIndex += 2) {
      const codeUnit: number = CharsetRecog_Unicode.codeUnit16FromBytes(input[charIndex + 1], input[charIndex]);
      if (charIndex === 0 && codeUnit === 0xfeff) {
        confidence = 100;
        break;
      }
      confidence = CharsetRecog_Unicode.adjustConfidence(codeUnit, confidence);
      if (confidence === 0 || confidence === 100) {
        break;
      }
    }
    if (bytesToCheck < 4 && confidence < 100) {
      confidence = 0;
    }
    if (confidence > 0) {
      return new CharsetMatch(det, this, confidence);
    }
    return null;
  }
}

export abstract class CharsetRecog_UTF_32 extends CharsetRecog_Unicode {
  abstract getChar(input: number[], index: number): number;

  abstract getName(): string;

  match(det: DetectorView): CharsetMatch | null {
    const input: number[] = det.fRawInput;
    const limit: number = Math.trunc(det.fRawLength / 4) * 4;
    let numValid: number = 0;
    let numInvalid: number = 0;
    let hasBOM: boolean = false;
    let confidence: number = 0;

    if (limit === 0) {
      return null;
    }
    if (this.getChar(input, 0) === 0x0000feff) {
      hasBOM = true;
    }

    for (let i = 0; i < limit; i += 4) {
      const ch: number = this.getChar(input, i);

      if (ch < 0 || ch >= 0x10ffff || (ch >= 0xd800 && ch <= 0xdfff)) {
        numInvalid += 1;
      } else {
        numValid += 1;
      }
    }

    // Cook up some sort of confidence score, based on presence of a BOM
    //    and the existence of valid and/or invalid multi-byte sequences.
    if (hasBOM && numInvalid === 0) {
      confidence = 100;
    } else if (hasBOM && numValid > numInvalid * 10) {
      confidence = 80;
    } else if (numValid > 3 && numInvalid === 0) {
      confidence = 100;
    } else if (numValid > 0 && numInvalid === 0) {
      confidence = 80;
    } else if (numValid > numInvalid * 10) {
      // Probably corrupt UTF-32BE data.  Valid sequences aren't likely by chance.
      confidence = 25;
    }

    return confidence === 0 ? null : new CharsetMatch(det, this, confidence);
  }
}

export class CharsetRecog_UTF_32_BE extends CharsetRecog_UTF_32 {
  getChar(input: number[], index: number): number {
    return (
      ((input[index + 0] & 0xff) << 24) |
      ((input[index + 1] & 0xff) << 16) |
      ((input[index + 2] & 0xff) << 8) |
      (input[index + 3] & 0xff)
    );
  }

  getName(): string {
    return 'UTF-32BE';
  }
}

export class CharsetRecog_UTF_32_LE extends CharsetRecog_UTF_32 {
  getChar(input: number[], index: number): number {
    return (
      ((input[index + 3] & 0xff) << 24) |
      ((input[index + 2] & 0xff) << 16) |
      ((input[index + 1] & 0xff) << 8) |
      (input[index + 0] & 0xff)
    );
  }

  getName(): string {
    return 'UTF-32LE';
  }
}
