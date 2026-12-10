// 重放垫片：BubbleSettings 的等价物（真实实现依赖设置网关与 AppModule，重放里只需可断言的开关状态）
export class BubbleSettings {
  static currentDirName: string = 'builtin_default';
  static force: boolean = false;

  static get activeDirName(): string {
    const name = BubbleSettings.currentDirName.trim();
    return name.length > 0 ? name : 'builtin_default';
  }

  static get forceSoftwareParagraphBubble(): boolean {
    return BubbleSettings.force;
  }

  static async setActiveDirName(dirName: string): Promise<void> {
    BubbleSettings.currentDirName = dirName;
  }

  static async setForceSoftwareParagraphBubble(enabled: boolean): Promise<void> {
    BubbleSettings.force = enabled;
  }
}
