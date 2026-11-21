import { readFileSync } from 'node:fs';

const golden = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const actual = JSON.parse(readFileSync(process.argv[3], 'utf8'));

const byName = new Map(actual.map((s) => [s.scenario, s]));
let totalPages = 0, samePages = 0, sameScenarios = 0;
const details = [];

for (const g of golden) {
  const a = byName.get(g.scenario);
  if (!a) { details.push({ scenario: g.scenario, status: 'missing' }); continue; }
  const n = Math.max(g.pages.length, a.pages.length);
  let same = 0;
  const diffs = [];
  for (let i = 0; i < n; i++) {
    const gp = g.pages[i], ap = a.pages[i];
    totalPages++;
    if (gp && ap && gp.text === ap.text) { same++; samePages++; }
    else diffs.push({ page: i, expected: gp ? gp.text : '<none>', actual: ap ? ap.text : '<none>' });
  }
  if (g.pageCount === a.pageCount && diffs.length === 0) sameScenarios++;
  details.push({
    scenario: g.scenario,
    expectedPages: g.pageCount,
    actualPages: a.pageCount,
    samePages: same,
    pageCountMatch: g.pageCount === a.pageCount,
    firstDiffs: diffs.slice(0, 3),
  });
}

const rate = totalPages === 0 ? 0 : (samePages * 100 / totalPages);
console.log(JSON.stringify({
  totalPages, samePages, sameScenarios, totalScenarios: golden.length,
  pageFidelityPct: Math.round(rate * 10) / 10,
  details,
}, null, 1));
