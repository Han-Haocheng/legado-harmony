// cases/domain-b1/src/scenarios.ts —— stages[1]：8 场景重放（domain 批 1 的 8 个薄壳文件）。
// 驱动逻辑与 cases/domain-b1/harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 原样复制，只改 import 后缀与接口类型导入）。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const USE_DIR = join(TREE, 'entry/src/main/ets/domain/usecase');
const GATEWAY_DIR = join(TREE, 'entry/src/main/ets/domain/gateway');

async function load(abs: string) {
  return import(pathToFileURL(abs).href);
}

const APP_STARTUP = await load(join(USE_DIR, 'AppStartupMaintenanceUseCase.ts'));
const BACKUP_RESTORE = await load(join(USE_DIR, 'BackupRestoreUseCase.ts'));
const BOOK_SOURCE_CHECK = await load(join(USE_DIR, 'BookSourceCheckUseCases.ts'));
const REMOVE_GROUP = await load(join(USE_DIR, 'RemoveBookGroupAssignmentUseCase.ts'));
const SAVE_SEARCH = await load(join(USE_DIR, 'SaveSearchBooksUseCase.ts'));
const SHRINK = await load(join(USE_DIR, 'ShrinkDatabaseUseCase.ts'));
const UPDATE_GROUP = await load(join(USE_DIR, 'UpdateBooksGroupUseCase.ts'));
const OTHER_CONFIG = await load(join(GATEWAY_DIR, 'OtherConfigAuxiliaryGateways.ts'));

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function rec(scenario: string, row: string): void {
  let box = scenarios.find((s) => s.scenario === scenario);
  if (box === undefined) {
    box = { scenario, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: row });
}

function logOf(log: string[]): string {
  return log.join(' ; ');
}

class Gate {
  private openFn: () => void = (): void => {};
  readonly promise: Promise<void>;
  constructor() {
    this.promise = new Promise<void>((resolveGate) => {
      this.openFn = resolveGate;
    });
  }
  open(): void {
    this.openFn();
  }
}

class FakeAppStartup {
  log: string[] = [];
  gate: Gate | null = null;
  boom: string | null = null;
  async deleteNotShelfBooks(): Promise<void> {
    this.log.push('AppStartupGateway.deleteNotShelfBooks()');
    if (this.gate !== null) await this.gate.promise;
    if (this.boom !== null) throw new Error(this.boom);
  }
}

class FakeBackup {
  log: string[] = [];
  gate: Gate | null = null;
  backupBoom: string | null = null;
  restoreBoom: string | null = null;
  async backup(path: string | null, mode: string): Promise<void> {
    this.log.push('BackupRestoreGateway.backup(path=' + (path === null ? 'null' : path) + ',mode=' + mode + ')');
    if (this.gate !== null) await this.gate.promise;
    if (this.backupBoom !== null) throw new Error(this.backupBoom);
  }
  async restoreLocal(uri: string): Promise<void> {
    this.log.push('BackupRestoreGateway.restoreLocal(uri=' + uri + ')');
    if (this.restoreBoom !== null) throw new Error(this.restoreBoom);
  }
}

class FakeBookSourceCheck {
  log: string[] = [];
  gate: Gate | null = null;
  boom: string | null = null;
  async check(sourceIds: Set<string>, keyword: string): Promise<void> {
    const ids = Array.from(sourceIds).sort().join(',');
    this.log.push('BookSourceCheckGateway.check(ids=' + ids + ',keyword=' + keyword + ')');
    if (this.gate !== null) await this.gate.promise;
    if (this.boom !== null) throw new Error(this.boom);
  }
}

class FakeBookDomain {
  log: string[] = [];
  gate: Gate | null = null;
  assignments: { bookUrl: string; group: number }[] = [];
  getBoom: string | null = null;
  updateBoom: string | null = null;
  removeBoom: string | null = null;
  lastUpdate: { bookUrl: string; group: number }[] | null = null;
  async getBookGroupAssignments(bookUrls: string[]): Promise<{ bookUrl: string; group: number }[]> {
    this.log.push('BookDomainRepository.getBookGroupAssignments(bookUrls=' + bookUrls.slice().sort().join(',') + ')');
    if (this.gate !== null) await this.gate.promise;
    if (this.getBoom !== null) throw new Error(this.getBoom);
    return this.assignments;
  }
  async updateBookGroups(assignments: { bookUrl: string; group: number }[]): Promise<void> {
    this.log.push('BookDomainRepository.updateBookGroups(assignments=' + assignments.map((a) => a.bookUrl + ':' + a.group).join(',') + ')');
    this.lastUpdate = assignments;
    if (this.updateBoom !== null) throw new Error(this.updateBoom);
  }
  async removeGroupFromBooks(groupId: number): Promise<void> {
    this.log.push('BookDomainRepository.removeGroupFromBooks(groupId=' + groupId + ')');
    if (this.gate !== null) await this.gate.promise;
    if (this.removeBoom !== null) throw new Error(this.removeBoom);
  }
}

