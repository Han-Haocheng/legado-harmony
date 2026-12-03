# case README 复现段标准（单源，2026-12-03）

树 sha：feat/cast-image-store @ 381c27f ｜ 日期：2026-12-03 ｜ 状态：实测（§2 表由 §3 的命令现算）｜ 依据：AGENTS.md §5.1（文本单源）。

## 1. 工具与环境（唯一原文）

各 case README 只许写一行指针：`> 工具与环境：见 docs/facts/case-readme-standard.md §1`。

本页是「全局 CLI」那段写法的唯一真身：

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap} # 工具为全局 CLI，仓内无副本
"$APK2HAP_BIN" extract-closure --root "$APK2HAP_UPSTREAM_ROOT" --entry <File.kt> --out out/<case>/closure
```

工具为全局 CLI，仓内无副本；外部语料需 APK2HAP_CODE_ROOT 指向自造数据根。

## 2. 迁移批次表（本批只给表，不改 README）

共 51 份 README 命中；每批 ≤10 份，删完只留 §1 的一行指针。

| # | README | 删哪些行（1-based） | 指向 |
|---|---|---|---|
| 1 | cases/ai-chat-repository/README.md | 22…38（共 5 行） | §1 |
| 2 | cases/ai-message-parts/README.md | 30,31,32,35 | §1 |
| 3 | cases/ai-sse-utils/README.md | 21,24,30 | §1 |
| 4 | cases/ai-task-manager/README.md | 25,32,34,40 | §1 |
| 5 | cases/book-group-repository/README.md | 30 | §1 |
| 6 | cases/book-image-file-store/README.md | 30…81（共 7 行） | §1 |
| 7 | cases/book-knowledge-repository/README.md | 24,26,32,37 | §1 |
| 8 | cases/cache-download-repository/README.md | 22,25,31 | §1 |
| 9 | cases/cache-download-state-store/README.md | 20,23,29 | §1 |
| 10 | cases/cast-markers/README.md | 35…71（共 6 行） | §1 |
| 11 | cases/cast-syntax-store/README.md | 21,24,30 | §1 |
| 12 | cases/check-book-content-quality-usecase/README.md | 23,25,31,36 | §1 |
| 13 | cases/chinese-line-breaker/README.md | 63,80,84,92 | §1 |
| 14 | cases/concurrent-rate-limiter/README.md | 22,25,31 | §1 |
| 15 | cases/coroutine/README.md | 22,25,31 | §1 |
| 16 | cases/default-manga-reader-session/README.md | 24,26,32,37 | §1 |
| 17 | cases/epub-bom/README.md | 61…82（共 6 行） | §1 |
| 18 | cases/epub-media-types/README.md | 151…175（共 6 行） | §1 |
| 19 | cases/epub-metadata/README.md | 88,93,98,105 | §1 |
| 20 | cases/epub-relator/README.md | 74…95（共 6 行） | §1 |
| 21 | cases/epub-string-util/README.md | 51…71（共 6 行） | §1 |
| 22 | cases/http-tts-synthesis-limiter/README.md | 20…80（共 7 行） | §1 |
| 23 | cases/js-ts/README.md | 93…137（共 8 行） | §1 |
| 24 | cases/js-ts-yoga/README.md | 90…261（共 18 行） | §1 |
| 25 | cases/latest-chapter-scheduler/README.md | 22…48（共 8 行） | §1 |
| 26 | cases/legado/README.md | 27 | §1 |
| 27 | cases/local-character-resolver/README.md | 62,77,81,89 | §1 |
| 28 | cases/manga-export-writer/README.md | 24,26,33,38 | §1 |
| 29 | cases/okhttp-utils/README.md | 22,25,31 | §1 |
| 30 | cases/progress-manager/README.md | 33…67（共 11 行） | §1 |
| 31 | cases/read-aloud-audio-store/README.md | 38…70（共 9 行） | §1 |
| 32 | cases/read-bookmark-delegate/README.md | 24,28,34,40 | §1 |
| 33 | cases/read-record-alias-delegate/README.md | 33,37,43,49 | §1 |
| 34 | cases/read-record-repository-codec/README.md | 47,50 | §1 |
| 35 | cases/read-record-repository-dao-stub/README.md | 44,47 | §1 |
| 36 | cases/read-settings-repository-defaults-a/README.md | 33,36 | §1 |
| 37 | cases/read-settings-repository-defaults-b/README.md | 29,32 | §1 |
| 38 | cases/read-settings-repository-writes/README.md | 62,65 | §1 |
| 39 | cases/readaloud-segmenter/README.md | 66,82,86,94 | §1 |
| 40 | cases/reader-paginator/README.md | 135…171（共 8 行） | §1 |
| 41 | cases/reader-session/README.md | 22,26,32,38 | §1 |
| 42 | cases/regex-cast-store/README.md | 21…36（共 5 行） | §1 |
| 43 | cases/resolve-bookshelf-conflict-usecase/README.md | 42…73（共 9 行） | §1 |
| 44 | cases/rss-repository/README.md | 33,36,42 | §1 |
| 45 | cases/rule-big-data-help/README.md | 37…68（共 9 行） | §1 |
| 46 | cases/save-marking-usecase/README.md | 27,28,35,38 | §1 |
| 47 | cases/string-utils/README.md | 27…69（共 8 行） | §1 |
| 48 | cases/translation-cache-repository/README.md | 22,25,31 | §1 |
| 49 | cases/translation-manager/README.md | 42…73（共 9 行） | §1 |
| 50 | cases/umd-reader/README.md | 36,38,40,49 | §1 |
| 51 | cases/whole-book-page-coordinator/README.md | 21,25,31,37 | §1 |

## 3. 复算

见 docs/facts/no-dup-migration.md §5 的基线滚动命令；本节表格由本次生成脚本现算（源在提交说明里）。

