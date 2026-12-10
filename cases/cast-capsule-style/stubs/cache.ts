// 平台替身：CastCapsuleImageCache 最小面。style case 的 44 项断言不触底图缓存（可证范围：模块解析 + 类存在），
// 仅为其占位；store 中 saveImage/deleteImage/preload 等真正走缓存的方法不在本 case 断言面内（失效范围：
// 调用即抛错而非假绿）。底图行为的 1:1 断言在 cast-capsule-image-store case（stub-image + 真 Cache 源）。
export class CastCapsuleImageCache {}
