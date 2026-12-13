// @kit.PerformanceAnalysisKit 最小 shim（error 落 console 便于 replay 排障）。
export const hilog = { info: () => {}, warn: () => {}, error: (_d, _t, m) => console.error('[hilog] ' + String(m)), debug: () => {} };
