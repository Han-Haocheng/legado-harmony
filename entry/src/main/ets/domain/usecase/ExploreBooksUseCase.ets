import { BookSource } from '../../data/entities/BookSource';
import { SearchBook } from '../../data/entities/SearchBook';
import { ExploreBooksGateway } from '../gateway/ExploreBooksGateway';

/**
 * 上游 domain/usecase/ExploreBooksUseCase.kt（84 行）的 1:1 落地。
 *
 * 网关：canonical ExploreBooksGateway（domain/gateway/ExploreBooksGateway.ets，上游 3 个方法）。
 * TODO(接入)：
 *  1. 上游 `BookSource.copy().also { setTemporaryVariable(args) }` 产品 BookSource 没有对应方法 →
 *     本地平台替身 ExploreBooksSourceGateway.copyWithTemporaryVariable 承接（ExploreRepositoryImpl 实现，
 *     语义：副本 + 临时变量，不改源对象），接入时换成实体自带的实现。
 * 排名模块两处循环条件（<20 本 且 <3 页、后一页抛错即止）与上游逐字一致。
 */
export class SourceNotFound extends Error {
  constructor(sourceUrl: string) {
    super('Source not found: ' + sourceUrl);
    this.name = 'SourceNotFound';
  }
}

export class NoExploreUrl extends Error {
  constructor(sourceUrl: string) {
    super('No explore url: ' + sourceUrl);
    this.name = 'NoExploreUrl';
  }
}

export class ExploreRequest {
  source: BookSource;
  url: string;

  constructor(source: BookSource, url: string) {
    this.source = source;
    this.url = url;
  }
}

export class ExploreResult {
  resolvedUrl: string;
  books: SearchBook[];

  constructor(resolvedUrl: string, books: SearchBook[]) {
    this.resolvedUrl = resolvedUrl;
    this.books = books;
  }
}

/** 网关端口：canonical ExploreBooksGateway（上游 3 方法）+ 本端平台替身 copyWithTemporaryVariable */
export interface ExploreBooksSourceGateway extends ExploreBooksGateway {
  /** 上游是 BookSource.copy().setTemporaryVariable(args)；本端 BookSource 未搬 temporaryVariable */
  copyWithTemporaryVariable(source: BookSource, args: string): BookSource;
}

export class ExploreBooksUseCase {
  /** 排名类模块自动加载的最大书本数 */
  static readonly MAX_RANKING_BOOKS: number = 20;
  /** 排名类模块自动加载的最大页数 */
  static readonly MAX_RANKING_PAGES: number = 3;

  private readonly gateway: ExploreBooksSourceGateway;

  constructor(gateway: ExploreBooksSourceGateway) {
    this.gateway = gateway;
  }

  async execute(sourceUrl: string, moduleUrl: string | null, args: string | null, page: number = 1,
    key: string | null = null): Promise<ExploreResult> {
    const request: ExploreRequest = await this.resolveRequest(sourceUrl, moduleUrl, args, key);
    const books: SearchBook[] = await this.gateway.exploreBooks(request.source, request.url, page, key);
    if (books.length > 0) {
      await this.gateway.saveSearchBooks(books);
    }
    return new ExploreResult(request.url, books);
  }

  async executeForRanking(sourceUrl: string, moduleUrl: string | null, args: string | null): Promise<SearchBook[]> {
    const request: ExploreRequest = await this.resolveRequest(sourceUrl, moduleUrl, args, null);
    let books: SearchBook[] = await this.gateway.exploreBooks(request.source, request.url, 1, null);
    let page: number = 1;
    while (books.length < ExploreBooksUseCase.MAX_RANKING_BOOKS && page < ExploreBooksUseCase.MAX_RANKING_PAGES) {
      page++;
      let next: SearchBook[] = [];
      try {
        next = await this.gateway.exploreBooks(request.source, request.url, page, null);
      } catch (err) {
        next = [];
      }
      if (next.length === 0) {
        break;
      }
      books = books.concat(next);
    }
    const result: SearchBook[] = books.length > ExploreBooksUseCase.MAX_RANKING_BOOKS
      ? books.slice(0, ExploreBooksUseCase.MAX_RANKING_BOOKS) : books;
    if (result.length > 0) {
      await this.gateway.saveSearchBooks(result);
    }
    return result;
  }

  private async resolveRequest(sourceUrl: string, moduleUrl: string | null, args: string | null,
    key: string | null): Promise<ExploreRequest> {
    const base: BookSource | null = await this.gateway.getBookSource(sourceUrl);
    if (base === null) {
      throw new SourceNotFound(sourceUrl);
    }
    const source: BookSource = (args !== null && args.trim().length > 0)
      ? this.gateway.copyWithTemporaryVariable(base, args) : base;
    let url: string | null = moduleUrl;
    if (url === null && key !== null) {
      url = source.searchUrl;
    }
    if (url === null || url.trim().length === 0) {
      url = source.exploreUrl;
    }
    if (url === null || url.trim().length === 0) {
      throw new NoExploreUrl(sourceUrl);
    }
    return new ExploreRequest(source, url);
  }
}
