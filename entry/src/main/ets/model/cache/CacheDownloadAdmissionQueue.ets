/**
 * 上游 model/cache/CacheDownloadAdmissionQueue.kt（59 行）的 ArkTS 1:1 转写。
 * 内部实现差异只有：Kotlin ArrayDeque<CacheDownloadRequest> → CacheDownloadRequest[]（push/splice/shift 同语义）。
 */
import { CacheDownloadRequest } from './CacheDownloadModels';

export class CacheDownloadAdmissionQueue {
  private readonly maxActiveBooks: number;
  private requests: CacheDownloadRequest[] = [];

  constructor(maxActiveBooks: number) {
    this.maxActiveBooks = maxActiveBooks;
  }

  get size(): number {
    return this.requests.length;
  }

  isEmpty(): boolean {
    return this.requests.length === 0;
  }

  shouldQueue(request: CacheDownloadRequest, activeBookUrls: Set<string>): boolean {
    return !activeBookUrls.has(request.bookUrl) && activeBookUrls.size >= this.maxActiveBooks;
  }

  add(request: CacheDownloadRequest): void {
    this.requests.push(request);
  }

  pollReady(activeBookUrls: Set<string>): CacheDownloadRequest | null {
    if (this.requests.length === 0) {
      return null;
    }
    let activeBookRequestIndex: number = -1;
    for (let i = 0; i < this.requests.length; i++) {
      if (activeBookUrls.has(this.requests[i].bookUrl)) {
        activeBookRequestIndex = i;
        break;
      }
    }
    if (activeBookRequestIndex >= 0) {
      const active: CacheDownloadRequest = this.requests[activeBookRequestIndex];
      this.requests.splice(activeBookRequestIndex, 1);
      return active;
    }
    if (activeBookUrls.size >= this.maxActiveBooks) {
      return null;
    }
    const first: CacheDownloadRequest | undefined = this.requests.shift();
    return first === undefined ? null : first;
  }

  removeBook(bookUrl: string): boolean {
    let removed: boolean = false;
    const kept: CacheDownloadRequest[] = [];
    for (const request of this.requests) {
      if (request.bookUrl === bookUrl) {
        removed = true;
      } else {
        kept.push(request);
      }
    }
    this.requests = kept;
    return removed;
  }

  /** 取出并清空全部待准入请求（用于全局暂停前落盘为 model）。 */
  drainAll(): CacheDownloadRequest[] {
    if (this.requests.length === 0) {
      return [];
    }
    const drained: CacheDownloadRequest[] = this.requests.slice();
    this.requests.length = 0;
    return drained;
  }

  clear(): void {
    this.requests.length = 0;
  }
}
