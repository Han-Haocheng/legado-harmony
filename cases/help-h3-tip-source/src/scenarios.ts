// cases/help-h3-tip-source/src/scenarios.ts —— 重放（help 批 H3：CustomTipPlaceholder + SourceConfig）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

// 资源名替身：$r('app.string.placeholder_book_name') -> 'placeholder_book_name'
(globalThis as Record<string, Object>).$r = (name: string): string => name.replace('app.string.', '');

const TIP = await import(join(ETS, 'help/config/CustomTipPlaceholder.ts'));
const SRC = await import(join(ETS, 'help/config/SourceConfig.ts'));
const STORE = await import(join(ETS, 'help/config/AppConfigStore.ts'));
const CustomTipPlaceholder = TIP.CustomTipPlaceholder;
const SourceConfig = SRC.SourceConfig;
const stubPrefsState: Map<string, string | number | boolean | string[] | null> = STORE.stubPrefsState;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
function ktList(values: string[]): string { return '[' + values.join(', ') + ']'; }
const current = new Map<string, string[]>();
function rec(name: string, text: string): void {
  const rows = current.get(name);
  if (rows === undefined) { current.set(name, [text]); } else { rows.push(text); }
}
function flush(): void {
  current.forEach((rows: string[], name: string): void => {
    scenarios.push({ scenario: name, pages: rows.map((text: string): { text: string } => ({ text })) });
  });
  current.clear();
}

// s1: 12 个占位符 token/key/label（声明顺序）
for (const p of CustomTipPlaceholder.values() as { token: string; key: string; labelRes: string }[]) {
  rec('s1_tokens_keys_labels', p.token + '|' + p.key + '|' + p.labelRes);
}
flush();

rec('s2_extract_basic', 'a=' + ktList(CustomTipPlaceholder.extractPlaceholders('A{BookName}B{Time}C')));
rec('s2_extract_basic', 'empty=' + ktList(CustomTipPlaceholder.extractPlaceholders('')));
rec('s2_extract_basic', 'none=' + ktList(CustomTipPlaceholder.extractPlaceholders('plain text')));
flush();

rec('s3_extract_edges', 'nested=' + ktList(CustomTipPlaceholder.extractPlaceholders('A{B{C}}D')));
rec('s3_extract_edges', 'unclosed=' + ktList(CustomTipPlaceholder.extractPlaceholders('x{BookName')));
rec('s3_extract_edges', 'unclosed_mid=' + ktList(CustomTipPlaceholder.extractPlaceholders('{A}{B{c}')));
rec('s3_extract_edges', 'empty_braces=' + ktList(CustomTipPlaceholder.extractPlaceholders('{}x{X}')));
rec('s3_extract_edges', 'adjacent=' + ktList(CustomTipPlaceholder.extractPlaceholders('{A}{B}')));
rec('s3_extract_edges', 'dup=' + ktList(CustomTipPlaceholder.extractPlaceholders('{A}{A}')));
rec('s3_extract_edges', 'open_after_close=' + ktList(CustomTipPlaceholder.extractPlaceholders('}{A}')));
flush();

rec('s4_is_valid', 'empty=' + String(CustomTipPlaceholder.isValid('')));
rec('s4_is_valid', 'plain=' + String(CustomTipPlaceholder.isValid('plain')));
rec('s4_is_valid', 'one=' + String(CustomTipPlaceholder.isValid('{BookName}')));
rec('s4_is_valid', 'many=' + String(CustomTipPlaceholder.isValid('{BookName}-{Time}-{PageIndex}')));
rec('s4_is_valid', 'unknown=' + String(CustomTipPlaceholder.isValid('{Oops}')));
rec('s4_is_valid', 'mixed=' + String(CustomTipPlaceholder.isValid('{BookName}{Oops}')));
rec('s4_is_valid', 'unclosed=' + String(CustomTipPlaceholder.isValid('x{BookName')));
rec('s4_is_valid', 'lowercase=' + String(CustomTipPlaceholder.isValid('{bookname}')));
rec('s4_is_valid', 'space=' + String(CustomTipPlaceholder.isValid('{ BookName}')));
flush();

