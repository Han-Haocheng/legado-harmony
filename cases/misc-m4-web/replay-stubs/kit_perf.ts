// 重放边界替身：@kit.PerformanceAnalysisKit 的 hilog（AppLog 只打日志）
export const hilog = {
  info(_domain: number, _tag: string, _format: string, _message?: string): void {},
  warn(_domain: number, _tag: string, _format: string, _message?: string): void {},
  error(_domain: number, _tag: string, _format: string, _message?: string): void {},
  debug(_domain: number, _tag: string, _format: string, _message?: string): void {},
};
