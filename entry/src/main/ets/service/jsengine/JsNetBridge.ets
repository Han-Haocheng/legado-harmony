/**
 * JsNetBridge — P1（Goal #183）：jsengine Worker 线程内的同步网络桥（JsSyncHttpClient 实现）。
 * 子 Worker（entry/ets/workers/JsNetWorker.ets，官方多级 Worker：父 Worker 可创建子 Worker）执行
 * @ohos.net.http 异步请求；本线程 Atomics.wait 同步等待——父阻塞不影响子线程事件循环。
 * 未启动/超时 → transportOk=false（上游失败语义 = 错误文本进 body，不抛）。
 */
import { worker } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { JsSyncHttpClient, JsSyncHttpResponse } from './JsSyncHttpClient';
import { JsNetRequest, JsNetResult } from './JsNetTypes';

const DOMAIN: number = 0x4a35;
const TAG: string = 'JsNetBridge';
const STATE: number = 0;
const LEN: number = 1;
const OFFSET: number = 64;
const NET_SAB_BYTES: number = 1024 * 1024;
const NET_DEFAULT_TIMEOUT_MS: number = 30000;

export class JsNetBridge implements JsSyncHttpClient {
  private threadWorker: worker.ThreadWorker | null = null;
  private readonly sab: SharedArrayBuffer = new SharedArrayBuffer(NET_SAB_BYTES);
  private readonly i32: Int32Array = new Int32Array(this.sab);
  private readonly bytes: Uint8Array = new Uint8Array(this.sab);
  private started: boolean = false;

  private ensureNetWorker(): boolean {
    if (this.started) {
      return true;
    }
    try {
      const w: worker.ThreadWorker = new worker.ThreadWorker('entry/ets/workers/JsNetWorker.ets');
      w.onerror = (): void => {
        hilog.error(DOMAIN, TAG, '%{public}s', 'net worker onerror');
      };
      this.threadWorker = w;
      this.started = true;
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'net worker create failed: %{public}s', String(e));
      return false;
    }
  }

  request(method: string, url: string, headerJson: string | null, body: string | null,
    callTimeoutMs: number | null): JsSyncHttpResponse {
    const out = new JsSyncHttpResponse();
    out.url = url;
    if (!this.ensureNetWorker()) {
      out.transportOk = false;
      out.error = 'net worker unavailable';
      return out;
    }
    const timeoutMs: number = callTimeoutMs === null ? NET_DEFAULT_TIMEOUT_MS : callTimeoutMs;
    const reqObj = new JsNetRequest();
    reqObj.method = method;
    reqObj.url = url;
    reqObj.headerJson = headerJson;
    reqObj.body = body;
    reqObj.timeoutMs = timeoutMs;
    const enc: util.TextEncoder = new util.TextEncoder();
    const encoded: Uint8Array = enc.encodeInto(JSON.stringify(reqObj));
    Atomics.store(this.i32, STATE, 0);
    this.bytes.set(encoded, OFFSET);
    this.i32[LEN] = encoded.length;
    const w = this.threadWorker as worker.ThreadWorker;
    w.postMessage({ sab: this.sab });
    const waitResult: string = Atomics.wait(this.i32, STATE, 0, timeoutMs + 2000);
    if (waitResult !== 'ok') {
      out.transportOk = false;
      out.error = 'net worker ' + (waitResult === 'timed-out' ? 'timeout' : 'error') + ' after ' + timeoutMs + 'ms';
      return out;
    }
    const len: number = this.i32[LEN];
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: false });
    const text: string = decoder.decodeToString(this.bytes.subarray(OFFSET, OFFSET + len), { stream: false });
    try {
      const result = JSON.parse(text) as JsNetResult;
      out.transportOk = result.transportOk === true;
      out.status = result.status;
      out.body = result.body;
      out.error = result.error;
    } catch (e) {
      out.transportOk = false;
      out.error = 'malformed net reply: ' + text.substring(0, 120);
    }
    return out;
  }
}
