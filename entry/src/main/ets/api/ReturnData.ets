/**
 * 上游 api/ReturnData.kt（30 行）1:1 落盘：#679 D1（卡 #682）。
 *
 * API 返回信封：isSuccess / errorMsg / data + 两个链式 setter。
 * 平台边界：Kotlin 的 `private set` 在 ArkTS 类字段上没有等价物，字段保持可读写（仅在控制面
 * 内部经 setter 改写；外部读取契约不变）。
 */
export class ReturnData {
  isSuccess: boolean = false;
  errorMsg: string = '未知错误,请联系开发者!';
  data: Object | null = null;

  setErrorMsg(errorMsg: string): ReturnData {
    this.isSuccess = false;
    this.errorMsg = errorMsg;
    return this;
  }

  setData(data: Object): ReturnData {
    this.isSuccess = true;
    this.errorMsg = '';
    this.data = data;
    return this;
  }
}
