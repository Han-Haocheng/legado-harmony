#!/usr/bin/env node
/**
 * 上游（Room camelCase）DAO @Query SQL → 本端（1.0 snake_case）SQL 改写器。
 *
 * 输入：上游 DAO 的 Kotlin @Query 字符串；输出：可直接写进本端 SQL 常量的字符串。
 * 映射真源：legacy-column-core.mjs 的推导结果（与 LegacyColumnMap.ets 同源）。
 *
 * 两状态模型（关键约束）：
 *  - 单引号字面量内：原样输出，任何列名都不替换；
 *  - 普通状态：只替换映射表里登记过的上游列名，并跳过 SQL 关键字、别名（AS xxx）、
 *    表位置标识符（表名走表名映射，见 LEGACY_TABLE_NAME_MAP）。
 *
 * 为什么不是「只替换紧跟 FROM/WHERE/... 的标识符」：那套写法覆盖不到
 * INSERT INTO chapters (index, title) VALUES (...) 的插入列清单（本任务明确要求替换），
 * 也覆盖不到 select 列表 / 更新列表里的普通列。这里按「标识符位置」判定，等价覆盖了
 * FROM/JOIN/UPDATE/INTO/WHERE/AND/OR/SELECT/SET 之后的全部位置，同时把字符串字面量、
 * 注释、问号与 :bind 命名参数排除在外。
 *
 * 多表时的歧义处理：
 *  - 列名带限定符（b.bookUrl）时按别名/表名定位到具体历史表，用该表的映射；
 *  - 不带限定符时只在「该列所在的括号层级」里找候选表（子查询里的表不参与外层判定），
 *    本层找不到再逐层向外（相关子查询）；
 *  - 同层两张历史表对同一列名给出不同映射（JOIN 里的 order）时直接报错，绝不猜。
 *
 * 已知限制：只跳过 AS 后面的别名定义，不对别名引用做登记——若某条 SQL 把列改名前的名字
 * 当别名定义、再在别处按名引用，那一处需要人工确认（当前上游 DAO 里没有这种写法）。
 *
 * 用法：
 *   node harmony/scripts/data/rewrite-dao-sql.mjs --selftest
 *   node harmony/scripts/data/rewrite-dao-sql.mjs "SELECT bookUrl FROM books"
 *   node harmony/scripts/data/rewrite-dao-sql.mjs --file <sql 文件>
 *   node harmony/scripts/data/rewrite-dao-sql.mjs < in.sql
 *   node harmony/scripts/data/rewrite-dao-sql.mjs --verbose "..."   # 命中明细打到 stderr
 *
 * 退出码：0 = 成功；1 = 自测失败 / 列名歧义 / 用法或读文件错误。
 */
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

import { derive, unquoteIdentifier } from './legacy-column-core.mjs';

/** 反引号：SQL 引用符，源码里不直接出现，避免本文件被模板字面量切碎。 */
const BT = String.fromCharCode(96);

/**
 * 不许当作列名替换的结构性关键字。刻意不含 group / order / index / end / start：
 * 它们既是 SQL 关键字又是历史表列名（books.order、chapters.index/start/end），
 * 由位置和上下文规则单独判定，见 rewriteSql。
 */
const BLOCKING_KEYWORDS = new Set([
  'select', 'from', 'where', 'and', 'or', 'not', 'in', 'is', 'null', 'like', 'glob', 'regexp',
  'exists', 'between', 'case', 'when', 'then', 'else', 'by', 'asc', 'desc', 'limit', 'offset',
  'having', 'join', 'inner', 'outer', 'left', 'right', 'cross', 'natural', 'on', 'using', 'as',
  'distinct', 'all', 'union', 'intersect', 'except', 'insert', 'into', 'values', 'update', 'set',
  'delete', 'create', 'drop', 'alter', 'table', 'view', 'trigger', 'primary', 'key', 'foreign',
  'references', 'constraint', 'unique', 'check', 'default', 'collate', 'escape', 'cast', 'true',
  'false', 'if', 'with', 'returning', 'window', 'over', 'partition', 'conflict', 'do', 'nothing',
  'last', 'inserted', 'indexed', 'without', 'notnull', 'abort', 'fail', 'ignore', 'rollback',
]);

