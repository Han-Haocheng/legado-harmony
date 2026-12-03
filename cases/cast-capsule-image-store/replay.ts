// 基线断言：直接比 scenario.ts 的 actual 与 expected（期望值来自上游 golden 的字面量）。
import { runScenarios } from './scenario.ts';

const rows = await runScenarios();
const checks = rows.map((row, index) => ({
  name: row.scenario + '#' + index + ' ' + row.expected.split('=')[0],
  expected: row.expected,
  actual: row.actual,
  pass: row.actual === row.expected,
}));
const failed = checks.filter((check) => !check.pass);
process.stdout.write(JSON.stringify({
  case: 'cast-capsule-image-store',
  total: checks.length,
  failed: failed.length,
  pass: failed.length === 0,
  checks,
}) + '\n');
