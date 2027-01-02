// 重放边界替身：di/AppModule 的 bookSources / rssSources / context.resourceManager
export class AppModule {
  static bookSourcesMap: Map<string, { bookSourceUrl: string; bookSourceName: string }> = new Map();
  static rssSourcesMap: Map<string, { sourceUrl: string; sourceName: string }> = new Map();
  static cannotEmptyText: string = 'The input content cannot be empty';
  static bookSources = {
    async getBookSource(tag: string): Promise<{ bookSourceUrl: string; bookSourceName: string } | null> {
      return AppModule.bookSourcesMap.has(tag) ? AppModule.bookSourcesMap.get(tag)! : null;
    },
  };
  static rssSources = {
    async getByKey(tag: string): Promise<{ sourceUrl: string; sourceName: string } | null> {
      return AppModule.rssSourcesMap.has(tag) ? AppModule.rssSourcesMap.get(tag)! : null;
    },
  };
  static context = {
    resourceManager: {
      getStringByNameSync(name: string): string {
        return name === 'cannot_empty' ? AppModule.cannotEmptyText : name;
      },
    },
  };
}
