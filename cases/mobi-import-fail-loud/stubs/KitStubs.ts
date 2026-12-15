// cases/mobi-import-fail-loud/stubs/KitStubs.ts —— @kit.* 重放替身（本 case 专用，非产品树）。
// 可证范围：模块可解析、导出名与产品 import 绑定名一致；#345 拒识路径不触碰这些 API。
// 失效范围：真实 DocumentViewPicker / BusinessError / UIAbilityContext 语义不在重放面。
export const common: Record<string, unknown> = {};
export class BusinessError extends Error {}
export const picker: Record<string, unknown> = {};
