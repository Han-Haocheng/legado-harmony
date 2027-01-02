// cases/bridge-source-rss-projection/src/flatten.ts —— BusMap 行 → 可比对文本页（排序后逐叶输出）。
// 同一函数被 scenarios.ts（产品实跑 actual）与 golden-gen.ts（契约期望 golden）共用，
// 只负责格式化，不含任何字段映射。

export interface Page { text: string }
export interface ScenarioOut { scenario: string; pages: Page[] }

export function keyList(row: Record<string, unknown>): string {
  return Object.keys(row).sort().join(',');
}

export function flattenInto(prefix: string, value: unknown, out: string[]): void {
  if (value !== null && typeof value === 'object' && !Array.isArray(value)) {
    const obj = value as Record<string, unknown>;
    for (const k of Object.keys(obj).sort()) {
      flattenInto(prefix + '.' + k, obj[k], out);
    }
    return;
  }
  out.push(prefix + '=' + JSON.stringify(value));
}

export function leafLines(row: Record<string, unknown>): string[] {
  const out: string[] = [];
  for (const k of Object.keys(row).sort()) {
    flattenInto(k, row[k], out);
  }
  return out;
}

export function rowPages(row: Record<string, unknown>): Page[] {
  const lines = ['keys=' + keyList(row)].concat(leafLines(row));
  return lines.map((text) => ({ text }));
}
