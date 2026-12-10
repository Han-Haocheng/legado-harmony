// 重放垫片：只提供上游 splitties.appCtx 的等价物（filesDir 由 scenarios 注入）
export const AppModule = {
  context: { filesDir: '' },
};
