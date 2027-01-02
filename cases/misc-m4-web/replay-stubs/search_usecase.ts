// 重放边界替身：domain/usecase/SearchBooksUseCase 的模型与可编排 execute（Socket 侧只依赖这些契约）
export class SearchRunEvent {
  static readonly STARTED: string = 'started';
  static readonly PROGRESS: string = 'progress';
  static readonly FINISHED: string = 'finished';
  readonly kind: string;
  readonly upsertBooks: any[];
  readonly removedBookUrls: string[];
  readonly resultCount: number;
  readonly processedSources: number;
  readonly totalSources: number;
  readonly isEmpty: boolean;
  readonly hasMore: boolean;
  constructor(kind: string, upsertBooks: any[] = [], removedBookUrls: string[] = [], resultCount: number = 0,
    processedSources: number = 0, totalSources: number = 0, isEmpty: boolean = false, hasMore: boolean = false) {
    this.kind = kind; this.upsertBooks = upsertBooks; this.removedBookUrls = removedBookUrls;
    this.resultCount = resultCount; this.processedSources = processedSources; this.totalSources = totalSources;
    this.isEmpty = isEmpty; this.hasMore = hasMore;
  }
}
export class BookSearchRequest {
  keyword: string;
  page: number;
  scope: any;
  matchMode: number;
  concurrency: number;
  types: Set<number> | null;
  constructor(keyword: string, page: number, scope: any, matchMode: number,
    concurrency: number, types: Set<number> | null = null) {
    this.keyword = keyword; this.page = page; this.scope = scope; this.matchMode = matchMode;
    this.concurrency = concurrency; this.types = types;
  }
}
export class BookSearchControl {
  static totalResumes: number = 0;
  private resumed: boolean = true;
  resume(): void { this.resumed = true; BookSearchControl.totalResumes++; }
  pause(): void { this.resumed = false; }
  async awaitResumed(): Promise<void> {}
}
export class SearchBooksUseCase {
  script: ((req: BookSearchRequest) => SearchRunEvent[]) | null = null;
  throwMessage: string | null = null;
  requests: string[] = [];
  async execute(request: BookSearchRequest, _control: BookSearchControl,
    onEvent: (event: SearchRunEvent) => void): Promise<void> {
    this.requests.push('execute:key=' + request.keyword + ',page=' + request.page + ',scope=' + request.scope.raw
      + ',matchMode=' + request.matchMode + ',concurrency=' + request.concurrency);
    if (this.throwMessage !== null) { throw new Error(this.throwMessage); }
    const events = this.script ? this.script(request) : [];
    for (const ev of events) { onEvent(ev); }
  }
}
