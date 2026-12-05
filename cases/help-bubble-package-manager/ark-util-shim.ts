import { randomUUID } from 'node:crypto';
export const util = {
  generateRandomUUID(_entropyCache?: boolean): string {
    return randomUUID();
  },
};
