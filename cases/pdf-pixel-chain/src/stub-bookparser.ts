// 边界替身：BookParser 在本 case 只被类型标注引用（ArkTS 的 interface 是类型面），
// 但 .ets 副本按值 import，故这里给一个运行期壳类。
export class BookParser {}
