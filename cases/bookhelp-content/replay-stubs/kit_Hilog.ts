// [case-glue] 边界替身：@kit.PerformanceAnalysisKit hilog（空实现；日志不进 golden 行）。
export const hilog = {
  info(_d: number, _t: string, _f: string, _m?: string): void {},
  warn(_d: number, _t: string, _f: string, _m?: string): void {},
  error(_d: number, _t: string, _f: string, _m?: string): void {},
  debug(_d: number, _t: string, _f: string, _m?: string): void {},
};
