/**
 * JsNetWorker — P1（Goal #183）同步网络后端的子 Worker（父 = jsengine Worker 线程，官方多级 Worker）。
 * 协议：父线程把请求 JSON 写进 SAB（{seq, method, url, headerJson, body, timeoutMs}）→ postMessage；
 * 本线程 @ohos.net.http 异步请求（本线程事件循环空闲，await 安全）→ 结果 JSON 写回 SAB → notify。
 * 父线程 Atomics.wait 等待（父线程阻塞不影响本线程）。
 */
import { MessageEvents, ThreadWorkerGlobalScope, worker } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { JsNetRequest, JsNetResult } from '../service/jsengine/JsNetTypes';

const port: ThreadWorkerGlobalScope = worker.workerPort;
const STATE: number = 0;
const LEN: number = 1;
const OFFSET: number = 64;

function mapMethod(m: string): http.RequestMethod {
  if (m === 'POST') { return http.RequestMethod.POST; }
  if (m === 'HEAD') { return http.RequestMethod.HEAD; }
  return http.RequestMethod.GET;
}

port.onmessage = async (e: MessageEvents): Promise<void> => {
  const req: JsNetRequest = e.data as JsNetRequest;
  const sab: SharedArrayBuffer = (req as Object as Record<string, Object>).sab as SharedArrayBuffer;
  const i32: Int32Array = new Int32Array(sab);
  const bytes: Uint8Array = new Uint8Array(sab);
  const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: false });
  let resultText: string = '';
  try {
    const len: number = i32[LEN];
    const reqJson: string = decoder.decodeToString(bytes.subarray(OFFSET, OFFSET + len), { stream: false });
    const reqJ = JSON.parse(reqJson) as JsNetRequest;
    const url: string = reqJ.url;
    const method: string = reqJ.method;
    const headerJson: string | null = reqJ.headerJson;
    const body: string | null = reqJ.body;
    const timeoutMs: number = reqJ.timeoutMs;
    const header: Record<string, string> = headerJson === null ? ({} as Record<string, string>) : JSON.parse(headerJson) as Record<string, string>;
    const cli = http.createHttp();
    const opts: http.HttpRequestOptions = {
      method: mapMethod(method),
      header: header,
      extraData: body === null ? undefined : body,
      connectTimeout: timeoutMs,
      readTimeout: timeoutMs,
    };
    const resp = await cli.request(url, opts);
    cli.destroy();
    const out = new JsNetResult();
    out.seq = reqJ.seq;
    out.transportOk = true;
    out.status = resp.responseCode;
    out.body = String(resp.result);
    out.url = url;
    resultText = JSON.stringify(out);
  } catch (err) {
    const out = new JsNetResult();
    out.seq = -1;
    out.transportOk = false;
    out.error = String(err);
    resultText = JSON.stringify(out);
  }
  const enc: util.TextEncoder = new util.TextEncoder();
  const encoded: Uint8Array = enc.encodeInto(resultText);
  bytes.set(encoded, OFFSET);
  i32[LEN] = encoded.length;
  Atomics.store(i32, STATE, 1);
  Atomics.notify(i32, STATE, 1);
};