/** 出现在 FROM 之后会结束表清单的子句关键字。 */
const FROM_TERMINATORS = new Set([
  'where', 'group', 'order', 'having', 'limit', 'offset', 'union', 'set', 'values', 'on', 'using',
  'window', 'returning',
]);

const IDENT_START = /[A-Za-z_]/;
const IDENT_PART = /[A-Za-z0-9_]/;

/**
 * 词法切分。字符串字面量、注释、问号与 :bind 参数都是独立 token，
 * 改写只动 word / qident，所以字面量内天然不会被改。
 */
export function tokenize(sql) {
  const tokens = [];
  let i = 0;
  while (i < sql.length) {
    const ch = sql[i];
    if (/\s/.test(ch)) {
      let j = i + 1;
      while (j < sql.length && /\s/.test(sql[j])) j++;
      tokens.push({ kind: 'space', value: sql.slice(i, j) });
      i = j;
      continue;
    }
    if (ch === '-' && sql[i + 1] === '-') {
      let j = i + 2;
      while (j < sql.length && sql[j] !== '\n') j++;
      tokens.push({ kind: 'comment', value: sql.slice(i, j) });
      i = j;
      continue;
    }
    if (ch === '/' && sql[i + 1] === '*') {
      const close = sql.indexOf('*/', i + 2);
      const end = close < 0 ? sql.length : close + 2;
      tokens.push({ kind: 'comment', value: sql.slice(i, end) });
      i = end;
      continue;
    }
    // 单引号字符串字面量：'' 表示一个字面引号
    if (ch === "'") {
      let j = i + 1;
      while (j < sql.length) {
        if (sql[j] === "'") {
          if (sql[j + 1] === "'") {
            j += 2;
          } else {
            j++;
            break;
          }
        } else {
          j++;
        }
      }
      tokens.push({ kind: 'string', value: sql.slice(i, j) });
      i = j;
      continue;
    }
    // 引用标识符：反引号 / 双引号 / 方括号
    if (ch === BT || ch === '"' || ch === '[') {
      const closer = ch === '[' ? ']' : ch;
      let j = i + 1;
      while (j < sql.length) {
        if (sql[j] === closer) {
          if (sql[j + 1] === closer) {
            j += 2;
          } else {
            j++;
            break;
          }
        } else {
          j++;
        }
      }
      tokens.push({ kind: 'qident', value: sql.slice(i, j) });
      i = j;
      continue;
    }
    // 命名绑定参数 :name / @name：列名不得改写，否则与 Kotlin 形参对不上
    if ((ch === ':' || ch === '@') && IDENT_START.test(sql[i + 1] ?? '')) {
      let j = i + 2;
      while (j < sql.length && IDENT_PART.test(sql[j])) j++;
      tokens.push({ kind: 'param', value: sql.slice(i, j) });
      i = j;
      continue;
    }
    if (IDENT_START.test(ch)) {
      let j = i + 1;
      while (j < sql.length && IDENT_PART.test(sql[j])) j++;
      tokens.push({ kind: 'word', value: sql.slice(i, j) });
      i = j;
      continue;
    }
    if (/[0-9]/.test(ch)) {
      let j = i + 1;
      while (j < sql.length && /[0-9a-fA-FxX.]/.test(sql[j])) j++;
      tokens.push({ kind: 'number', value: sql.slice(i, j) });
      i = j;
      continue;
    }
    tokens.push({ kind: 'punct', value: ch });
    i++;
  }
  return tokens;
}

function isWord(token, lower) {
  return token !== undefined && token.kind === 'word' && token.value.toLowerCase() === lower;
}

