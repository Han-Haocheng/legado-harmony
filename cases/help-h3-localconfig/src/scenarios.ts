// cases/help-h3-localconfig/src/scenarios.ts —— 重放（help 批 H3：LocalConfig）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const LC = await import(join(ETS, 'help/config/LocalConfig.ts'));
const STORE = await import(join(ETS, 'help/config/AppConfigStore.ts'));
const LocalConfig = LC.LocalConfig;
const stubPrefsState: Map<string, string | number | boolean | string[] | null> = STORE.stubPrefsState;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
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

stubPrefsState.clear();

// s1: 默认值
rec('s1_defaults', 'password=' + String(LocalConfig.password));
rec('s1_defaults', 'lastBackup=' + String(LocalConfig.lastBackup));
rec('s1_defaults', 'privacyPolicyOk=' + String(LocalConfig.privacyPolicyOk));
rec('s1_defaults', 'navExtended=' + String(LocalConfig.navExtended));
rec('s1_defaults', 'appLocaleMigrated=' + String(LocalConfig.appLocaleMigrated));
rec('s1_defaults', 'needUpHttpTTS=' + String(LocalConfig.needUpHttpTTS));
rec('s1_defaults', 'needUpTxtTocRule=' + String(LocalConfig.needUpTxtTocRule));
rec('s1_defaults', 'needUpRssSources=' + String(LocalConfig.needUpRssSources));
rec('s1_defaults', 'needUpDictRule=' + String(LocalConfig.needUpDictRule));
rec('s1_defaults', 'versionCode=' + String(LocalConfig.versionCode));
rec('s1_defaults', 'bookInfoDeleteAlert=' + String(LocalConfig.bookInfoDeleteAlert));
rec('s1_defaults', 'deleteBookOriginal=' + String(LocalConfig.deleteBookOriginal));
flush();

// s2: 首次打开
rec('s2_first_open', 'first=' + String(LocalConfig.isFirstOpenApp));
rec('s2_first_open', 'second=' + String(LocalConfig.isFirstOpenApp));
rec('s2_first_open', 'stored=' + String(LocalConfig.getBoolean('firstOpen', true)));
flush();

// s3: isLastVersion（含 firstOpenKey 分支）
rec('s3_is_last_version', 'read1=' + String(LocalConfig.readHelpVersionIsLast));
rec('s3_is_last_version', 'read2=' + String(LocalConfig.readHelpVersionIsLast));
rec('s3_is_last_version', 'readVer=' + String(LocalConfig.getInt('readHelpVersion', 0)));
LocalConfig.putBoolean('firstRead', false);
LocalConfig.remove('readHelpVersion');
rec('s3_is_last_version', 'firstReadFalse=' + String(LocalConfig.readHelpVersionIsLast));
rec('s3_is_last_version', 'firstReadFalseVer=' + String(LocalConfig.getInt('readHelpVersion', 0)));
rec('s3_is_last_version', 'rule1=' + String(LocalConfig.ruleHelpVersionIsLast));
rec('s3_is_last_version', 'rule2=' + String(LocalConfig.ruleHelpVersionIsLast));
rec('s3_is_last_version', 'ruleVer=' + String(LocalConfig.getInt('ruleHelpVersion', 0)));
rec('s3_is_last_version', 'backup1=' + String(LocalConfig.backupHelpVersionIsLast));
rec('s3_is_last_version', 'backupVer=' + String(LocalConfig.getInt('backupHelpVersion', 0)));
LocalConfig.putBoolean('firstBackup', false);
LocalConfig.remove('backupHelpVersion');
rec('s3_is_last_version', 'backupFirstFalse=' + String(LocalConfig.backupHelpVersionIsLast));
rec('s3_is_last_version', 'backupFirstFalseVer=' + String(LocalConfig.getInt('backupHelpVersion', 0)));
flush();

// s4: 默认数据版本门控
LocalConfig.markHttpTTSUpToDate();
rec('s4_default_gates', 'http=' + String(LocalConfig.getInt('httpTtsVersion', 0)) + '/' + String(LocalConfig.needUpHttpTTS));
LocalConfig.markHttpTTSUpToDate();
rec('s4_default_gates', 'httpAgain=' + String(LocalConfig.getInt('httpTtsVersion', 0)));
LocalConfig.markTxtTocRuleUpToDate();
rec('s4_default_gates', 'txt=' + String(LocalConfig.getInt('txtTocRuleVersion', 0)) + '/' + String(LocalConfig.needUpTxtTocRule));
LocalConfig.markRssSourcesUpToDate();
rec('s4_default_gates', 'rss=' + String(LocalConfig.getInt('rssSourceVersion', 0)) + '/' + String(LocalConfig.needUpRssSources));
LocalConfig.markDictRuleUpToDate();
rec('s4_default_gates', 'dict=' + String(LocalConfig.getInt('needUpDictRule', 0)) + '/' + String(LocalConfig.needUpDictRule));
LocalConfig.putInt('httpTtsVersion', 99);
LocalConfig.markHttpTTSUpToDate();
rec('s4_default_gates', 'httpHigher=' + String(LocalConfig.getInt('httpTtsVersion', 0)) + '/' + String(LocalConfig.needUpHttpTTS));
LocalConfig.putInt('txtTocRuleVersion', 3);
rec('s4_default_gates', 'txtOld=' + String(LocalConfig.needUpTxtTocRule));
LocalConfig.markTxtTocRuleUpToDate();
rec('s4_default_gates', 'txtMarked=' + String(LocalConfig.getInt('txtTocRuleVersion', 0)));
LocalConfig.putInt('rssSourceVersion', 5);
rec('s4_default_gates', 'rssOld=' + String(LocalConfig.needUpRssSources));
LocalConfig.markRssSourcesUpToDate();
rec('s4_default_gates', 'rssMarked=' + String(LocalConfig.getInt('rssSourceVersion', 0)));
LocalConfig.putInt('needUpDictRule', 2);
rec('s4_default_gates', 'dictOld=' + String(LocalConfig.needUpDictRule));
LocalConfig.markDictRuleUpToDate();
rec('s4_default_gates', 'dictMarked=' + String(LocalConfig.getInt('needUpDictRule', 0)));
flush();

