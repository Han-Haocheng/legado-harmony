/**
 * 听书音频下载（把一章的每一句合成好放进下载区）。
 *
 * 上游对照：HttpReadAloudService.startAudioDownload + synthesizeChapterToFiles（约 160 行）。
 * 上游把它写在服务里是因为要和播放共用合成循环；本端服务只负责「播」，下载是独立的一批任务，
 * 所以抽成这个类，两条路共用 HttpTtsAudioSynthesizer 与 ReadAloudAudioStore。
 *
 * 语义对齐点：
 *  - 逐句合成、失败计数但不中断整批（上游同样把 failed 记进进度）；
 *  - 已下载的句子跳过（不重复合成），文件名与朗读缓存同一套；
 *  - 每章合成完写一行记录（文件名清单），删除时按章精确删；
 *  - 进度：章节与句子两条，原子整体改写；
 *  - 可取消：每句之间检查取消标记。
 *
 * 未搬：上游的「按设置并发预合成」（ttsPreSynthesisConcurrency / audioPreDownloadNum），
 * 本端串行逐句（并发受源级配额约束，串行最省服务端配额）；要并发只需把 for 换成受限并发池。
 */
import { HttpTTS } from '../../../../data/entities/HttpTTS';
import { Logger } from '../../../../utils/AppLog';

import { ReadAloudSettingsAccess } from '../../ReadAloudSettingsAccess';
import {
  ContentSplitPolicies,
  ReadAloudContentSplitter,
} from '../speech/ContentSplitter';
import { ContentSplitPolicy, ReadAloudSplitUnit } from '../../../../model/audio/ReadAloudTypes';
import { ReadAloudContentSplitMode } from '../../../../help/config/settings/SettingsEnums';
import { ReadAloudChapterContent, ReadAloudChapterLoader } from '../../../../service/audio/BaseReadAloudService';
import { HttpTtsAudioSynthesizer, HttpTtsAudioResult } from './HttpTtsAudioSynthesizer';
import { ReadAloudAudioProgress, ReadAloudAudioStore } from './ReadAloudAudioStore';
import { ReadAloudVoice } from '../../../../domain/model/readaloud/ReadAloudSpeechModels';


export class ReadAloudAudioDownloader {
  private static readonly TAG: string = 'ReadAloudAudioDownloader';

  private loader: ReadAloudChapterLoader | null = null;
  private synthesizer: HttpTtsAudioSynthesizer | null = null;
  private cancelled: boolean = false;
  private running: boolean = false;

  configure(loader: ReadAloudChapterLoader, synthesizer: HttpTtsAudioSynthesizer): void {
    this.loader = loader;
    this.synthesizer = synthesizer;
  }

  isRunning(): boolean {
    return this.running;
  }

  /** 取消：当前句完成后停下（不 mid-write 打断文件）。 */
  cancel(): void {
    this.cancelled = true;
  }

  /**
   * 下载 [startChapter, endChapter]（含两端）。返回是否正常跑完（false = 被取消/未配置）。
   */
  async start(bookUrl: string, source: HttpTTS, voice: ReadAloudVoice | null,
    startChapter: number, endChapter: number): Promise<boolean> {
    const loader = this.loader;
    const synthesizer = this.synthesizer;
    const store = ReadAloudAudioStore.shared();
    if (loader === null || synthesizer === null || !store.isReady) {
      Logger.error(ReadAloudAudioDownloader.TAG + ': 未配置（loader/synthesizer/store）');
      return false;
    }
    if (this.running) {
      Logger.warn(ReadAloudAudioDownloader.TAG + ': 已有一批下载在跑');
      return false;
    }
    this.running = true;
    this.cancelled = false;
    const first: number = Math.min(startChapter, endChapter);
    const last: number = Math.max(startChapter, endChapter);
    store.beginDownload(bookUrl, last - first + 1);
    try {
      for (let chapterIndex = first; chapterIndex <= last; chapterIndex++) {
        if (this.cancelled) {
          break;
        }
        const content: ReadAloudChapterContent | null = await loader(bookUrl, chapterIndex);
        if (content === null) {
          ReadAloudAudioDownloader.bumpChapter(store, '');
          continue;
        }
        store.updateProgress((progress: ReadAloudAudioProgress): ReadAloudAudioProgress => {
          progress.currentChapter = content.title;
          return progress;
        });
        await this.downloadChapter(bookUrl, source, voice, content, store);
        ReadAloudAudioDownloader.bumpChapter(store, content.title);
      }
      return !this.cancelled;
    } catch (e) {
      Logger.error(ReadAloudAudioDownloader.TAG + ': 下载异常 ' + (e as Error).message);
      return false;
    } finally {
      store.finishProgress();
      this.running = false;
    }
  }

