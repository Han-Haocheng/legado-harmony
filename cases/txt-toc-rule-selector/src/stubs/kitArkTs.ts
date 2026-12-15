// case 替身：@kit.ArkTS 的 util（issue #329）。
// 只有 utils/Charsets.ts 依赖它（utf8Encode 的 TextEncoder 面），本 case 不跑编码路径。
// 口径登记见 cases/txt-toc-rule-selector/README.md「证据边界」。

export const util: Record<string, unknown> = {};