function isAliasCandidate(token) {
  if (token === undefined) return false;
  if (token.kind !== 'word' && token.kind !== 'qident') return false;
  if (token.kind === 'qident') return true;
  const lower = token.value.toLowerCase();
  return !BLOCKING_KEYWORDS.has(lower) && !FROM_TERMINATORS.has(lower);
}

/** 结构扫描：表位置 token、被引用的表名、表别名（用于带限定符的列名定表）。 */
function scanStructure(tokens) {
  const significant = [];
  for (let index = 0; index < tokens.length; index++) {
    const kind = tokens[index].kind;
    if (kind === 'space' || kind === 'comment') continue;
    significant.push(index);
  }

  const tablePositions = new Set();
  const tables = [];
  const tableScopes = [];
  const aliases = new Map();
  const parenStack = [];
  const depthOf = new Array(tokens.length).fill(0);
  let expectTable = false;
  let fromActive = false;
  let lastTableAt = -1;

  for (let position = 0; position < significant.length; position++) {
    const tokenIndex = significant[position];
    depthOf[tokenIndex] = parenStack.length;
    const token = tokens[tokenIndex];
    const previous = position > 0 ? tokens[significant[position - 1]] : undefined;

    if (token.kind === 'punct' && token.value === '(') {
      depthOf[tokenIndex] = parenStack.length;
      let kind = 'group';
      if (expectTable) {
        kind = 'subquery';
      } else if (position - 1 === lastTableAt) {
        kind = 'insertcols';
      } else if (previous !== undefined && previous.kind === 'word' &&
        !BLOCKING_KEYWORDS.has(previous.value.toLowerCase())) {
        kind = 'call';
      }
      parenStack.push(kind);
      expectTable = false;
      continue;
    }
    if (token.kind === 'punct' && token.value === ')') {
      parenStack.pop();
      expectTable = false;
      continue;
    }
    if (token.kind === 'punct' && token.value === ',') {
      const top = parenStack[parenStack.length - 1];
      if (fromActive && top !== 'insertcols' && top !== 'call') expectTable = true;
      continue;
    }
    if (token.kind !== 'word' && token.kind !== 'qident') continue;

    const name = unquoteIdentifier(token.value);
    const lower = name.toLowerCase();

    if (expectTable) {
      tablePositions.add(tokenIndex);
      tables.push(name);
      tableScopes.push({ name, depth: parenStack.length });
      lastTableAt = position;
      expectTable = false;
      // 别名：t alias / t AS alias
      const next = position + 1 < significant.length ? tokens[significant[position + 1]] : undefined;
      if (isWord(next, 'as')) {
        const aliasToken = position + 2 < significant.length ? tokens[significant[position + 2]] : undefined;
        if (isAliasCandidate(aliasToken)) aliases.set(unquoteIdentifier(aliasToken.value).toLowerCase(), name);
      } else if (isAliasCandidate(next)) {
        aliases.set(unquoteIdentifier(next.value).toLowerCase(), name);
      }
      continue;
    }
    if (token.kind !== 'word') continue;

    if (lower === 'from' || lower === 'join') {
      fromActive = true;
      expectTable = true;
      continue;
    }
    if (lower === 'into' || lower === 'update') {
      fromActive = false;
      expectTable = true;
      continue;
    }
    if (FROM_TERMINATORS.has(lower)) {
      fromActive = false;
      expectTable = false;
      continue;
    }
    if (lower === 'select' || lower === 'delete' || lower === 'insert' || lower === 'replace' ||
      lower === 'with') {
      fromActive = false;
      expectTable = false;
    }
  }

  return { significant, tablePositions, tableScopes, depthOf, aliases };
}

/**
 * 作用域（按括号层级组织）：
 *  - legacyByDepth：层级 → (历史表上游名 → 该表映射)。列名解析只在「自己所在的层级」里找候选，
 *    这样外层 books 的 order 列不会被内层子查询里的 book_groups 误判成歧义；
 *  - byTable：历史表上游名 → 该表映射（给带限定符的 b.col 用）；
 *  - aliases：表别名 → 上游表名。
 */
