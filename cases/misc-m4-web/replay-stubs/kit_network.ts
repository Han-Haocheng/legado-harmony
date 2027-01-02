// 重放边界替身：@kit.NetworkKit（HttpServer 只在 start/accept 用到 socket；重放不触网）
export const socket: Record<string, Object> = {};
