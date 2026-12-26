/*
 * methods/AppMethods.ets —— app.bootstrap.status（第 18 号点）。
 *
 * 只读 BusBootState；状态由 ArkTS 容器页在 AppConfigBootstrap.ready + AppModule.init 完成后写入。
 * Flutter 侧 boot 门：phase != 'ready' 时禁止调用别的能力。
 */

import { BusBootState } from '../BusBootState';
import { BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn } from '../BusSpec';

class AppBootstrapStatusHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    ok(BusBootState.current());
  }
}

export function appMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'app.bootstrap.status', params: '', returns: 'object(phase,ready,detail)', handler: new AppBootstrapStatusHandler() },
  ];
}