function buildScope(tableScopes, aliases, derived) {
  const byDepth = new Map();
  const byTable = new Map();
  const legacyNames = new Set();
  const legacyTables = [];

  for (const record of tableScopes) {
    const localTable = derived.tableNameMap.get(record.name);
    if (localTable === undefined) continue;
    if (!byDepth.has(record.depth)) byDepth.set(record.depth, new Map());
    const perDepth = byDepth.get(record.depth);
    if (perDepth.has(record.name)) continue;
    const mapping = derived.columnMap.get(localTable) ?? new Map();
    perDepth.set(record.name, mapping);
    if (!byTable.has(record.name)) byTable.set(record.name, mapping);
    if (!legacyNames.has(record.name)) {
      legacyNames.add(record.name);
      legacyTables.push({ upstream: record.name, local: localTable });
    }
  }

  return { byDepth, byTable, aliases, legacyTables };
}

function requote(raw, inner) {
  const first = raw[0];
  if (first === BT) return BT + inner + BT;
  if (first === '"') return '"' + inner + '"';
  if (first === '[') return '[' + inner + ']';
  return inner;
}

/**
 * 改写核心：两状态（字面量 / 普通）词法级替换。
 * @returns {{sql: string, changes: Array<Object>, ambiguous: Array<Object>, legacyTables: Array<Object>}}
 */