  private async downloadChapter(bookUrl: string, source: HttpTTS, voice: ReadAloudVoice | null,
    content: ReadAloudChapterContent, store: ReadAloudAudioStore): Promise<void> {
    const units: ReadAloudSplitUnit[] = this.splitContent(content.semanticContent);
    const speechRate: number = this.speechRateValue();
    const files: string[] = [];
    for (const unit of units) {
      if (this.cancelled) {
        return;
      }
      const text: string = unit.text;
      if (text.trim().length === 0) {
        continue;
      }
      // 文件名与朗读侧同源：章节标题 + 源身份 + 语速 + 句子文本（见 sentenceFileName 注释）。
      const fileName: string = HttpTtsAudioSynthesizer.sentenceFileName(source, text, voice, '',
        content.title, speechRate);
      if (store.downloadedFile(bookUrl, fileName) !== null) {
        // 已下载：计入完成，不重复合成
        files.push(fileName);
        ReadAloudAudioDownloader.bumpSentence(store, false);
        continue;
      }
      const synthesized: HttpTtsAudioResult = await this.synthesize(source, text, voice,
        content.title, speechRate);
      if (!synthesized.ok) {
        Logger.warn(ReadAloudAudioDownloader.TAG + ': 合成失败 ' + synthesized.error);
        ReadAloudAudioDownloader.bumpSentence(store, true);
        continue;
      }
      const saved: string | null = store.saveFrom(bookUrl, fileName, synthesized.path);
      if (saved === null) {
        ReadAloudAudioDownloader.bumpSentence(store, true);
        continue;
      }
      files.push(fileName);
      ReadAloudAudioDownloader.bumpSentence(store, false);
    }
    if (files.length > 0) {
      await store.record(bookUrl, content.index, content.title, files);
    }
  }

  private async synthesize(source: HttpTTS, text: string, voice: ReadAloudVoice | null,
    chapterTitle: string, speechRate: number): Promise<HttpTtsAudioResult> {
    const synthesizer = this.synthesizer;
    if (synthesizer === null) {
      const result = new HttpTtsAudioResult();
      result.error = '合成器未配置';
      return result;
    }
    return await synthesizer.synthesize(source, text, voice, '', chapterTitle, speechRate);
  }

  /** 与朗读服务同一套换算：ttsFollowSys 时 10（倍速 1.0），否则 ttsSpeechRate + 5。 */
  private speechRateValue(): number {
    const settings = ReadAloudSettingsAccess.shared().currentSettings;
    return settings.ttsFollowSys ? 10 : settings.ttsSpeechRate + 5;
  }

  /** 与朗读侧同一套划分策略（内容划分方式设置决定单元粒度）。 */
  private splitContent(semanticContent: string): ReadAloudSplitUnit[] {
    const settings = ReadAloudSettingsAccess.shared().currentSettings;
    const mode: string = ReadAloudContentSplitMode.fromStorage(settings.contentSplitMode);
    const resolved: string = ContentSplitPolicies.resolve(mode, settings.useMultiSpeaker);
    const policy: ContentSplitPolicy =
      ContentSplitPolicies.forMode(resolved, new Set<string>(settings.contentSplitSymbols));
    return ReadAloudContentSplitter.splitLines(semanticContent, policy);
  }

  private static bumpChapter(store: ReadAloudAudioStore, title: string): void {
    store.updateProgress((progress: ReadAloudAudioProgress): ReadAloudAudioProgress => {
      progress.chapterDone++;
      if (title.length > 0) {
        progress.currentChapter = title;
      }
      return progress;
    });
  }

  private static bumpSentence(store: ReadAloudAudioStore, failed: boolean): void {
    store.updateProgress((progress: ReadAloudAudioProgress): ReadAloudAudioProgress => {
      progress.sentenceDone++;
      if (failed) {
        progress.failed++;
      }
      return progress;
    });
  }
}
