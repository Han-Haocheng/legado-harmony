// 边界替身：model/ReadAloud 的 resume/pause/stop（胶囊适配器的调用面）。
import { record } from './probe';

const instance = {
  resume(): void {
    record('readAloud.resume');
  },
  pause(): void {
    record('readAloud.pause');
  },
  stop(): void {
    record('readAloud.stop');
  },
};

export const ReadAloud = {
  shared(): typeof instance {
    return instance;
  },
};
