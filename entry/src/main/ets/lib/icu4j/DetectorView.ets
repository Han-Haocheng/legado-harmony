// Java 版识别器直接读 CharsetDetector 的包内字段；TS 用窄接口表达同一组只读状态，
// 避免识别器与 CharsetDetector 之间出现运行时循环依赖（ArkTS 的 implements 也要求显式接口）。
export interface DetectorView {
  fInputBytes: number[];
  fInputLen: number;
  fRawInput: number[];
  fRawLength: number;
  fC1Bytes: boolean;
}
