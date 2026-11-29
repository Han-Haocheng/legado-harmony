/**
 * 1.0 历史表列名映射的单一推导真源：被 gen / check / rewrite 三个脚本共用，
 * 保证「生成物」「自检」「SQL 改写器」用的是同一份口径，不会各写一套。
 *
 * 推导口径（顺序固定，见 derive）：
 *  1) 显式例外表（COLUMN_EXCEPTIONS / TABLE_SPECS）优先——历史改名不靠猜；
 *  2) 上游列名在本端 createSql 里原样存在 → 直用（identity）；
 *  3) camelCase → snake_case 命中 → 用 snake；
 *  4) 三条都不中 → 记为未映射（调用方必须当失败处理）。
 *
 * 列名来源：
 *  - 上游：app/schemas/io.legado.app.data.AppDatabase/<版本>.json 的 fields[].columnName
 *  - 本端：entry/src/main/ets/data/AppDatabaseSchema.ets 各表 createSql 的列定义
 */
import { readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url));

/** 仓根（独立仓 2026-11-29 起：scripts/data → ../..） */
export const REPO_ROOT = resolve(SCRIPT_DIR, '..', '..');

// 上游 Android 仓是外部依赖：APK2HAP_UPSTREAM_ROOT 定位，绝对路径兜底（见 UPSTREAM.lock）
const UPSTREAM_ROOT = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const SCHEMA_JSON = join(UPSTREAM_ROOT, 'app', 'schemas', 'io.legado.app.data.AppDatabase', '133.json');

const LOCAL_SCHEMA_ETS = join(
  REPO_ROOT, 'entry', 'src', 'main', 'ets', 'data', 'AppDatabaseSchema.ets');

export const GENERATED_ETS = join(
  REPO_ROOT, 'entry', 'src', 'main', 'ets', 'data', 'LegacyColumnMap.ets');

/**
 * 8 张 1.0 历史表：upstream 上游 Room 表名，local 本端表名。
 * book_markings 上游没有对应实体（上游是 book_marks，12 列 camelCase，本端已按上游建表），
 * 因此 localOnly，不做任何列改名。
 */
export const TABLE_SPECS = [
  { upstream: 'books', local: 'books' },
  { upstream: 'chapters', local: 'chapters' },
  { upstream: 'book_groups', local: 'book_groups' },
  { upstream: 'book_sources', local: 'book_sources' },
  { upstream: 'bookmarks', local: 'bookmarks' },
  { upstream: 'replace_rules', local: 'replace_rules' },
  // 表名例外：上游 txtTocRules → 本端 txt_toc_rules
  { upstream: 'txtTocRules', local: 'txt_toc_rules' },
  { upstream: null, local: 'book_markings', localOnly: true },
];

/**
 * 列名例外表：上游列 → 本端列，必须显式登记，不允许靠 snake 猜。
 * derive 会校验：本端列真实存在、不与 snake 推导矛盾、且每条都真的被用到。
 */
export const COLUMN_EXCEPTIONS = [
  // books：1.0 把 group / order 改成了带后缀的列名
  { table: 'books', upstream: 'group', local: 'group_id' },
  { table: 'books', upstream: 'order', local: 'order_num' },
  // chapters：index / start / end 与 SQL 关键字冲突，1.0 加了章节前缀
  { table: 'chapters', upstream: 'index', local: 'chapter_index' },
  { table: 'chapters', upstream: 'start', local: 'chapter_start' },
  { table: 'chapters', upstream: 'end', local: 'chapter_end' },
  // book_groups：order → sort_order（与 books.order → order_num 不同，必须分开登记）
  { table: 'book_groups', upstream: 'order', local: 'sort_order' },
  // replace_rules：group → rule_group
  { table: 'replace_rules', upstream: 'group', local: 'rule_group' },
  // txtTocRules：chapterRule → chapter_rule（snake 同名，登记是为了让「不靠猜」可审计）
  { table: 'txtTocRules', upstream: 'chapterRule', local: 'chapter_rule' },
];

