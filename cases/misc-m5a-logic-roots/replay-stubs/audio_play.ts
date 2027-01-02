// 边界替身：model/AudioPlay 的对象态字段（胶囊适配器的读数面）+ 动作记录。
import { record } from './probe';

export class AudioPlayState {
  book: any = null;
  status: number = 0;
  durChapterPos: number = 0;
  durAudioSize: number = 0;
  inBookshelf: boolean = false;
  durChapter: any = null;
  durChapterIndex: number = 0;

  loadOrUpPlayUrl(): void {
    record('audioPlay.loadOrUpPlayUrl');
  }
}

export const audioPlay = new AudioPlayState();
