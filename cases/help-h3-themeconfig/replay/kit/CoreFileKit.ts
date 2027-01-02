// case 替身：@kit.CoreFileKit fileIo 的最小面（node:fs 垫片）
import * as nodefs from 'node:fs';

export const fileIo = {
  listFileSync(path: string): string[] { return nodefs.readdirSync(path); },
  unlinkSync(path: string): void { nodefs.unlinkSync(path); }
};