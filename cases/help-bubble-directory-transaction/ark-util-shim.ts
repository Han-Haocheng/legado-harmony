// 仅用于 Node 重放：@kit.ArkTS 的 util.generateRandomUUID
import { randomUUID } from 'node:crypto';

export const util = {
  generateRandomUUID(_entropyCache?: boolean): string {
    return randomUUID();
  },
};