/** camelCase / PascalCase → snake_case。 */
function camelToSnake(name) {
  return name
    .replace(/([a-z0-9])([A-Z])/g, '$1_$2')
    .replace(/([A-Z]+)([A-Z][a-z])/g, '$1_$2')
    .toLowerCase();
}

/** 去掉标识符两侧的引号（反引号 / 双引号 / 方括号）。 */
export function unquoteIdentifier(raw) {
  if (raw.length < 2) return raw;
  const first = raw[0];
  const last = raw[raw.length - 1];
  if ((first === '`' && last === '`') || (first === '"' && last === '"')) return raw.slice(1, -1);
  if (first === '[' && last === ']') return raw.slice(1, -1);
  return raw;
}

function mustRead(path) {
  try {
    return readFileSync(path, 'utf8');
  } catch (error) {
    const reason = error instanceof Error ? error.message : String(error);
    throw new Error('读不到 ' + path + '：' + reason);
  }
}

/** 顶层逗号切分（感知括号深度与单引号字面量）。 */
function splitTopLevel(body) {
  const parts = [];
  let depth = 0;
  let quote = false;
  let start = 0;
  for (let i = 0; i < body.length; i++) {
    const ch = body[i];
    if (quote) {
      if (ch === "'") {
        if (body[i + 1] === "'") i++;
        else quote = false;
      }
      continue;
    }
    if (ch === "'") quote = true;
    else if (ch === '(') depth++;
    else if (ch === ')') depth--;
    else if (ch === ',' && depth === 0) {
      parts.push(body.slice(start, i));
      start = i + 1;
    }
  }
  parts.push(body.slice(start));
  return parts;
}

