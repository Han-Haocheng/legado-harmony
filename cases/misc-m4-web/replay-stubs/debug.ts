// 重放边界替身：model/Debug（DebugEventKind / DebugEvent / DebugSession / Debug.startDebug*）
// 与 Kotlin harness 的 Debug 桩同语义：startDebug 返回按脚本同步投递事件的会话。
export class DebugEventKind {
  static readonly Message: string = 'Message';
  static readonly SearchSource: string = 'SearchSource';
  static readonly InfoSource: string = 'InfoSource';
  static readonly TocSource: string = 'TocSource';
  static readonly ContentSource: string = 'ContentSource';
  static readonly Error: string = 'Error';
  static readonly Completed: string = 'Completed';
  static isSourcePayload(kind: string): boolean {
    return kind === DebugEventKind.SearchSource || kind === DebugEventKind.InfoSource
      || kind === DebugEventKind.TocSource || kind === DebugEventKind.ContentSource;
  }
  static isTerminal(kind: string): boolean {
    return kind === DebugEventKind.Error || kind === DebugEventKind.Completed;
  }
}
export class DebugEvent {
  readonly kind: string;
  readonly message: string;
  constructor(kind: string, message: string) { this.kind = kind; this.message = message; }
}
export class DebugSession {
  readonly id: string;
  readonly sourceUrl: string;
  private readonly events: { kind: string; message: string }[];
  constructor(id: string, sourceUrl: string, events: { kind: string; message: string }[]) {
    this.id = id; this.sourceUrl = sourceUrl; this.events = events;
  }
  subscribe(listener: (event: DebugEvent) => void): () => void {
    for (const e of this.events) { listener(new DebugEvent(e.kind, e.message)); }
    return () => {};
  }
  cancel(): void { Debug.cancellations.push(this.id); }
  isClosed(): boolean { return true; }
}
export class Debug {
  static starts: string[] = [];
  static cancellations: string[] = [];
  static bookScript: Map<string, { kind: string; message: string }[]> = new Map();
  static rssScript: Map<string, { kind: string; message: string }[]> = new Map();
  static startDebugBook(_scope: Object, bookSource: { bookSourceUrl: string }, key: string): DebugSession {
    const id = 'book:' + bookSource.bookSourceUrl + '|' + key;
    Debug.starts.push(id);
    return new DebugSession(id, bookSource.bookSourceUrl, Debug.bookScript.get(id) ?? []);
  }
  static startDebugRss(_scope: Object, rssSource: { sourceUrl: string }): DebugSession {
    const id = 'rss:' + rssSource.sourceUrl;
    Debug.starts.push(id);
    return new DebugSession(id, rssSource.sourceUrl, Debug.rssScript.get(id) ?? []);
  }
  static startDebugRssWithKey(_scope: Object, rssSource: { sourceUrl: string }, key: string): DebugSession {
    const id = 'rss:' + rssSource.sourceUrl + '|' + key;
    Debug.starts.push(id);
    return new DebugSession(id, rssSource.sourceUrl, Debug.rssScript.get(id) ?? []);
  }
  static reset(): void {
    Debug.starts = [];
    Debug.cancellations = [];
    Debug.bookScript.clear();
    Debug.rssScript.clear();
  }
}
