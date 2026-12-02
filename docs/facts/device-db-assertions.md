# 设备侧数据库断言（直拉 RDB 用 sqlite3 读）

- 树 sha：`ae4d7e7`
- 日期：2026-12-01
- 状态：**实测**（模拟器 `127.0.0.1:5555`，`hdc` 3.2.0f，本地 `sqlite3` 3.54.1）

## 结论先行

**RDB 可以直拉、可以在本地用 sqlite3 读**，不需要走「应用内导出 → pull → 解压 → 读 JSON」那条重路径。
前提是**三个文件一起拉**（`legado.db` + `-wal` + `-shm`）。

此前本仓口径「RDB 不是裸 SQLite，`hdc shell sqlite3` 不work」仍然成立——**不能**在设备上用 sqlite3 查；
但把文件拉到本地查是可行的，两者不矛盾。

## 路径

```
/data/app/el2/100/database/<bundleName>/<moduleName>/rdb/
```

实例（本仓）：

```
/data/app/el2/100/database/io.legato.kazusa/entry/rdb/
  legado.db        1,044,480
  legado.db-wal      539,752   ← 未 checkpoint 的写在这里
  legado.db-shm       32,768
  legado.db-dwr      110,592   ← 双写缓冲，读取不需要
  legado.db-compare   13,430   ← 对比文件，读取不需要
```

注意 `<moduleName>` 这一层（本仓是 `entry`），其下还有一层 `rdb/`。写成
`/data/app/el2/100/database/<bundle>/` 会看到 `entry` 目录存在但里面只有子目录。

## 可复算命令

```bash
export PATH="$PATH:/opt/deveco-sdk/command-line-tools/bin:/opt/deveco-sdk/openharmony-sdk/26.0.0/toolchains"
B=io.legato.kazusa; M=entry; D=/data/app/el2/100/database/$B/$M/rdb
mkdir -p .tmp-work/db
for f in legado.db legado.db-wal legado.db-shm; do
  hdc -t 127.0.0.1:5555 file recv $D/$f .tmp-work/db/$f
done
sqlite3 .tmp-work/db/legado.db 'select name,total_chapter_num from books;'
sqlite3 .tmp-work/db/legado.db 'select count(*) from chapters;'
```

## 实测读数（2026-12-01，epub 0 章修复之后）

```
books     name=book   total_chapter_num=766   type=264
chapters  count(*)=766
```

这两个数把「hilog 里一句 `已补解析目录: book 766 章`」升级成了**库里的持久事实**：
书行与章行各自独立对得上。

## 三个坑（都实际踩过）

### 1. `file recv` 到不存在的路径静默成功

```
hdc file recv /data/app/el2/100/base/io.legato.kazusa/database/legado.db .tmp-work/db/legado.db
→ 无报错，生成本地 0 字节文件
→ sqlite3 打开：Parse error ... no such table: books
```

看起来像「库是空的」，实际是**拉了个空文件**。判据：`ls -l` 看字节数，0 字节即路径错。

### 2. 漏拉 `-wal` 读到旧数据

只拉 `legado.db` 能正常打开、能查到表，但内容是 checkpoint 之前的。
三件套齐全才与设备当前状态一致。

### 3. 列名是 snake_case，不是 Kotlin 字段名

```
Kotlin  totalChapterNum      → 列 total_chapter_num
Kotlin  book.bookUrl         → 列 book_url
```

本仓 `books` 表列（实测 `pragma table_info`）：
`id book_url toc_url origin origin_name name author kind custom_tag cover_url custom_cover_url intro custom_intro remark charset type group_id is_private latest_chapter_title latest_chapter_time last_check_time last_check_count total_chapter_num dur_chapter_title dur_chapter_index dur_chapter_pos dur_chapter_time word_count can_update disable_read_record order_num origin_order variable read_config`

`chapters` 表列：
`book_url chapter_index title url end_pos is_volume toc_level base_url is_vip is_pay resource_url tag word_count chapter_start chapter_end start_fragment_id end_fragment_id variable review_img`

## 失效范围

- 用户 id 不是 `100` 时路径不同（`/data/app/el2/<userId>/...`）。
- 库被加密（`RdbStore` 配了加密参数）时本地 sqlite3 打不开——本仓当前未加密。
- 应用正在写库时拉到的快照可能跨 checkpoint 边界；**读到的数是「拉取时刻」的数**，不是实时的。
- 本页只覆盖「读」；写入断言仍需应用侧路径。
