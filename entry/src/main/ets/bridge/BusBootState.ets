/*
 * BusBootState.ets —— 启动门状态（issue #511 B0，方法 app.bootstrap.status 的唯一数据源）。
 *
 * ArkTS 容器页（FlutterPage 宿主）在 aboutToAppear 里 await AppConfigBootstrap.ready() +
 * AppModule.init()，成功后 markReady()，失败 markFailed()。Flutter 侧在 ready 之前禁调能力。
 */

import { BusMap } from './BusSpec';

export type BusBootPhase = 'booting' | 'ready' | 'failed';

export class BusBootState {
  private static phase: BusBootPhase = 'booting';
  private static detail: string = '';

  static markReady(): void {
    BusBootState.phase = 'ready';
    BusBootState.detail = 'AppConfigBootstrap.ready + AppModule.init 已完成';
  }

  static markFailed(reason: string): void {
    BusBootState.phase = 'failed';
    BusBootState.detail = reason;
  }

  static current(): BusMap {
    const status: BusMap = new Map<string, Object>();
    status.set('phase', BusBootState.phase);
    status.set('ready', BusBootState.phase === 'ready');
    status.set('detail', BusBootState.detail);
    return status;
  }
}
