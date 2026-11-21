import type { CharsetMatch } from './CharsetMatch';
import type { DetectorView } from './DetectorView';

// Java: abstract class CharsetRecognizer
export abstract class CharsetRecognizer {
  abstract getName(): string;

  getLanguage(): string | null {
    return null;
  }

  abstract match(det: DetectorView): CharsetMatch | null;
}