// s5: password / lastBackup / privacyPolicyOk
LocalConfig.password = 'abc';
rec('s5_password_backup', 'pw1=' + String(LocalConfig.password));
rec('s5_password_backup', 'repoPw=' + String(stubPrefsState.get('password')));
LocalConfig.password = null;
rec('s5_password_backup', 'pwNull=' + String(LocalConfig.password));
LocalConfig.password = 'xyz';
LocalConfig.password = '';
rec('s5_password_backup', 'pwEmpty=' + String(LocalConfig.password));
LocalConfig.lastBackup = 1234567890123;
rec('s5_password_backup', 'lastBackup=' + String(LocalConfig.lastBackup));
rec('s5_password_backup', 'repoLastBackup=' + String(stubPrefsState.get('last_backup')));
LocalConfig.privacyPolicyOk = true;
rec('s5_password_backup', 'privacy1=' + String(LocalConfig.privacyPolicyOk));
LocalConfig.privacyPolicyOk = false;
rec('s5_password_backup', 'privacy2=' + String(LocalConfig.privacyPolicyOk));
rec('s5_password_backup', 'repoPrivacy=' + String(stubPrefsState.get('privacy_policy_ok')));
flush();

// s6: 杂项开关
rec('s6_flags', 'navDefault=' + String(LocalConfig.navExtended));
LocalConfig.navExtended = true;
rec('s6_flags', 'navSet=' + String(LocalConfig.navExtended) + '/' + String(LocalConfig.getBoolean('navExtended', false)));
rec('s6_flags', 'localeDefault=' + String(LocalConfig.appLocaleMigrated));
LocalConfig.appLocaleMigrated = true;
rec('s6_flags', 'localeSet=' + String(LocalConfig.appLocaleMigrated));
rec('s6_flags', 'alertDefault=' + String(LocalConfig.bookInfoDeleteAlert));
LocalConfig.bookInfoDeleteAlert = false;
rec('s6_flags', 'alertSet=' + String(LocalConfig.bookInfoDeleteAlert));
rec('s6_flags', 'deleteDefault=' + String(LocalConfig.deleteBookOriginal));
LocalConfig.deleteBookOriginal = true;
rec('s6_flags', 'deleteSet=' + String(LocalConfig.deleteBookOriginal));
flush();

// s7: versionCode
rec('s7_version_code', 'default=' + String(LocalConfig.versionCode));
LocalConfig.versionCode = 202601020755;
rec('s7_version_code', 'set=' + String(LocalConfig.versionCode));
rec('s7_version_code', 'raw=' + String(LocalConfig.getLong('appVersionCode', 0)));
flush();

// s8: SharedPreferences 委托面
rec('s8_shared_surface', 'bool=' + String(LocalConfig.getBoolean('missing', true)));
rec('s8_shared_surface', 'int=' + String(LocalConfig.getInt('missing', 7)));
rec('s8_shared_surface', 'long=' + String(LocalConfig.getLong('missing', 9)));
rec('s8_shared_surface', 'stringDef=' + String(LocalConfig.getString('missing', 'd')));
rec('s8_shared_surface', 'stringNull=' + String(LocalConfig.getString('missing')));
LocalConfig.putString('k', 'v');
LocalConfig.putBoolean('kb', true);
LocalConfig.putInt('ki', 3);
LocalConfig.putLong('kl', 4);
rec('s8_shared_surface', 'k=' + String(LocalConfig.getString('k', '')));
rec('s8_shared_surface', 'kb=' + String(LocalConfig.getBoolean('kb', false)));
rec('s8_shared_surface', 'ki=' + String(LocalConfig.getInt('ki', 0)));
rec('s8_shared_surface', 'kl=' + String(LocalConfig.getLong('kl', 0)));
rec('s8_shared_surface', 'contains=' + String(LocalConfig.contains('k')));
LocalConfig.remove('k');
rec('s8_shared_surface', 'containsAfter=' + String(LocalConfig.contains('k')));
rec('s8_shared_surface', 'kAfter=' + String(LocalConfig.getString('k', 'd')));
flush();

const target = join(REPO, 'out', 'case', 'help-h3-localconfig', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: Object[] }): number => n + s.pages.length, 0), target }) + '\n');