export function rewriteSql(sql, derived) {
  const resolved = derived ?? derive();
  const tokens = tokenize(sql);
  const { significant, tablePositions, tableScopes, depthOf, aliases } = scanStructure(tokens);
  const scope = buildScope(tableScopes, aliases, resolved);

  const significantPosition = new Map();
  for (let position = 0; position < significant.length; position++) {
    significantPosition.set(significant[position], position);
  }
  const tokenAt = (position) => tokens[significant[position]];
  const previousOf = (position) => (position > 0 ? tokenAt(position - 1) : undefined);
  const nextOf = (position) => (position + 1 < significant.length ? tokenAt(position + 1) : undefined);

  /** 限定符（a.col 里的 a）→ 对应的表名（上游名）；无法判定时返回 null。 */
  const qualifierOf = (position) => {
    const previous = previousOf(position);
    if (previous === undefined || previous.kind !== 'punct' || previous.value !== '.') return null;
    const qualifierToken = previousOf(position - 1);
    if (qualifierToken === undefined) return null;
    if (qualifierToken.kind !== 'word' && qualifierToken.kind !== 'qident') return null;
    const qualifier = unquoteIdentifier(qualifierToken.value).toLowerCase();
    if (scope.aliases.has(qualifier)) return scope.aliases.get(qualifier);
    if (scope.byTable.has(qualifier)) return qualifier;
    return null;
  };

  /**
   * 按层级解析列名：先在本层找候选（能映射该列的历史表），找到就定案；
   * 本层没有则逐层向外找（相关子查询）；同层候选映射不一致 → 歧义。
   */
  const resolveAtDepth = (depth, name) => {
    const depths = [...scope.byDepth.keys()].filter((level) => level <= depth).sort((a, b) => b - a);
    for (const level of depths) {
      const hits = [];
      for (const [tableName, mapping] of scope.byDepth.get(level)) {
        const mapped = mapping.get(name);
        if (mapped !== undefined) hits.push({ tableName, local: mapped });
      }
      if (hits.length === 0) continue;
      const locals = [...new Set(hits.map((hit) => hit.local))];
      if (locals.length > 1) {
        return { ambiguous: true, tables: hits.map((hit) => hit.tableName), locals };
      }
      return { local: hits[0].local };
    }
    return {};
  };

  const counts = new Map();
  const bump = (from, to) => {
    if (!counts.has(from)) counts.set(from, new Map());
    const inner = counts.get(from);
    inner.set(to, (inner.get(to) ?? 0) + 1);
  };

  const ambiguousHits = [];
  const output = [];
  let caseDepth = 0;

  for (let index = 0; index < tokens.length; index++) {
    const token = tokens[index];
    const position = significantPosition.get(index);
    if (position === undefined) {
      output.push(token.value);
      continue;
    }

    // 表位置：走表名映射（txtTocRules → txt_toc_rules），不是列改名
    if (tablePositions.has(index)) {
      const name = unquoteIdentifier(token.value);
      const mappedTable = resolved.tableNameMap.get(name);
      if (mappedTable !== undefined && mappedTable !== name) {
        output.push(requote(token.value, mappedTable));
        bump(name, mappedTable);
      } else {
        output.push(token.value);
      }
      continue;
    }

    if (token.kind !== 'word' && token.kind !== 'qident') {
      output.push(token.value);
      continue;
    }

    const name = unquoteIdentifier(token.value);
    const lower = name.toLowerCase();
    const previous = previousOf(position);
    const previousLower =
      previous !== undefined && previous.kind === 'word' ? previous.value.toLowerCase() : null;

    if (token.kind === 'word') {
      if (lower === 'case') {
        caseDepth++;
        output.push(token.value);
        continue;
      }
      // CASE ... END 里的 END 是关键字，不是 chapters.end 列
      if (lower === 'end' && caseDepth > 0) {
        caseDepth--;
        output.push(token.value);
        continue;
      }
      if (BLOCKING_KEYWORDS.has(lower)) {
        output.push(token.value);
        continue;
      }
      // GROUP BY / ORDER BY 里的 group / order 是关键字
      if ((lower === 'group' || lower === 'order') && isWord(nextOf(position), 'by')) {
        output.push(token.value);
        continue;
      }
      // CREATE / DROP / UNIQUE INDEX 里的 index 是关键字
      if (lower === 'index' &&
        (previousLower === 'create' || previousLower === 'drop' || previousLower === 'unique')) {
        output.push(token.value);
        continue;
      }
    }

    // 别名定义（AS xxx）不当作列名
    if (previousLower === 'as') {
      output.push(token.value);
      continue;
    }

    const qualifierTable = qualifierOf(position);
    if (qualifierTable !== null) {
      // 带限定符：按该表的映射改；引用的是非历史表则原样保留
      const tableMapping = scope.byTable.get(qualifierTable);
      const mapped = tableMapping === undefined ? undefined : tableMapping.get(name);
      if (mapped === undefined || mapped === name) {
        output.push(token.value);
        continue;
      }
      output.push(requote(token.value, mapped));
      bump(name, mapped);
      continue;
    }

    // 不带限定符：只在「本 token 所在的括号层级」里找候选表，再由内向外兜底（相关子查询）；
    // 同层多个历史表给出不同映射才算歧义（真歧义，硬失败）。
    const resolvedColumn = resolveAtDepth(depthOf[index] ?? 0, name);
    if (resolvedColumn.ambiguous === true) {
      ambiguousHits.push({ column: name, tables: resolvedColumn.tables, locals: resolvedColumn.locals });
      output.push(token.value);
      continue;
    }
    if (resolvedColumn.local === undefined || resolvedColumn.local === name) {
      output.push(token.value);
      continue;
    }
    output.push(requote(token.value, resolvedColumn.local));
    bump(name, resolvedColumn.local);
  }

  // 歧义必须硬失败：原样留下上游列名会变成一条查不存在的列的 SQL。
  if (ambiguousHits.length > 0) {
    const detail = ambiguousHits.map((hit) => '列 ' + hit.column + ' 在 ' + hit.tables.join(' / ') +
      ' 里映射不同（' + hit.locals.join(' / ') + '），请用表别名限定后再改写').join('\n  ');
    throw new Error('列名在多个历史表里映射不同，无法机械改写：\n  ' + detail);
  }

  const changes = [];
  for (const [from, inner] of counts) {
    for (const [to, count] of inner) changes.push({ from, to, count });
  }
  return { sql: output.join(''), changes, legacyTables: scope.legacyTables };
}

