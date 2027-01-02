// 重放边界替身：@kit.BasicServicesKit 的 BusinessError（HttpServer 只用作 catch 类型标注）
export class BusinessError extends Error { code: number = 0; }
