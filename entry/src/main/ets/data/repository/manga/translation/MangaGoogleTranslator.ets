/**
 * MangaGoogleTranslator —— 上游 MangaGoogleTranslator.kt（51 行）逐项复刻。
 * gtx 返回拼接译文并重写空白，所以 ID 对齐必须在这一层做：每段不同文本各自一次请求，
 * 相同文本（"……"、"！"）只发一次再映射回所有区域；最多 concurrency 个请求并发（默认 3，够稳够快）。
 *
 * 形态差异：
 *  - 构造器注入的 suspend 函数 -> 函数类型字段；`Result<String>` 返回 -> Promise<string> 抛错
 *    （本仓约定：Promise 拒绝即失败，错误里带原文）；
 *  - Kotlin Semaphore + withPermit + async/awaitAll -> 手写并发闸 + Promise.all（并发上限一致）；
 *  - takeIf { it.isNotBlank() } -> trim().length > 0。
 */
import { MangaGoogleTranslationException } from './MangaGoogleTranslationException';

export type MangaTranslateRequest = (text: string, targetLanguage: string) => Promise<string>;
export type MangaTranslationCacheRead = (key: string) => Promise<string | null>;
export type MangaTranslationCacheWrite = (key: string, value: string) => Promise<void>;

export class MangaGoogleTranslator {
  static readonly VERSION: string = 'google-gtx-v1';
  static readonly DEFAULT_CONCURRENCY: number = 3;

  private readonly request: MangaTranslateRequest;
  private readonly readCache: MangaTranslationCacheRead;
  private readonly writeCache: MangaTranslationCacheWrite;
  private readonly concurrency: number;

  constructor(request: MangaTranslateRequest, readCache?: MangaTranslationCacheRead | null,
    writeCache?: MangaTranslationCacheWrite | null, concurrency: number = MangaGoogleTranslator.DEFAULT_CONCURRENCY) {
    this.request = request;
    this.readCache = readCache === undefined || readCache === null ? async (key: string): Promise<string | null> => null : readCache;
    this.writeCache = writeCache === undefined || writeCache === null ? async (key: string, value: string): Promise<void> => {} : writeCache;
    this.concurrency = concurrency;
  }

  async translate(texts: string[], targetLanguage: string): Promise<Map<string, string>> {
    const unique: string[] = [];
    for (const text of texts) {
      if (unique.indexOf(text) < 0) {
        unique.push(text);
      }
    }
    const result = new Map<string, string>();
    const tasks: Promise<void>[] = [];
    let running = 0;
    const waiters: Array<() => void> = [];
    const acquire = (): Promise<void> => {
      if (running < this.concurrency) {
        running++;
        return Promise.resolve();
      }
      return new Promise<void>((resolve: () => void) => {
        waiters.push(() => {
          running++;
          resolve();
        });
      });
    };
    const release = (): void => {
      running--;
      const next = waiters.shift();
      if (next !== undefined) {
        next();
      }
    };
    for (const text of unique) {
      tasks.push((async (): Promise<void> => {
        const key = this.cacheKey(targetLanguage, text);
        const cached = await this.readCache(key);
        if (cached !== null && cached.trim().length > 0) {
          result.set(text, cached);
          return;
        }
        await acquire();
        let translated: string;
        try {
          translated = await this.request(text, targetLanguage);
        } catch (error) {
          ate: {
            release();
          }
          throw new MangaGoogleTranslationException(text, error);
        }
        release();
        if (translated.trim().length === 0) {
          throw new MangaGoogleTranslationException(text, new Error('Empty translation'));
        }
        await this.writeCache(key, translated);
        result.set(text, translated);
      })());
    }
    await Promise.all(tasks);
    return result;
  }

  private cacheKey(targetLanguage: string, text: string): string {
    return MangaGoogleTranslator.VERSION + '|' + targetLanguage + '|' + text;
  }
}