// ---------------------------------------------------------------- 自测用例

const SELFTESTS = [
  {
    name: 'select 列表 + where 里的列名都替换（含反引号标识符）',
    sql: 'SELECT bookUrl, name FROM books WHERE ' + BT + 'group' + BT + ' = ?',
    expected: 'SELECT book_url, name FROM books WHERE ' + BT + 'group_id' + BT + ' = ?',
  },
  {
    name: '任务书用例：已是本端列名时再跑一遍是幂等的',
    sql: 'SELECT book_url, name FROM books WHERE group_id = ?',
    expected: 'SELECT book_url, name FROM books WHERE group_id = ?',
  },
  {
    name: '任务书用例：单引号字面量里的 book_url 不替换',
    sql: 'WHERE origin_name = ' + "'book_url'",
    expected: 'WHERE origin_name = ' + "'book_url'",
  },
  {
    name: '字面量不动，字面量外的同名列照常替换',
    sql: 'SELECT bookUrl FROM books WHERE originName = ' + "'book_url'",
    expected: 'SELECT book_url FROM books WHERE origin_name = ' + "'book_url'",
  },
  {
    name: '任务书用例：INSERT 插入列清单（已是本端列名，原样）',
    sql: 'INSERT INTO chapters (chapter_index, title) VALUES (?, ?)',
    expected: 'INSERT INTO chapters (chapter_index, title) VALUES (?, ?)',
  },
  {
    name: 'INSERT 插入列清单里的上游列名要替换',
    sql: 'INSERT INTO chapters (' + BT + 'index' + BT + ', title, ' + BT + 'start' + BT + ', ' + BT + 'end' +
      BT + ') VALUES (?, ?, ?, ?)',
    expected: 'INSERT INTO chapters (' + BT + 'chapter_index' + BT + ', title, ' + BT + 'chapter_start' + BT +
      ', ' + BT + 'chapter_end' + BT + ') VALUES (?, ?, ?, ?)',
  },
  {
    name: 'UPDATE 的 SET 列表改名，:bind 形参不动',
    sql: 'UPDATE books SET disableReadRecord = :disabled WHERE bookUrl = :bookUrl',
    expected: 'UPDATE books SET disable_read_record = :disabled WHERE book_url = :bookUrl',
  },
  {
    name: 'ORDER BY 是关键字，排序列 durChapterTime 照常替换',
    sql: 'SELECT * FROM books order by durChapterTime desc',
    expected: 'SELECT * FROM books order by dur_chapter_time desc',
  },
  {
    name: '连 order 列名一起按 order 排序（作用域 book_groups → sort_order）',
    sql: 'SELECT groupName FROM book_groups ORDER BY ' + BT + 'order' + BT + ' ASC',
    expected: 'SELECT group_name FROM book_groups ORDER BY ' + BT + 'sort_order' + BT + ' ASC',
  },
  {
    name: 'JOIN + 多表别名（books.group 与 book_groups.groupId 各自映射）',
    sql: 'SELECT b.bookUrl, g.groupName FROM books b JOIN book_groups g ON b.' + BT + 'group' + BT +
      ' = g.groupId ORDER BY g.' + BT + 'order' + BT + ' DESC',
    expected: 'SELECT b.book_url, g.group_name FROM books b JOIN book_groups g ON b.' + BT + 'group_id' + BT +
      ' = g.group_id ORDER BY g.' + BT + 'sort_order' + BT + ' DESC',
  },
  {
    name: 'CASE ... END 里的 END 是关键字，chapters.end 列照样替换',
    sql: 'SELECT ' + BT + 'end' + BT + ' - ' + BT + 'start' + BT + ' FROM chapters WHERE ' + BT + 'end' + BT +
      ' > 0 AND CASE WHEN isVip > 0 THEN 1 ELSE 0 END = 0',
    expected: 'SELECT ' + BT + 'chapter_end' + BT + ' - ' + BT + 'chapter_start' + BT + ' FROM chapters WHERE ' +
      BT + 'chapter_end' + BT + ' > 0 AND CASE WHEN is_vip > 0 THEN 1 ELSE 0 END = 0',
  },
  {
    name: '注释里的列名不替换',
    sql: 'SELECT bookUrl FROM books -- bookUrl 只是注释\nWHERE name = ?',
    expected: 'SELECT book_url FROM books -- bookUrl 只是注释\nWHERE name = ?',
  },
  {
    name: '表名例外：txtTocRules → txt_toc_rules',
    sql: 'SELECT name, chapterRule FROM txtTocRules WHERE enable = 1',
    expected: 'SELECT name, chapter_rule FROM txt_toc_rules WHERE enable = 1',
  },
  {
    name: '非历史表（上游同名表）一个都不改',
    sql: 'SELECT bookUrl, chapterIndex FROM book_marks WHERE enabled = 1',
    expected: 'SELECT bookUrl, chapterIndex FROM book_marks WHERE enabled = 1',
  },
  {
    name: 'FROM 逗号连接两张历史表（限定符定表）',
    sql: 'SELECT b.bookUrl FROM books b, book_groups g WHERE b.' + BT + 'group' + BT + ' = g.groupId',
    expected: 'SELECT b.book_url FROM books b, book_groups g WHERE b.' + BT + 'group_id' + BT + ' = g.group_id',
  },
  {
    name: '子查询 + 聚合函数（BookDao 真实写法）',
    sql: 'SELECT bookUrl FROM books WHERE ((SELECT sum(groupId) FROM book_groups where groupId > 0) & ' +
      BT + 'group' + BT + ') = 0',
    expected: 'SELECT book_url FROM books WHERE ((SELECT sum(group_id) FROM book_groups where group_id > 0) & ' +
      BT + 'group_id' + BT + ') = 0',
  },
  {
    name: '外层 books 的 order 列 + 内层 book_groups 子查询（按层级定表，不误报歧义）',
    sql: 'SELECT bookUrl, ' + BT + 'order' + BT + ' FROM books WHERE ((SELECT sum(groupId) FROM book_groups) & ' +
      BT + 'group' + BT + ') = 0 order by ' + BT + 'order' + BT + ' desc',
    expected: 'SELECT book_url, ' + BT + 'order_num' + BT + ' FROM books WHERE ((SELECT sum(group_id) FROM ' +
      'book_groups) & ' + BT + 'group_id' + BT + ') = 0 order by ' + BT + 'order_num' + BT + ' desc',
  },
  {
    name: '双引号标识符（SQLite 兼容写法）',
    sql: 'SELECT "bookUrl" FROM "books" WHERE "originName" = ' + "'book_url'",
    expected: 'SELECT "book_url" FROM "books" WHERE "origin_name" = ' + "'book_url'",
  },
  {
    name: '字面量里的双写单引号不会被当成字面量结束',
    sql: "UPDATE books SET name = 'it''s bookUrl' WHERE bookUrl = 'x'",
    expected: "UPDATE books SET name = 'it''s bookUrl' WHERE book_url = 'x'",
  },
];

