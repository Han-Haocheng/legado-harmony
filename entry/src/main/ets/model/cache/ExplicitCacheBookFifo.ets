/**
 * 上游 model/cache/ExplicitCacheBookFifo.kt（62 行）的 ArkTS 1:1 转写。
 * 内部实现差异只有：Kotlin ArrayDeque<String> → string[]（push/unshift/splice 同语义）；HashSet<String> → Set<string>。
 *
 * 显式离线缓存的书籍级 FIFO 顺序。不包含阅读器预下载。
 * 恢复时：有其它书正在下载则 moveToTail；全部暂停则 moveToHead。
 */
export class ExplicitCacheBookFifo {
  private readonly order: string[] = [];
  private readonly bookUrls: Set<string> = new Set<string>();

  get size(): number {
    return this.order.length;
  }

  isEmpty(): boolean {
    return this.order.length === 0;
  }

  contains(bookUrl: string): boolean {
    return this.bookUrls.has(bookUrl);
  }

  ensure(bookUrl: string): void {
    if (this.bookUrls.has(bookUrl)) {
      return;
    }
    this.bookUrls.add(bookUrl);
    this.order.push(bookUrl);
  }

  remove(bookUrl: string): boolean {
    if (!this.bookUrls.delete(bookUrl)) {
      return false;
    }
    const index: number = this.order.indexOf(bookUrl);
    if (index >= 0) {
      this.order.splice(index, 1);
    }
    return true;
  }

  moveToHead(bookUrl: string): void {
    if (!this.bookUrls.has(bookUrl)) {
      return;
    }
    this.removeFromOrder(bookUrl);
    this.order.unshift(bookUrl);
  }

  moveToTail(bookUrl: string): void {
    if (!this.bookUrls.has(bookUrl)) {
      return;
    }
    this.removeFromOrder(bookUrl);
    this.order.push(bookUrl);
  }

  /**
   * 仅在已持有本实例监视器、且 predicate 不再获取其它锁时使用。
   * 若需结合 CacheBookModel 状态筛选，应先 snapshot 再在锁外判断，避免 ABBA 死锁。
   */
  headWhere(predicate: (bookUrl: string) => boolean): string | null {
    for (const bookUrl of this.order) {
      if (predicate(bookUrl)) {
        return bookUrl;
      }
    }
    return null;
  }

  /** 顺序副本，供调用方在锁外做 model 状态判断。 */
  snapshot(): string[] {
    return this.order.slice();
  }

  /** 除 bookUrl 外的顺序副本，供恢复时判断其它显式书是否可调度。 */
  urlsBesides(bookUrl: string): string[] {
    return this.order.filter((url: string) => url !== bookUrl);
  }

  clear(): void {
    this.order.length = 0;
    this.bookUrls.clear();
  }

  private removeFromOrder(bookUrl: string): void {
    const index: number = this.order.indexOf(bookUrl);
    if (index >= 0) {
      this.order.splice(index, 1);
    }
  }
}
