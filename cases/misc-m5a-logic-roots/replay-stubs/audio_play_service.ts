// 边界替身：service/AudioPlayService（isRun + pause/resume/stop）。
import { record } from './probe';

export class AudioPlayServiceState {
  isRun: boolean = false;

  pause(): void {
    record('audioPlay.pause');
  }

  resume(): boolean {
    record('audioPlay.resume');
    return true;
  }

  stop(): Promise<void> {
    record('audioPlay.stop');
    return Promise.resolve();
  }
}

export const audioPlayService = new AudioPlayServiceState();