/** 必须报错、不能静默改错的用例（多表同名歧义）。 */
const MUST_FAIL = [
  {
    name: 'books 与 book_groups 同时出现且 order 未加限定符 → 歧义必须报错',
    sql: 'SELECT order FROM books b, book_groups g',
    expect: '映射不同',
  },
  {
    name: '上述歧义不会被静默替换（order 未限定）',
    sql: 'SELECT * FROM books b JOIN book_groups g ON b.group = g.groupId WHERE order = 1',
    expect: '映射不同',
  },
];

function runSelfTests() {
  const derived = derive();
  let passed = 0;
  const failures = [];
  for (const test of SELFTESTS) {
    let actual = '';
    let error = null;
    try {
      actual = rewriteSql(test.sql, derived).sql;
    } catch (caught) {
      error = caught;
    }
    if (error !== null) {
      failures.push({ test, detail: '抛错：' + (error instanceof Error ? error.message : String(error)) });
      continue;
    }
    if (actual !== test.expected) {
      failures.push({
        test,
        detail: '期望 ' + JSON.stringify(test.expected) + ' 实际 ' + JSON.stringify(actual),
      });
      continue;
    }
    const again = rewriteSql(actual, derived).sql;
    if (again !== actual) {
      failures.push({ test, detail: '不幂等，二次改写得到 ' + JSON.stringify(again) });
      continue;
    }
    passed++;
  }
  for (const test of MUST_FAIL) {
    let error = null;
    let actual = '';
    try {
      actual = rewriteSql(test.sql, derived).sql;
    } catch (caught) {
      error = caught;
    }
    if (error === null) {
      failures.push({ test, detail: '本应报歧义却改成了 ' + JSON.stringify(actual) });
      continue;
    }
    if (!String(error.message).includes(test.expect)) {
      failures.push({ test, detail: '报错信息不含「' + test.expect + '」：' + error.message });
      continue;
    }
    passed++;
  }
  const total = SELFTESTS.length + MUST_FAIL.length;
  console.log('自测: ' + passed + '/' + total + ' 通过（含逐例幂等复跑、歧义必报错）');
  for (const failure of failures) {
    console.error('用例失败 [' + failure.test.name + '] ' + failure.detail);
  }
  return failures.length === 0;
}

