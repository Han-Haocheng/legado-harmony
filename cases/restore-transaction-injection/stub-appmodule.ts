/**
 * cases/restore-transaction-injection/stub-appmodule.ts —— di/AppModule.ets 的替身：内存表 + 可注入故障。
 *
 * 表名对齐产品 RDB 表（books / book_groups 为判据两表，其余为占位）。Restore.applyStep 引用到的
 * 每个 DAO 成员都给出；不在本 case 路径上的成员 throw——case 与产品漂移后会响亮失败而不是假绿。
 * 故障位 fault.bookGroupsInsertThrowFor：bookGroups.insert 遇到该 groupName 即抛错
 * （#29 判据注入点 = bookGroup.json 步中途，deleteEverything 之后第 2 个分组写入）。
 */
export type Row = Record<string, unknown>;

export class Table {
  readonly name: string;
  rows: Row[] = [];
  constructor(name: string) {
    this.name = name;
  }
  insert(row: Row): void {
    this.rows.push({ ...row });
  }
  deleteAll(): void {
    this.rows.length = 0;
  }
}

export const store = {
  books: new Table('books'),
  bookmarks: new Table('bookmarks'),
  book_markings: new Table('book_markings'),
  book_groups: new Table('book_groups'),
  book_sources: new Table('book_sources'),
  rss_sources: new Table('rss_sources'),
  replace_rules: new Table('replace_rules'),
  txt_toc_rules: new Table('txt_toc_rules'),
};

/** DAO 调用序列（方法:键），证明「失败发生在哪一步之后」 */
export const daoCalls: string[] = [];

/** 故障注入位：null = 不注入；设为分组名后，该分组的 insert 抛错 */
export const fault = { bookGroupsInsertThrowFor: null as string | null };

const offPath = (what: string): never => {
  throw new Error('stub-appmodule: ' + what + ' 不在本 case 重放路径（被触达即视为 case 与产品漂移）');
};

export const AppModule = {
  books: {
    insert(book: Row): Promise<void> {
      daoCalls.push('books.insert:' + String(book['bookUrl']));
      store.books.insert(book);
      return Promise.resolve();
    },
  },
  bookmarks: {
    insert(bm: Row): Promise<void> {
      daoCalls.push('bookmarks.insert:' + String(bm['time']));
      store.bookmarks.insert(bm);
      return Promise.resolve();
    },
  },
  markings: {
    insert(marking: Row): Promise<void> {
      daoCalls.push('markings.insert:' + String(marking['id'] ?? marking['time'] ?? ''));
      store.book_markings.insert(marking);
      return Promise.resolve();
    },
  },
  bookGroups: {
    deleteEverything(): Promise<void> {
      daoCalls.push('bookGroups.deleteEverything');
      store.book_groups.deleteAll();
      return Promise.resolve();
    },
    insert(group: Row): Promise<void> {
      const name = String(group['groupName']);
      if (fault.bookGroupsInsertThrowFor !== null && name === fault.bookGroupsInsertThrowFor) {
        daoCalls.push('bookGroups.insert:' + name + ' -> THROW');
        throw new Error('注入故障：bookGroup.json 第 2 个分组（' + name + '）写入失败（#29 判据注入）');
      }
      daoCalls.push('bookGroups.insert:' + name);
      store.book_groups.insert(group);
      return Promise.resolve();
    },
  },
  bookSources: {
    insert(): Promise<void> {
      return offPath('bookSources.insert');
    },
  },
  rssSources: {
    insertSources(): Promise<void> {
      return offPath('rssSources.insertSources');
    },
  },
  replaceRules: {
    deleteAll(): Promise<void> {
      return offPath('replaceRules.deleteAll');
    },
    insert(): Promise<void> {
      return offPath('replaceRules.insert');
    },
  },
  txtTocRules: {
    deleteAll(): Promise<void> {
      return offPath('txtTocRules.deleteAll');
    },
    insert(): Promise<void> {
      return offPath('txtTocRules.insert');
    },
  },
  settings: {
    saveReadConfig(): Promise<void> {
      return offPath('settings.saveReadConfig');
    },
  },
};