/** 从一条 createSql 取列名（跳过 PRIMARY KEY(...) 这类表级约束）。 */
function parseCreateSqlColumns(createSql) {
  const open = createSql.indexOf('(');
  const close = createSql.lastIndexOf(')');
  if (open < 0 || close < open) throw new Error('createSql 结构异常：' + createSql.slice(0, 80));
  const columns = [];
  for (const segment of splitTopLevel(createSql.slice(open + 1, close))) {
    const text = segment.trim();
    if (text.length === 0) continue;
    if (/^(CONSTRAINT|PRIMARY|UNIQUE|FOREIGN|CHECK)\b/i.test(text)) continue;
    columns.push(unquoteIdentifier(text.split(/[\s(]/)[0]));
  }
  return columns;
}

const BT = String.fromCharCode(96);
// createSql 是模板字面量，内部可能含反引号列名（`bookUrl`），所以用「模板结束符 + 下一个字段」定位结尾。
const CREATE_SQL_PATTERN = new RegExp('createSql:\\s*' + BT + '([\\s\\S]*?)' + BT + '\\s*,\\s*\\n\\s*indices:');

/**
 * 解析 AppDatabaseSchema.ets：表名 → { createSql, columns }。
 * only 给定时只解析这些表（历史表就 8 张，没必要碰其余 58 张的反引号 DDL）。
 */
function parseLocalSchema(etsSource, only) {
  const wanted = only ? new Set(only) : null;
  const anchors = [...etsSource.matchAll(/\n\s*name: "([^"]+)"/g)];
  const tables = new Map();
  for (let i = 0; i < anchors.length; i++) {
    const anchor = anchors[i];
    if (wanted && !wanted.has(anchor[1])) continue;
    const end = i + 1 < anchors.length ? anchors[i + 1].index : etsSource.length;
    const block = etsSource.slice(anchor.index, end);
    const matched = CREATE_SQL_PATTERN.exec(block);
    if (!matched) {
      if (wanted) throw new Error('AppDatabaseSchema.ets 里表 ' + anchor[1] + ' 的 createSql 解析失败');
      continue;
    }
    tables.set(anchor[1], { createSql: matched[1], columns: parseCreateSqlColumns(matched[1]) });
  }
  return tables;
}

/** 解析上游 Room 导出的 schema JSON。 */
function parseRoomSchema(jsonSource) {
  const parsed = JSON.parse(jsonSource);
  if (!parsed || !parsed.database || !Array.isArray(parsed.database.entities)) {
    throw new Error('schema JSON 结构异常：缺少 database.entities');
  }
  return parsed.database;
}

/** 确认 AppDatabaseSchema.ets 的 SCHEMA_VERSION 与本工具读的 JSON 同版。 */
function checkSchemaVersion(etsSource) {
  const matched = /export const SCHEMA_VERSION: number = (\d+)/.exec(etsSource);
  if (!matched) throw new Error('AppDatabaseSchema.ets 里找不到 SCHEMA_VERSION');
  const declared = Number(matched[1]);
  const fromPath = Number(/(\d+)\.json$/.exec(SCHEMA_JSON)[1]);
  if (declared !== fromPath) {
    throw new Error('schema 版本不一致：AppDatabaseSchema.ets 声明 ' + declared + '，本工具读的是 ' +
      fromPath + '.json；升级时同步改 SCHEMA_JSON。');
  }
}

/**
 * 推导全部映射。任何「该映射却没映射」「反向不唯一」「例外表失效」都直接抛错（fail closed），
 * 不返回半成品，避免生成物和改写器带着漏洞继续跑。
 */
export function derive() {
  const etsSource = mustRead(LOCAL_SCHEMA_ETS);
  checkSchemaVersion(etsSource);
  const localTables = parseLocalSchema(etsSource, TABLE_SPECS.map((spec) => spec.local));
  const room = parseRoomSchema(mustRead(SCHEMA_JSON));

  const exceptionOf = new Map();
  for (const entry of COLUMN_EXCEPTIONS) {
    const key = entry.table + '.' + entry.upstream;
    if (exceptionOf.has(key)) throw new Error('例外表重复登记：' + key);
    exceptionOf.set(key, entry.local);
  }

  const tables = [];
  const tableNameMap = new Map();
  const columnMap = new Map();
  const reverseMap = new Map();
  const problems = [];
  let upstreamColumnTotal = 0;
  let mappedTotal = 0;

  for (const spec of TABLE_SPECS) {
    const local = localTables.get(spec.local);
    if (!local) throw new Error('AppDatabaseSchema.ets 里找不到本端表 ' + spec.local);
    const localSet = new Set(local.columns);

    let upstreamColumns = [];
    if (!spec.localOnly) {
      const entity = room.entities.find((candidate) => candidate.tableName === spec.upstream);
      if (!entity) throw new Error('上游 schema 里找不到表 ' + spec.upstream);
      upstreamColumns = entity.fields.map((field) => field.columnName);
      tableNameMap.set(spec.upstream, spec.local);
    }

    const forward = new Map();
    const reverse = new Map();
    const pairs = [];
    const unmapped = [];

    for (const upstream of upstreamColumns) {
      const exception = exceptionOf.get(spec.upstream + '.' + upstream);
      let localColumn = null;
      let how = '';
      if (exception !== undefined) {
        localColumn = exception;
        how = 'exception';
        const snake = camelToSnake(upstream);
        if (localSet.has(snake) && snake !== exception) {
          problems.push(spec.local + '.' + upstream + ' 例外表给 ' + exception + '，但 snake 推导命中 ' +
            snake + '，两者矛盾');
        }
      } else if (localSet.has(upstream)) {
        localColumn = upstream;
        how = 'identity';
      } else {
        const snake = camelToSnake(upstream);
        if (localSet.has(snake)) {
          localColumn = snake;
          how = 'snake';
        }
      }
      if (localColumn === null) {
        unmapped.push(upstream);
        continue;
      }
      if (!localSet.has(localColumn)) {
        problems.push(spec.local + '.' + upstream + ' 映射到不存在的本端列 ' + localColumn + '（' + how + '）');
        continue;
      }
      if (forward.has(upstream)) {
        problems.push(spec.local + '.' + upstream + ' 被映射了两次');
        continue;
      }
      if (reverse.has(localColumn)) {
        problems.push(spec.local + ' 反向不唯一：' + reverse.get(localColumn) + ' 与 ' + upstream +
          ' 都映射到 ' + localColumn);
        continue;
      }
      forward.set(upstream, localColumn);
      reverse.set(localColumn, upstream);
      pairs.push({ upstream, local: localColumn, how });
    }

    upstreamColumnTotal += upstreamColumns.length;
    mappedTotal += pairs.length;
    columnMap.set(spec.local, forward);
    reverseMap.set(spec.local, reverse);
    tables.push({
      upstream: spec.upstream,
      local: spec.local,
      localOnly: spec.localOnly === true,
      upstreamColumns,
      localColumns: local.columns,
      pairs,
      unmapped,
    });
  }

  // 例外表每条都必须真的命中，否则说明表名/列名登记错了（静默失效比报错更危险）。
  const usedExceptions = new Set();
  for (const table of tables) {
    for (const pair of table.pairs) {
      if (pair.how === 'exception') usedExceptions.add(table.upstream + '.' + pair.upstream);
    }
  }
  for (const key of exceptionOf.keys()) {
    if (!usedExceptions.has(key)) problems.push('例外表条目没有命中任何列：' + key);
  }

  const unmappedPairs = tables.flatMap((table) => table.unmapped.map((column) => table.local + '.' + column));
  const stats = {
    tables: tables.length,
    upstreamColumns: upstreamColumnTotal,
    mapped: mappedTotal,
    unmapped: unmappedPairs.length,
    exceptions: COLUMN_EXCEPTIONS.length,
    tableNameExceptions: [...tableNameMap.entries()].filter(([upstream, local]) => upstream !== local).length,
  };

  if (problems.length > 0 || unmappedPairs.length > 0) {
    const lines = [];
    if (unmappedPairs.length > 0) {
      lines.push('未映射列（' + unmappedPairs.length + '）：' + unmappedPairs.join(', '));
    }
    for (const problem of problems) lines.push(problem);
    throw new Error('列名映射推导失败：\n  ' + lines.join('\n  '));
  }

  return { tables, tableNameMap, columnMap, reverseMap, stats };
}

function tsString(value) {
  return "'" + value.replace(/\\/g, '\\\\').replace(/'/g, "\\'") + "'";
}

/** 本端表名 → 合法变量后缀（txt_toc_rules → TxtTocRules）。 */
function variableSuffix(localTable) {
  const camel = localTable.replace(/[^A-Za-z0-9]+(.)?/g, (_, chr) => (chr ? chr.toUpperCase() : ''));
  return camel.charAt(0).toUpperCase() + camel.slice(1);
}

/** 把推导结果渲染成 ArkTS 常量文件（确定性输出：同样输入必得同样字节，供 check 比对）。 */
export function renderEts(derived) {
  const { tables, stats } = derived;
  const lines = [];
  lines.push('/**');
  lines.push(' * 1.0 历史表 ↔ 上游 Room 列名双向映射。');
  // 下面三条命令与「本端列名」刻意保留旧前缀 harmony/：它们会输出到产品树里的生成物
  // entry/src/main/ets/data/LegacyColumnMap.ets；改这两处必须同时重生成该文件（产品树本轮不改）。
  lines.push(' *');
  lines.push(' * 本文件由生成器写出，禁止手改：');
  lines.push(' *   node harmony/scripts/data/gen-legacy-column-map.mjs');
  lines.push(' * 自检：');
  lines.push(' *   node harmony/scripts/data/check-legacy-column-map.mjs');
  lines.push(' * 上游 DAO SQL 改写：');
  lines.push(' *   node harmony/scripts/data/rewrite-dao-sql.mjs <SQL>');
  lines.push(' *');
  lines.push(' * 数据来源：');
  lines.push(' *  - 上游列名 app/schemas/io.legado.app.data.AppDatabase/133.json（fields[].columnName）');
  lines.push(' *  - 本端列名 harmony/entry/src/main/ets/data/AppDatabaseSchema.ets（各表 createSql）');
  lines.push(' *');
  lines.push(' * 口径：显式例外表 → 同名直用 → camelCase→snake_case → 未命中即失败；');
  lines.push(' * 本文件只在未映射数为 0 时才会被写出。');
  lines.push(' *');
  lines.push(' * 三张表的分工：');
  lines.push(' *  - LEGACY_TABLE_NAME_MAP：上游表名 → 本端表名（只登记上游有对应表的历史表）');
  lines.push(' *  - LEGACY_COLUMN_MAP：本端表名 → (上游列 → 本端列)');
  lines.push(' *  - LEGACY_COLUMN_MAP_REVERSE：本端表名 → (本端列 → 上游列)，与上表逐对互逆');
  lines.push(' *');
  lines.push(' * book_markings 是本端独有的 1.0 遗留表（上游对应的是 book_marks，12 列 camelCase，');
  lines.push(' * 本端已按上游建表），所以它没有上游列、两张映射表里都是空表；它的平铺数据由');
  lines.push(' * data/BookMarkingMigration.ets 一次性搬到 book_marks。');
  lines.push(' *');
  lines.push(' * 用法：');
  lines.push(" *   const localTable: string = LEGACY_TABLE_NAME_MAP.get('txtTocRules') ?? 'txtTocRules';");
  lines.push(" *   const localColumn: string = LEGACY_COLUMN_MAP.get('books')?.get('group') ?? 'group';");
  lines.push(" *   // localTable = 'txt_toc_rules'，localColumn = 'group_id'");
  lines.push(' *');
  lines.push(' * 统计：' + stats.tables + ' 张表 / ' + stats.upstreamColumns + ' 个上游列 / ' + stats.mapped +
    ' 已映射 / ' + stats.unmapped + ' 未映射；显式例外 ' + stats.exceptions + ' 条。');
  lines.push(' */');
  lines.push('');
  lines.push('function buildTableNameMap(): Map<string, string> {');
  lines.push('  const map: Map<string, string> = new Map<string, string>();');
  for (const table of tables) {
    if (table.localOnly) continue;
    lines.push('  map.set(' + tsString(table.upstream) + ', ' + tsString(table.local) + ');');
  }
  lines.push('  return map;');
  lines.push('}');
  lines.push('');
  lines.push('function buildColumnMap(): Map<string, Map<string, string>> {');
  lines.push('  const map: Map<string, Map<string, string>> = new Map<string, Map<string, string>>();');
  for (const table of tables) {
    const variable = 'columns' + variableSuffix(table.local);
    lines.push('  const ' + variable + ': Map<string, string> = new Map<string, string>();');
    for (const pair of table.pairs) {
      lines.push('  ' + variable + '.set(' + tsString(pair.upstream) + ', ' + tsString(pair.local) + ');');
    }
    lines.push('  map.set(' + tsString(table.local) + ', ' + variable + ');');
  }
  lines.push('  return map;');
  lines.push('}');
  lines.push('');
  lines.push('function buildReverseMap(): Map<string, Map<string, string>> {');
  lines.push('  const map: Map<string, Map<string, string>> = new Map<string, Map<string, string>>();');
  for (const table of tables) {
    const variable = 'columns' + variableSuffix(table.local) + 'Reverse';
    lines.push('  const ' + variable + ': Map<string, string> = new Map<string, string>();');
    for (const pair of table.pairs) {
      lines.push('  ' + variable + '.set(' + tsString(pair.local) + ', ' + tsString(pair.upstream) + ');');
    }
    lines.push('  map.set(' + tsString(table.local) + ', ' + variable + ');');
  }
  lines.push('  return map;');
  lines.push('}');
  lines.push('');
  lines.push('/** 上游表名 → 本端表名；非历史表不在表里，查不到就按上游表名直接使用。 */');
  lines.push('export const LEGACY_TABLE_NAME_MAP: Map<string, string> = buildTableNameMap();');
  lines.push('');
  lines.push('/** 本端表名 → (上游列 → 本端列)；value 为空表表示该表没有上游对应表。 */');
  lines.push('export const LEGACY_COLUMN_MAP: Map<string, Map<string, string>> = buildColumnMap();');
  lines.push('');
  lines.push('/** 本端表名 → (本端列 → 上游列)，与 LEGACY_COLUMN_MAP 逐对互逆。 */');
  lines.push('export const LEGACY_COLUMN_MAP_REVERSE: Map<string, Map<string, string>> = buildReverseMap();');
  lines.push('');
  return lines.join('\n');
}
