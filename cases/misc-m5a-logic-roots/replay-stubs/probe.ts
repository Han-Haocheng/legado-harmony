// 重放侧观测记录器：与 cases/misc-m5a-logic-roots/stubs/probe/Probe.java 同语义（events 顺序与文本逐字一致）。
export const probe = {
  events: [] as string[],
  httpResponse: '',
  uriText: '',
  lastWritten: '',
  refuseOutputStream: false,
};

export function record(text: string): void {
  probe.events.push(text);
}

export function flushEvents(): string[] {
  const out: string[] = probe.events.slice();
  probe.events.length = 0;
  return out;
}

export function resetProbe(): void {
  probe.events.length = 0;
  probe.httpResponse = '';
  probe.uriText = '';
  probe.lastWritten = '';
  probe.refuseOutputStream = false;
}
