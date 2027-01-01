// case 替身：AppModule.context.filesDir（heory: ThemeConfigStore 在未 configure 时回落）
export class AppModule {
  static context: { filesDir: string } = { filesDir: '' };
}