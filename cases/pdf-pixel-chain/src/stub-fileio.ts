// 边界替身：@kit.CoreFileKit 的 fileIo 面，只为 import 可解析而存在。
// 本 case 的离线重放不注入 cacheRoot（PdfBookParser.setCacheRoot 不在重放路径上），
// coverPathOf 返回空串 → upBookCover 在任何 fileIo.accessSync 调用之前就早退，
// 因此本替身**不被调用**；它唯一的职责是让 #388 之后新增的
// import { fileIo } from '@kit.CoreFileKit' 在 Node 离线重放下可解析。
// 平台能力本身（真实取字节 / 写盘）仍是设备定论，见 README「证据边界」。
export const fileIo = {
  accessSync(_path: string): boolean { return false; },
};
