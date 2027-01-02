// cases/help-h6-direct-upload/src/scenarios.ts —— 重放（help 批 H6：DirectLinkUpload）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts，
// 边界（AnalyzeRule/ACache/FileUtils/ZipUtils/上传传输/ArkTs.util）为 __stubs 同形替身。
import * as nodefs from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const DL = await import(join(ETS, 'help/DirectLinkUpload.ts'));
const AR = await import(join(ETS, '__stubs/AnalyzeRule.ts'));
const AC = await import(join(ETS, '__stubs/ACache.ts'));
const FU = await import(join(ETS, '__stubs/FileUtils.ts'));
const ZU = await import(join(ETS, '__stubs/ZipUtils.ts'));
const TR = await import(join(ETS, '__stubs/DirectLinkUploadTransport.ts'));
const DirectLinkUpload = DL.DirectLinkUpload;
const DirectLinkUploadRule = DL.DirectLinkUploadRule;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}
function mkdirp(path: string): void { nodefs.mkdirSync(path, { recursive: true }); }
function writeText(path: string, text: string): void { mkdirp(dirname(path)); nodefs.writeFileSync(path, text, 'utf8'); }
function exists(path: string): boolean { return nodefs.existsSync(path); }

function reset(): void {
  AC.__cacheState.clear();
  AC.__cacheDirs.length = 0;
  FU.__fileUtilsState.createCalls.length = 0;
  ZU.__zipState.zipByteCalls.length = 0;
  ZU.__zipState.zipFileCalls.length = 0;
  TR.__transportState.requestedUrls.length = 0;
  TR.__transportState.uploadedFileNames.length = 0;
  TR.__transportState.uploadedContentTypes.length = 0;
  TR.__transportState.uploadedFileKinds.length = 0;
  TR.__transportState.uploadedFileContents.length = 0;
  TR.__transportState.nextError = null;
  TR.__transportState.nextResponse = { body: '', url: '' };
  AR.__ruleState.lastContent = null;
  AR.__ruleState.lastBaseUrl = null;
  AR.__ruleState.lastRule = null;
  AR.__ruleState.result = '';
}
function rule(uploadUrl: string = 'https://up.example/upload', downloadUrlRule: string = '$.data',
              summary: string = 's', compress: boolean = false): any {
  return new DirectLinkUploadRule(uploadUrl, downloadUrlRule, summary, compress);
}
function errName(e: any): string { return String(e.name) + ':' + String(e.message); }
function stripPrefix(text: string, prefix: string): string {
  return text.startsWith(prefix) ? text.substring(prefix.length) : text;
}