function rewriteText(text, verbose) {
  const derived = derive();
  let result;
  try {
    result = rewriteSql(text, derived);
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    return 1;
  }
  if (result.legacyTables.length === 0) {
    console.error('提示：这条 SQL 没引用任何 1.0 历史表，按原样返回（本端同名表不需要改写）。');
  } else if (verbose) {
    console.error('历史表：' + result.legacyTables.map((table) => table.upstream + '→' + table.local).join(', '));
    if (result.changes.length === 0) {
      console.error('  没有列名需要改（已经是本端列名）');
    } else {
      for (const change of result.changes) {
        console.error('  列改名 ' + change.from + ' → ' + change.to + '（' + change.count + ' 处）');
      }
    }
  }
  process.stdout.write(result.sql.endsWith('\n') ? result.sql : result.sql + '\n');
  return 0;
}

const USAGE =
  '用法：node harmony/scripts/data/rewrite-dao-sql.mjs [--selftest | --file <path> | <SQL>] [--verbose]';

function main(argv) {
  const verbose = argv.includes('--verbose');
  const rest = argv.filter((arg) => arg !== '--verbose');

  if (rest.includes('--help') || rest.includes('-h')) {
    console.log(USAGE);
    return 0;
  }
  if (rest.length === 0 || rest.includes('--selftest')) {
    if (rest.length > 1) {
      console.error('参数混用：--selftest 不接受其它参数');
      return 1;
    }
    return runSelfTests() ? 0 : 1;
  }
  const fileIndex = rest.indexOf('--file');
  if (fileIndex >= 0) {
    const path = rest[fileIndex + 1];
    if (path === undefined) {
      console.error('--file 缺少路径');
      return 1;
    }
    let text;
    try {
      text = readFileSync(path, 'utf8');
    } catch (error) {
      console.error('读不到 ' + path + '：' + (error instanceof Error ? error.message : String(error)));
      return 1;
    }
    return rewriteText(text, verbose);
  }
  if (rest.length !== 1) {
    console.error('只接受一条 SQL 参数（或用 --file / 标准输入）');
    return 1;
  }
  return rewriteText(rest[0], verbose);
}

// 只在被直接执行时跑 CLI；被 import 复用时（例如下一步批量改写 DAO 文件）不产生副作用。
if (process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main(process.argv.slice(2));
}
