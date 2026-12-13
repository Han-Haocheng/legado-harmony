/**
 * JsNetTypes — P1（Goal #183）网络桥的共享 wire 类型（jsengine 线程与 net 子 Worker 共用，单源）。
 * ArkTS 禁对象字面量 → 显式类；实例经 JSON.stringify/parse 与 SAB 传递。
 */
export class JsNetRequest {
  seq: number = 0;
  method: string = 'GET';
  url: string = '';
  headerJson: string | null = null;
  body: string | null = null;
  timeoutMs: number = 30000;
}
export class JsNetResult {
  seq: number = 0;
  transportOk: boolean = false;
  status: number = 0;
  body: string = '';
  error: string = '';
  url: string = '';
}
