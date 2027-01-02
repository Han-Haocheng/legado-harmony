// cases/rss-source-importer/src/scenarios.ts —— stages[1]：10 场景重放（上游语义硬断言载体）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

async function main(): Promise<void> {
  const base = 'file://' + TREE + '/entry/src/main/ets/data/repository/';
  const IMPL = await import(base + 'RssSourceImporter.ts');
  const STUBS = await import('file://' + TREE + '/entry/src/main/ets/stubs/KitCoreFile.ts');
  const HTTP = await import('file://' + TREE + '/entry/src/main/ets/stubs/HttpStub.ts');
  const KIT = await import('file://' + TREE + '/entry/src/main/ets/stubs/KitAbility.ts');
  const SH = await import('file://' + TREE + '/entry/src/main/ets/help/source/SourceHelp.ts');
  const out: Scenario[] = [];

  // 上游 RssSourceImporter 只依赖 application/context（#759 起 save 委托 SourceHelp.insertRssSource，不再注入 DAO）
  const mkImporter = (): IMPL.RssSourceImporter =>
    new IMPL.RssSourceImporter(new KIT.UIAbilityContext());

  // 01 JSON 对象（无 sourceUrls）→ 单对象解析 + validate 通过
  {
    const imp = mkImporter();
    const list = await imp.read('{"sourceUrl":"https://a.example.com/rss","sourceName":"源甲"}');
    out.push({ scenario: '01 read JSON对象 单源解析', pages: [
      { text: String(list.length === 1 && list[0].sourceUrl === 'https://a.example.com/rss' && list[0].sourceName === '源甲') },
    ] });
  }
  // 02 JSON 对象带 sourceUrls 数组 → 逐个 readUrl（fake HTTP 两个源）+ 顺序合并
  {
    const imp = mkImporter();
    HTTP.fakeResponses.set('https://u1.example.com/list', { status: 200, body: '[{"sourceUrl":"https://s1","sourceName":"一"},{"sourceUrl":"https://s2","sourceName":"二"}]' });
    HTTP.fakeResponses.set('https://u2.example.com/list', { status: 200, body: '[{"sourceUrl":"https://s3","sourceName":"三"}]' });
    const list = await imp.read('{"sourceUrls":["https://u1.example.com/list","https://u2.example.com/list"]}');
    const urls = list.map((s: { sourceUrl: string }) => s.sourceUrl).join(',');
    const reqUrls = HTTP.httpLog.map((h: { url: string }) => h.url).join('|');
    out.push({ scenario: '02 read sourceUrls 数组逐个 readUrl', pages: [
      { text: urls },
      { text: reqUrls },
    ] });
  }
  // 03 readUrl 的 #requestWithoutUA：去尾 + UA 置 null
  {
    const imp = mkImporter();
    HTTP.httpLog.length = 0;
    HTTP.fakeResponses.set('https://u.example.com/x', { status: 200, body: '[{"sourceUrl":"https://sx","sourceName":"X"}]' });
    const list = await imp.read('https://u.example.com/x#requestWithoutUA');
    const req = HTTP.httpLog[0] as { url: string; ua: string };
    out.push({ scenario: '03 readUrl requestWithoutUA 去尾+UA null', pages: [
      { text: String(list.length === 1) },
      { text: req.url + '|' + req.ua },
    ] });
  }
  // 04 JSON 数组 → 逐元素解析（缺字段回落实体默认值）
  {
    const imp = mkImporter();
    const list = await imp.read('[{"sourceUrl":"https://a1"},{"sourceUrl":"https://a2","enabled":false}]');
    out.push({ scenario: '04 read JSON数组 解析+默认值', pages: [
      { text: String(list.length === 2 && list[0].enabled === true && list[1].enabled === false && list[0].showWebLog === false) },
    ] });
  }
  // 05 validate：单对象 sourceUrl 为空 → NoStackTraceException
  {
    const imp = mkImporter();
    const r = await imp.read('{"sourceName":"无址"}').then(() => 'no-throw').catch((e: Error) => e.name + ':' + e.message);
    out.push({ scenario: '05 validate 首元素空 sourceUrl 抛格式错', pages: [
      { text: String(r) },
    ] });
  }
  // 06 格式错误：非 JSON/URL/Uri → NoStackTraceException（wrong_format 文案经资源替身）
  {
    const imp = mkImporter();
    const r = await imp.read('随便一段文字').then(() => 'no-throw').catch((e: Error) => e.name + ':' + e.message);
    out.push({ scenario: '06 read 其余输入 抛 wrong_format', pages: [
      { text: String(r) },
    ] });
  }
  // 07 readUrl 逐项无 sourceUrl 键 → 抛格式错
  {
    const imp = mkImporter();
    HTTP.fakeResponses.set('https://bad.example.com/l', { status: 200, body: '[{"sourceName":"缺键"}]' });
    const r = await imp.read('https://bad.example.com/l').then(() => 'no-throw').catch((e: Error) => e.name);
    out.push({ scenario: '07 readUrl 无 sourceUrl 键抛错', pages: [
      { text: String(r) },
    ] });
  }
  // 08 file:// Uri → readText → 再走 read（嵌套 JSON 数组）
  {
    const imp = mkImporter();
    STUBS.fileTable.set('/tmp/rss.json', '[{"sourceUrl":"https://f1","sourceName":"F一"}]');
    const r = await imp.read('file:///tmp/rss.json').then((list: Array<{ sourceUrl: string }>) => 'ok:' + list[0].sourceUrl).catch((e: Error) => 'throw:' + e.message);
    out.push({ scenario: '08 file Uri 读文本再 read', pages: [
      { text: String(r) },
    ] });
  }
  // 09 file:// 不存在路径 → 抛错（不吞）
  {
    const imp = mkImporter();
    const r = await imp.read('file:///tmp/absent-rss.json').then(() => 'no-throw').catch((e: Error) => e.message.startsWith('ENOENT') ? 'ENOENT' : 'other');
    out.push({ scenario: '09 file Uri 缺失 ENOENT 不吞', pages: [
      { text: String(r) },
    ] });
  }
  // 10 save → SourceHelp.insertRssSource 逐条 insert（边界替身记录调用序）
  {
    SH.sourceHelpLog.length = 0;
    const imp = mkImporter();
    const s1 = { sourceUrl: 'https://x1', sourceName: 'x1' } as never;
    const s2 = { sourceUrl: 'https://x2', sourceName: 'x2' } as never;
    await imp.save([s1, s2]);
    out.push({ scenario: '10 save 逐条 insert 顺序', pages: [
      { text: SH.sourceHelpLog.join(',') },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'rss-source-importer', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'rss-source-importer'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
