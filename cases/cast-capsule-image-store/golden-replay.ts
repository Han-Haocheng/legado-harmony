// golden 侧 actual：同一批 11 场景，输出 [{scenario,pages:[{text}]}]（供 verify-fidelity 对拍）。
import { runScenarios } from './scenario.ts';

const rows = await runScenarios();
const order: string[] = [];
const byScenario = new Map<string, string[]>();
for (const row of rows) {
  if (!byScenario.has(row.scenario)) {
    order.push(row.scenario);
    byScenario.set(row.scenario, []);
  }
  byScenario.get(row.scenario)!.push(row.actual);
}
const out = order.map((scenario) => ({
  scenario,
  pages: (byScenario.get(scenario) ?? []).map((text) => ({ text })),
}));
process.stdout.write(JSON.stringify(out) + '\n');