stubPrefsState.clear();

SourceConfig.setBookScore('o1', 'n1', 'a1', 5);
rec('s5_score_flow', 'book=' + String(SourceConfig.getBookScore('o1', 'n1', 'a1')));
rec('s5_score_flow', 'source=' + String(SourceConfig.getSourceScore('o1')));
SourceConfig.setBookScore('o1', 'n1', 'a1', 3);
rec('s5_score_flow', 'book2=' + String(SourceConfig.getBookScore('o1', 'n1', 'a1')));
rec('s5_score_flow', 'source2=' + String(SourceConfig.getSourceScore('o1')));
SourceConfig.setBookScore('o1', 'n2', 'a2', 2);
rec('s5_score_flow', 'source3=' + String(SourceConfig.getSourceScore('o1')));
rec('s5_score_flow', 'book3=' + String(SourceConfig.getBookScore('o1', 'n2', 'a2')));
flush();

SourceConfig.setBookScore('o2', 'n', 'a', 0);
rec('s6_zero_negative', 'zeroBook=' + String(SourceConfig.getBookScore('o2', 'n', 'a')));
rec('s6_zero_negative', 'zeroSource=' + String(SourceConfig.getSourceScore('o2')));
SourceConfig.setBookScore('o2', 'n', 'a', -4);
rec('s6_zero_negative', 'negBook=' + String(SourceConfig.getBookScore('o2', 'n', 'a')));
rec('s6_zero_negative', 'negSource=' + String(SourceConfig.getSourceScore('o2')));
SourceConfig.setBookScore('o2', 'n', 'a', 2);
rec('s6_zero_negative', 'upBook=' + String(SourceConfig.getBookScore('o2', 'n', 'a')));
rec('s6_zero_negative', 'upSource=' + String(SourceConfig.getSourceScore('o2')));
flush();

rec('s7_missing', 'book=' + String(SourceConfig.getBookScore('none', 'n', 'a')));
rec('s7_missing', 'source=' + String(SourceConfig.getSourceScore('none')));
flush();

SourceConfig.setBookScore('o3', 'n', 'a', 1);
SourceConfig.setBookScore('o30', 'n', 'a', 2);
SourceConfig.setBookScore('o4', 'n', 'a', 3);
SourceConfig.removeSource('o3');
rec('s8_remove_prefix', 's3=' + String(SourceConfig.getSourceScore('o3')));
rec('s8_remove_prefix', 's30=' + String(SourceConfig.getSourceScore('o30')));
rec('s8_remove_prefix', 's4=' + String(SourceConfig.getSourceScore('o4')));
rec('s8_remove_prefix', 'b3=' + String(SourceConfig.getBookScore('o3', 'n', 'a')));
rec('s8_remove_prefix', 'b30=' + String(SourceConfig.getBookScore('o30', 'n', 'a')));
rec('s8_remove_prefix', 'b4=' + String(SourceConfig.getBookScore('o4', 'n', 'a')));
flush();

stubPrefsState.set('unrelated:keep', 1);
SourceConfig.setBookScore('', 'n', '', 7);
rec('s9_empty_origin', 'source=' + String(SourceConfig.getSourceScore('')));
rec('s9_empty_origin', 'book=' + String(SourceConfig.getBookScore('', 'n', '')));
SourceConfig.removeSource('');
rec('s9_empty_origin', 'afterSource=' + String(SourceConfig.getSourceScore('')));
rec('s9_empty_origin', 'afterBook=' + String(SourceConfig.getBookScore('', 'n', '')));
rec('s9_empty_origin', 'otherKept=' + String(stubPrefsState.get('unrelated:keep') === 1));
flush();

const target = join(REPO, 'out', 'case', 'help-h3-tip-source', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: Object[] }): number => n + s.pages.length, 0), target }) + '\n');