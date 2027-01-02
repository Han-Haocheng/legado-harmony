// [case-glue] 边界替身：AnalyzeUrl.create 的抓取面（http 走 fixtures 注册表并计网络请求；data: 由 BookHelp 本地解码）。
export const __netState: {
  networkBodies: Map<string, Uint8Array>;
  responseCodes: Map<string, number>;
  networkFetches: number;
  reset: () => void;
} = {
  networkBodies: new Map<string, Uint8Array>(),
  responseCodes: new Map<string, number>(),
  networkFetches: 0,
  reset(): void {
    __netState.networkBodies.clear();
    __netState.responseCodes.clear();
    __netState.networkFetches = 0;
  },
};

export class AnalyzeUrl {
  readonly url: string;
  readonly urlNoQuery: string;

  private constructor(url: string) {
    this.url = url;
    this.urlNoQuery = url.split('?')[0];
  }

  static create(mUrl: string, _key: any = null, _page: any = null, _baseUrl: string = '',
    _source: any = null, _other: any = null): AnalyzeUrl {
    return new AnalyzeUrl(mUrl);
  }

  async getStrResponseAwait(): Promise<any> {
    const code: number = __netState.responseCodes.get(this.url) ?? 200;
    __netState.networkFetches++;
    const bytes: Uint8Array = __netState.networkBodies.get(this.url) ?? new Uint8Array(0);
    return {
      raw: {
        code: code,
        isSuccessful: (): boolean => code >= 200 && code < 300,
        body: { bytes: async (): Promise<Uint8Array> => bytes },
      },
    };
  }
}
