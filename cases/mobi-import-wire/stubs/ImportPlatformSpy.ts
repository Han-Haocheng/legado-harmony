// ImportPlatform 重放替身（spy，mobi-import-wire，非产品树）。
// 可证范围：导入链路是否进入写链（construct → prepare → createLocalBook → importFilesBatch）；
// 失效范围：真实 RdbBookStore 落库与 LocalBook 规划语义（本 case 不重放，见 README 证据边界）。
export class ImportPlatform {
  static calls: string[] = [];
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
  reset(): void { ImportPlatform.calls = []; },
  state(): { calls: string[] } { return { calls: ImportPlatform.calls.slice() }; },
};