async function main(): Promise<void> {
  const root = nodefs.mkdtempSync(join(tmpdir(), 'help-h6-du-'));
  try {
    mkdirp(join(root, 'files'));
    DL.configureFilesDir((): string => join(root, 'files'));
    DL.configureCacheDir((): string => join(root, 'externalCache'));
    DirectLinkUpload.configureTransport(null);

    // s01 内置规则 / 配置读写 / getRule 回落 / 坏 JSON
    {
      reset();
      rec('s01_defaults_config', 'defaults.size=' + DirectLinkUpload.defaultRules.length);
      DirectLinkUpload.defaultRules.forEach((r: any, i: number): void => {
        rec('s01_defaults_config', 'default[' + i + ']=' + r.uploadUrl + '|' + r.downloadUrlRule + '|' + r.summary + '|' + r.compress + '|' + r.toString());
      });
      rec('s01_defaults_config', 'getConfig.before=' + DirectLinkUpload.getConfig());
      rec('s01_defaults_config', 'getRule.summary=' + DirectLinkUpload.getRule().summary);
      rec('s01_defaults_config', 'getSummary=' + DirectLinkUpload.getSummary());
      DirectLinkUpload.putConfig(rule('https://up.example/upload', '$.data', '我的规则', false));
      rec('s01_defaults_config', 'put.getSummary=' + DirectLinkUpload.getSummary());
      rec('s01_defaults_config', 'put.uploadUrl=' + DirectLinkUpload.getConfig().uploadUrl);
      rec('s01_defaults_config', 'put.compress=' + DirectLinkUpload.getConfig().compress);
      DirectLinkUpload.delConfig();
      rec('s01_defaults_config', 'del.getConfig=' + DirectLinkUpload.getConfig());
      rec('s01_defaults_config', 'del.getSummary=' + DirectLinkUpload.getSummary());
      AC.__cacheState.set(DirectLinkUpload.RULE_FILE_NAME, '{broken');
      rec('s01_defaults_config', 'corrupt.getConfig=' + DirectLinkUpload.getConfig());
      rec('s01_defaults_config', 'corrupt.getSummary=' + DirectLinkUpload.getSummary());
    }

    // s02 校验：uploadUrl / downloadUrlRule 为空（含空白）
    {
      reset();
      AR.__ruleState.result = 'ok';
      let r1 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('f.json', '{}', 'application/json', rule('', '$.data', 's', false)); } catch (e) { r1 = errName(e); }
      rec('s02_validation', 'uploadUrl.empty=' + r1);
      let r2 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('f.json', '{}', 'application/json', rule('  \n\t', '$.data', 's', false)); } catch (e) { r2 = errName(e); }
      rec('s02_validation', 'uploadUrl.blank=' + r2);
      let r3 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('f.json', '{}', 'application/json', rule('https://up.example/upload', '', 's', false)); } catch (e) { r3 = errName(e); }
      rec('s02_validation', 'downloadRule.empty=' + r3);
      let r4 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('f.json', '{}', 'application/json', rule('https://up.example/upload', ' \n', 's', false)); } catch (e) { r4 = errName(e); }
      rec('s02_validation', 'downloadRule.blank=' + r4);
      rec('s02_validation', 'requests.afterErrors=' + TR.__transportState.requestedUrls.length);
      rec('s02_validation', 'analyze.last=' + AR.__ruleState.lastRule);
    }

    // s03 普通上传：string 文件 + 默认规则（getRule 回落默认）
    {
      reset();
      TR.__transportState.nextResponse = { body: '{"data":"https://dl.example/f"}', url: 'https://up.example/upload' };
      AR.__ruleState.result = 'https://dl.example/f';
      const ret: string = await DirectLinkUpload.upLoad('rules.json', '{"a":1}', 'application/json');
      rec('s03_plain_string', 'ret=' + ret);
      rec('s03_plain_string', 'requests=' + TR.__transportState.requestedUrls.join(','));
      rec('s03_plain_string', 'names=' + TR.__transportState.uploadedFileNames.join(','));
      rec('s03_plain_string', 'contentTypes=' + TR.__transportState.uploadedContentTypes.join(','));
      rec('s03_plain_string', 'kinds=' + TR.__transportState.uploadedFileKinds.join(','));
      rec('s03_plain_string', 'contents=' + TR.__transportState.uploadedFileContents.join(','));
      rec('s03_plain_string', 'rule.last=' + AR.__ruleState.lastRule);
      rec('s03_plain_string', 'analyze.content=' + AR.__ruleState.lastContent);
      rec('s03_plain_string', 'analyze.baseUrl=' + AR.__ruleState.lastBaseUrl);
      rec('s03_plain_string', 'zipByte=' + ZU.__zipState.zipByteCalls.length);
      rec('s03_plain_string', 'zipFile=' + ZU.__zipState.zipFileCalls.length);
    }

    // s04 下载地址规则解析为空：抛「上传失败,<body>」
    {
      reset();
      TR.__transportState.nextResponse = { body: 'no-data', url: 'https://up.example/u' };
      AR.__ruleState.result = '';
      let r1 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('f.json', '{}', 'application/json', rule('https://up.example/upload', '$.missing', 's', false)); } catch (e) { r1 = errName(e); }
      rec('s04_download_blank', 'blank=' + r1);
      rec('s04_download_blank', 'analyze.last=' + AR.__ruleState.lastRule);
      TR.__transportState.nextResponse = { body: '{}', url: 'https://up.example/u' };
      AR.__ruleState.result = '   ';
      let r2 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('f.json', '{}', 'application/json', rule('https://up.example/upload', '$.missing', 's', false)); } catch (e) { r2 = errName(e); }
      rec('s04_download_blank', 'spaces=' + r2);
    }

    // s05 compress=true + string 文件
    {
      reset();
      TR.__transportState.nextResponse = { body: '{"data":"ok"}', url: 'https://up.example/u' };
      AR.__ruleState.result = 'ok';
      const ret: string = await DirectLinkUpload.upLoad('rules.json', '{"a":1}', 'application/json', rule('https://up.example/upload', '$.data', 's', true));
      rec('s05_compress_string', 'ret=' + ret);
      rec('s05_compress_string', 'names=' + TR.__transportState.uploadedFileNames.join(','));
      rec('s05_compress_string', 'contentTypes=' + TR.__transportState.uploadedContentTypes.join(','));
      rec('s05_compress_string', 'kinds=' + TR.__transportState.uploadedFileKinds.join(','));
      rec('s05_compress_string', 'contents=' + TR.__transportState.uploadedFileContents.join(','));
      rec('s05_compress_string', 'zipByte=' + ZU.__zipState.zipByteCalls.join(','));
      rec('s05_compress_string', 'zipFile=' + ZU.__zipState.zipFileCalls.length);
      rec('s05_compress_string', 'baseUrl=' + AR.__ruleState.lastBaseUrl);
    }

    // s06 compress=true + 对象文件
    {
      reset();
      TR.__transportState.nextResponse = { body: '{"data":"ok"}', url: 'https://up.example/u2' };
      AR.__ruleState.result = 'ok';
      const file = { k: 'v', n: 3 };
      const ret: string = await DirectLinkUpload.upLoad('rules.json', file, 'application/json', rule('https://up.example/upload', '$.data', 's', true));
      rec('s06_compress_object', 'ret=' + ret);
      rec('s06_compress_object', 'kinds=' + TR.__transportState.uploadedFileKinds.join(','));
      const raw: string = TR.__transportState.uploadedFileContents[TR.__transportState.uploadedFileContents.length - 1];
      const json: string = stripPrefix(raw, 'ZIP[rules.json]');
      rec('s06_compress_object', 'contents.norm=' + JSON.stringify(JSON.parse(json)));
      const zipRaw: string = ZU.__zipState.zipByteCalls[ZU.__zipState.zipByteCalls.length - 1];
      const zipJson: string = zipRaw.substring(zipRaw.indexOf('|') + 1);
      rec('s06_compress_object', 'zipByte.norm=' + JSON.stringify(JSON.parse(zipJson)));
    }

    // s07 compress=true 但 contentType=application/zip：不压缩
    {
      reset();
      TR.__transportState.nextResponse = { body: '{"data":"ok"}', url: 'https://up.example/u' };
      AR.__ruleState.result = 'ok';
      const ret: string = await DirectLinkUpload.upLoad('raw.zip', 'RAW', 'application/zip', rule('https://up.example/upload', '$.data', 's', true));
      rec('s07_zip_content_type', 'ret=' + ret);
      rec('s07_zip_content_type', 'names=' + TR.__transportState.uploadedFileNames.join(','));
      rec('s07_zip_content_type', 'contentTypes=' + TR.__transportState.uploadedContentTypes.join(','));
      rec('s07_zip_content_type', 'kinds=' + TR.__transportState.uploadedFileKinds.join(','));
      rec('s07_zip_content_type', 'contents=' + TR.__transportState.uploadedFileContents.join(','));
      rec('s07_zip_content_type', 'zipByte=' + ZU.__zipState.zipByteCalls.length);
      rec('s07_zip_content_type', 'zipFile=' + ZU.__zipState.zipFileCalls.length);
    }

    // s08 compress=true + File
    {
      reset();
      const cacheDir: string = join(root, 'externalCache');
      mkdirp(cacheDir);
      const input: string = join(root, 'in/rule.json');
      writeText(input, '{"x":1}');
      TR.__transportState.nextResponse = { body: '{"data":"https://dl/zip"}', url: 'https://up.example/u' };
      AR.__ruleState.result = 'https://dl/zip';
      const ret: string = await DirectLinkUpload.upLoad('rule.json', new TR.UploadLocalFile(input), 'application/json', rule('https://up.example/upload', '$.data', 's', true));
      rec('s08_compress_file', 'ret=' + ret);
      rec('s08_compress_file', 'names=' + TR.__transportState.uploadedFileNames.join(','));
      rec('s08_compress_file', 'contentTypes=' + TR.__transportState.uploadedContentTypes.join(','));
      rec('s08_compress_file', 'kinds=' + TR.__transportState.uploadedFileKinds.join(','));
      rec('s08_compress_file', 'contents=' + TR.__transportState.uploadedFileContents.join(','));
      rec('s08_compress_file', 'zipFile=' + ZU.__zipState.zipFileCalls.join(','));
      rec('s08_compress_file', 'zipByte=' + ZU.__zipState.zipByteCalls.length);
      rec('s08_compress_file', 'createFileReplace=' + FU.__fileUtilsState.createCalls.map((p: string): string => p.substring(p.lastIndexOf('/') + 1)).join(','));
      rec('s08_compress_file', 'zipExists=' + exists(join(cacheDir, 'upload/rule.json.zip')));
      rec('s08_compress_file', 'inputExists=' + exists(input));
    }

    // s09 compress=false + File：上传后删除调用方传入的 File
    {
      reset();
      const input: string = join(root, 'in/plain.json');
      writeText(input, 'hello');
      TR.__transportState.nextResponse = { body: '{"data":"d"}', url: 'https://up.example/u' };
      AR.__ruleState.result = 'd';
      const ret: string = await DirectLinkUpload.upLoad('plain.json', new TR.UploadLocalFile(input), 'text/plain', rule());
      rec('s09_no_compress_file', 'ret=' + ret);
      rec('s09_no_compress_file', 'names=' + TR.__transportState.uploadedFileNames.join(','));
      rec('s09_no_compress_file', 'contentTypes=' + TR.__transportState.uploadedContentTypes.join(','));
      rec('s09_no_compress_file', 'kinds=' + TR.__transportState.uploadedFileKinds.join(','));
      rec('s09_no_compress_file', 'contents=' + TR.__transportState.uploadedFileContents.join(','));
      rec('s09_no_compress_file', 'inputExists=' + exists(input));
      rec('s09_no_compress_file', 'zipByte=' + ZU.__zipState.zipByteCalls.length);
    }

    // s10 传输抛错
    {
      reset();
      const input: string = join(root, 'in/err.json');
      writeText(input, 'x');
      TR.__transportState.nextError = Object.assign(new Error('net down'), { name: 'IOException' });
      let r1 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('err.json', new TR.UploadLocalFile(input), 'text/plain', rule()); } catch (e) { r1 = errName(e); }
      rec('s10_transport_error', 'fileError=' + r1);
      rec('s10_transport_error', 'inputExists=' + exists(input));
      let r2 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('s.json', '{}', 'application/json', rule()); } catch (e) { r2 = errName(e); }
      rec('s10_transport_error', 'stringError=' + r2);
      rec('s10_transport_error', 'analyze.last=' + AR.__ruleState.lastRule);
    }

    // s11 压缩分支传输抛错：zip 文件保留
    {
      reset();
      const cacheDir: string = join(root, 'externalCache');
      mkdirp(cacheDir);
      const input: string = join(root, 'in/zipfail.json');
      writeText(input, 'z');
      TR.__transportState.nextError = Object.assign(new Error('boom'), { name: 'IOException' });
      let r1 = 'NO_THROW';
      try { await DirectLinkUpload.upLoad('zipfail.json', new TR.UploadLocalFile(input), 'application/json', rule('https://up.example/upload', '$.data', 's', true)); } catch (e) { r1 = errName(e); }
      rec('s11_zip_error_keeps_files', 'error=' + r1);
      rec('s11_zip_error_keeps_files', 'zipExists=' + exists(join(cacheDir, 'upload/zipfail.json.zip')));
      rec('s11_zip_error_keeps_files', 'inputExists=' + exists(input));
      rec('s11_zip_error_keeps_files', 'names=' + TR.__transportState.uploadedFileNames.join(','));
      rec('s11_zip_error_keeps_files', 'kinds=' + TR.__transportState.uploadedFileKinds.join(','));
    }
  } finally {
    nodefs.rmSync(root, { recursive: true, force: true });
  }

  const target = join(REPO, 'out/case/help-h6-direct-upload/actual.json');
  mkdirp(dirname(target));
  nodefs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