class FakeSearchRepository {
  log: string[] = [];
  gate: Gate | null = null;
  boom: string | null = null;
  lastBooks: { bookUrl: string; name?: string }[] | null = null;
  async saveSearchBooks(books: { bookUrl: string; name?: string }[]): Promise<void> {
    this.lastBooks = books;
    this.log.push('SearchRepository.saveSearchBooks(books=' + books.map((b) => b.bookUrl).join(',') + ')');
    if (this.gate !== null) await this.gate.promise;
    if (this.boom !== null) throw new Error(this.boom);
  }
}

class FakeDatabaseMaintenance {
  log: string[] = [];
  boom: string | null = null;
  async shrink(): Promise<void> {
    this.log.push('DatabaseMaintenanceGateway.shrink()');
    if (this.boom !== null) throw new Error(this.boom);
  }
}

function interfaceMethods(source: string, name: string): string[] {
  const start = source.indexOf('export interface ' + name + ' {');
  if (start < 0) return [];
  const open = source.indexOf('{', start);
  const end = source.indexOf('\n}', open);
  const body = source.slice(open + 1, end);
  const names: string[] = [];
  for (const m of body.matchAll(/^\s{2}(\w+)\(/gm)) names.push(m[1]);
  return names.sort();
}

async function captureError(block: () => Promise<unknown>): Promise<string> {
  try {
    await block();
  } catch (e) {
    return (e as Error).message;
  }
  return 'none';
}

async function main(): Promise<void> {
  // s01 AppStartupMaintenanceUseCase
  {
    const gate = new Gate();
    const fake = new FakeAppStartup();
    fake.gate = gate;
    const useCase = new APP_STARTUP.AppStartupMaintenanceUseCase(fake);
    let done = false;
    const pending = useCase.deleteNotShelfBooks().then(() => { done = true; });
    rec('s01_app_startup_maintenance', 'call=' + logOf(fake.log));
    rec('s01_app_startup_maintenance', 'count=' + fake.log.length);
    rec('s01_app_startup_maintenance', 'awaitBeforeOpen=' + done);
    gate.open();
    await pending;
    rec('s01_app_startup_maintenance', 'awaitAfterOpen=' + done);
    const errFake = new FakeAppStartup();
    errFake.boom = 'startup-boom';
    const err = await captureError(() => new APP_STARTUP.AppStartupMaintenanceUseCase(errFake).deleteNotShelfBooks());
    rec('s01_app_startup_maintenance', 'error=' + err);
  }

  // s02 BackupRestoreUseCase
  {
    const gate = new Gate();
    const gateFake = new FakeBackup();
    gateFake.gate = gate;
    let done = false;
    const pending = new BACKUP_RESTORE.BackupRestoreUseCase(gateFake).backup('download/x.zip', 'local')
      .then(() => { done = true; });
    rec('s02_backup_restore', 'awaitBeforeOpen=' + done);
    gate.open();
    await pending;
    rec('s02_backup_restore', 'awaitAfterOpen=' + done);
    rec('s02_backup_restore', 'gateCall=' + logOf(gateFake.log));
    const fake = new FakeBackup();
    const useCase = new BACKUP_RESTORE.BackupRestoreUseCase(fake);
    await useCase.backup(null, 'webdav');
    await useCase.restoreLocal('file://docs/restore.zip');
    rec('s02_backup_restore', 'calls=' + logOf(fake.log));
    rec('s02_backup_restore', 'count=' + fake.log.length);
    const backupErrFake = new FakeBackup();
    backupErrFake.backupBoom = 'backup-boom';
    rec('s02_backup_restore', 'backupError=' + await captureError(() => new BACKUP_RESTORE.BackupRestoreUseCase(backupErrFake).backup(null, 'both')));
    const restoreErrFake = new FakeBackup();
    restoreErrFake.restoreBoom = 'restore-boom';
    rec('s02_backup_restore', 'restoreError=' + await captureError(() => new BACKUP_RESTORE.BackupRestoreUseCase(restoreErrFake).restoreLocal('file://x')));
  }

  // s03 StartBookSourceCheckUseCase
  {
    const gate = new Gate();
    const gateFake = new FakeBookSourceCheck();
    gateFake.gate = gate;
    let done = false;
    const pending = new BOOK_SOURCE_CHECK.StartBookSourceCheckUseCase(gateFake)
      .invoke(new Set(['s3', 's1', 's2']), '修仙').then(() => { done = true; });
    rec('s03_book_source_check', 'call=' + logOf(gateFake.log));
    rec('s03_book_source_check', 'count=' + gateFake.log.length);
    rec('s03_book_source_check', 'awaitBeforeOpen=' + done);
    gate.open();
    await pending;
    rec('s03_book_source_check', 'awaitAfterOpen=' + done);
    const emptyFake = new FakeBookSourceCheck();
    await new BOOK_SOURCE_CHECK.StartBookSourceCheckUseCase(emptyFake).invoke(new Set(), '');
    rec('s03_book_source_check', 'emptyCall=' + logOf(emptyFake.log));
    const errFake = new FakeBookSourceCheck();
    errFake.boom = 'check-boom';
    rec('s03_book_source_check', 'error=' + await captureError(() => new BOOK_SOURCE_CHECK.StartBookSourceCheckUseCase(errFake).invoke(new Set(['x']), 'k')));
  }

  // s04 RemoveBookGroupAssignmentUseCase
  {
    const gate = new Gate();
    const gateFake = new FakeBookDomain();
    gateFake.gate = gate;
    let done = false;
    const pending = new REMOVE_GROUP.RemoveBookGroupAssignmentUseCase(gateFake).execute(5).then(() => { done = true; });
    rec('s04_remove_book_group_assignment', 'call=' + logOf(gateFake.log));
    rec('s04_remove_book_group_assignment', 'count=' + gateFake.log.length);
    rec('s04_remove_book_group_assignment', 'awaitBeforeOpen=' + done);
    gate.open();
    await pending;
    rec('s04_remove_book_group_assignment', 'awaitAfterOpen=' + done);
    const errFake = new FakeBookDomain();
    errFake.removeBoom = 'remove-boom';
    rec('s04_remove_book_group_assignment', 'error=' + await captureError(() => new REMOVE_GROUP.RemoveBookGroupAssignmentUseCase(errFake).execute(0)));
    rec('s04_remove_book_group_assignment', 'errorCall=' + logOf(errFake.log));
  }

  // s05 SaveSearchBooksUseCase
  {
    const gate = new Gate();
    const gateFake = new FakeSearchRepository();
    gateFake.gate = gate;
    let done = false;
    const pending = new SAVE_SEARCH.SaveSearchBooksUseCase(gateFake)
      .save({ bookUrl: 'u1', name: '书一' }).then(() => { done = true; });
    rec('s05_save_search_books', 'oneCall=' + logOf(gateFake.log));
    rec('s05_save_search_books', 'awaitBeforeOpen=' + done);
    gate.open();
    await pending;
    rec('s05_save_search_books', 'awaitAfterOpen=' + done);
    const fake = new FakeSearchRepository();
    const useCase = new SAVE_SEARCH.SaveSearchBooksUseCase(fake);
    const bookList = [{ bookUrl: 'u2', name: '书二' }, { bookUrl: 'u3', name: '书三' }];
    await useCase.saveMany(bookList);
    rec('s05_save_search_books', 'listSameReference=' + (fake.lastBooks === bookList));
    await useCase.saveMany([]);
    rec('s05_save_search_books', 'listCalls=' + logOf(fake.log));
    rec('s05_save_search_books', 'listCount=' + fake.log.length);
    const errFake = new FakeSearchRepository();
    errFake.boom = 'save-boom';
    rec('s05_save_search_books', 'error=' + await captureError(() => new SAVE_SEARCH.SaveSearchBooksUseCase(errFake).save({ bookUrl: 'u9' })));
  }

  // s06 ShrinkDatabaseUseCase（上游 execute 为同步 fun；本端 gateway 统一 Promise，只比调用路由与异常透出）
  {
    const fake = new FakeDatabaseMaintenance();
    await new SHRINK.ShrinkDatabaseUseCase(fake).execute();
    rec('s06_shrink_database', 'call=' + logOf(fake.log));
    rec('s06_shrink_database', 'count=' + fake.log.length);
    const errFake = new FakeDatabaseMaintenance();
    errFake.boom = 'shrink-boom';
    rec('s06_shrink_database', 'error=' + await captureError(() => new SHRINK.ShrinkDatabaseUseCase(errFake).execute()));
  }

  // s07 UpdateBooksGroupUseCase
  {
    const repoA = new FakeBookDomain();
    repoA.assignments = [
      { bookUrl: 'u1', group: 1 },
      { bookUrl: 'u2', group: 7 },
      { bookUrl: 'u3', group: 3 },
    ];
    await new UPDATE_GROUP.UpdateBooksGroupUseCase(repoA).replaceGroup(new Set(['u1', 'u2', 'u3']), 7);
    rec('s07_update_books_group', 'replace.calls=' + logOf(repoA.log));
    const seen: number[] = [];
    const repoB = new FakeBookDomain();
    repoB.assignments = [{ bookUrl: 'u1', group: 1 }, { bookUrl: 'u2', group: 2 }];
    await new UPDATE_GROUP.UpdateBooksGroupUseCase(repoB).updateGroups(new Set(['u1', 'u2']), (g: number): number => {
      seen.push(g);
      return g + 10;
    });
    rec('s07_update_books_group', 'update.inputs=' + seen.join(','));
    rec('s07_update_books_group', 'update.calls=' + logOf(repoB.log));
    let transformCalled = false;
    const repoC = new FakeBookDomain();
    repoC.assignments = [{ bookUrl: 'u1', group: 1 }];
    await new UPDATE_GROUP.UpdateBooksGroupUseCase(repoC).updateGroups(new Set(), (g: number): number => {
      transformCalled = true;
      return g + 1;
    });
    rec('s07_update_books_group', 'empty.calls=' + (repoC.log.length === 0 ? 'none' : logOf(repoC.log)));
    rec('s07_update_books_group', 'empty.transformCalled=' + transformCalled);
    const repoD = new FakeBookDomain();
    repoD.assignments = [{ bookUrl: 'u1', group: 5 }];
    await new UPDATE_GROUP.UpdateBooksGroupUseCase(repoD).updateGroups(new Set(['u1']), (g: number): number => g);
    rec('s07_update_books_group', 'nochange.calls=' + logOf(repoD.log));
    const gate = new Gate();
    const repoE = new FakeBookDomain();
    repoE.gate = gate;
    repoE.assignments = [{ bookUrl: 'u1', group: 1 }];
    let done = false;
    const pending = new UPDATE_GROUP.UpdateBooksGroupUseCase(repoE).replaceGroup(new Set(['u1']), 9)
      .then(() => { done = true; });
    rec('s07_update_books_group', 'awaitBeforeOpen=' + done);
    gate.open();
    await pending;
    rec('s07_update_books_group', 'awaitAfterOpen=' + done);
    const getErrRepo = new FakeBookDomain();
    getErrRepo.getBoom = 'get-boom';
    rec('s07_update_books_group', 'getError=' + await captureError(() => new UPDATE_GROUP.UpdateBooksGroupUseCase(getErrRepo).updateGroups(new Set(['u1']), (g: number): number => g + 1)));
    const updErrRepo = new FakeBookDomain();
    updErrRepo.assignments = [{ bookUrl: 'u1', group: 1 }];
    updErrRepo.updateBoom = 'update-boom';
    rec('s07_update_books_group', 'updateError=' + await captureError(() => new UPDATE_GROUP.UpdateBooksGroupUseCase(updErrRepo).replaceGroup(new Set(['u1']), 3)));
  }

  // s08 OtherConfigAuxiliaryGateways（DirectLinkRule 默认值 + 三个接口的方法名）
  {
    const DirectLinkRule = OTHER_CONFIG.DirectLinkRule;
    const rule = new DirectLinkRule('u', 'd', 's');
    rec('s08_other_config_auxiliary', 'defaultRule=uploadUrl:' + rule.uploadUrl + ',downloadUrlRule:' + rule.downloadUrlRule + ',summary:' + rule.summary + ',compress:' + rule.compress);
    const explicit = new DirectLinkRule('u2', 'd2', 's2', true);
    rec('s08_other_config_auxiliary', 'explicitRule=uploadUrl:' + explicit.uploadUrl + ',downloadUrlRule:' + explicit.downloadUrlRule + ',summary:' + explicit.summary + ',compress:' + explicit.compress);
    const source = readFileSync(join(GATEWAY_DIR, 'OtherConfigAuxiliaryGateways.ts'), 'utf8');
    rec('s08_other_config_auxiliary', 'DirectLinkSettingsGateway.methods=' + interfaceMethods(source, 'DirectLinkSettingsGateway').join(','));
    rec('s08_other_config_auxiliary', 'LocalPasswordGateway.methods=' + interfaceMethods(source, 'LocalPasswordGateway').join(','));
    rec('s08_other_config_auxiliary', 'OtherConfigSystemGateway.methods=' + interfaceMethods(source, 'OtherConfigSystemGateway').join(','));
  }

  const target = join(REPO, 'out', 'case', 'domain-b1', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
    target,
  }) + '\n');
}

await main();
