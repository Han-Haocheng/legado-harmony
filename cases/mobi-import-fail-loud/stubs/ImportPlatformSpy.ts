// ImportPlatform 重放替身（spy）：只记录「写入链三个入口」是否被调——construct / prepare /
// createLocalBook / importFilesBatch（经 createLocalBook 返回的规划对象）。真实产品里 books 表
// 的唯一写路径就是这条链（ImportPlatform 构造 → prepare → createLocalBook().importFilesBatch →
// RdbBookStore），链上零调用 = books 表不可能有新行。
// 可证范围：拒识闸口在写链任何入口之前生效；writtenUrls() 回读恒空（本次零写入）。
// 失效范围：真实 RdbBookStore 落库与 LocalBook 规划语义（本 case 不重放，见 README 证据边界）。
export class ImportPlatform {
  static calls: string[] = [];
  static rows: number = 0;
  readonly bookStore: { writtenUrls(): string[] };
  constructor(_context: unknown, _store: unknown) {
    ImportPlatform.calls.push('construct');
    this.bookStore = { writtenUrls: (): string[] => [] };
  }
  async prepare(_uris: string[]): Promise<void> {
    ImportPlatform.calls.push('prepare');
  }
  createLocalBook(): { importFilesBatch(_uris: string[]): void } {
    ImportPlatform.calls.push('createLocalBook');
    return {
      importFilesBatch(_uris: string[]): void {
        ImportPlatform.calls.push('importFilesBatch');
      },
    };
  }
}
export const importSpy = {
  reset(rows: number): void {
    ImportPlatform.calls = [];
    ImportPlatform.rows = rows;
  },
  state(): { calls: string[]; rows: number } {
    return { calls: ImportPlatform.calls.slice(), rows: ImportPlatform.rows };
  },
};
