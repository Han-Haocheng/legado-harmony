# case README 复现段标准（单源，2026-12-03）

树 sha：feat/no-dup-guard @ 31af2c3 ｜ 日期：2026-12-03 ｜ 状态：实测（§2 表由 §3 的命令现算）｜ 依据：AGENTS.md §5.1（文本单源）。

## 1. 工具与环境（唯一原文）

各 case README 只许写一行指针：`复现环境与 CLI 说明见 docs/facts/case-readme-standard.md §1。`

本页是「全局 CLI」那段写法的唯一真身：

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap} # 工具为全局 CLI，仓内无副本
"$APK2HAP_BIN" extract-closure --root "$APK2HAP_UPSTREAM_ROOT" --entry <File.kt> --out out/<case>/closure
```

工具为全局 CLI，仓内无副本；外部语料需 APK2HAP_CODE_ROOT 指向自造数据根。

## 2. 迁移批次表（表只许变短；已完成的行从表里消失）

已完成：批次 1 = 10 份（cases/ai-chat-repository/README.md、cases/ai-message-parts/README.md、cases/ai-sse-utils/README.md、cases/ai-task-manager/README.md、cases/book-image-file-store/README.md、cases/book-knowledge-repository/README.md、cases/cache-download-repository/README.md、cases/cache-download-state-store/README.md、cases/cast-markers/README.md、cases/cast-syntax-store/README.md）。

剩余 40 份仍未迁移（检测口径：仍含 APK2HAP_BIN 赋值行或「工具为全局 CLI」段）；每批 ≤10 份，删完只留 §1 的一行指针。

| # | README | 删哪些行（1-based） | 指向 |
|---|---|---|---|
| 1 | cases/check-book-content-quality-usecase/README.md | 23,36 | §1 |
| 2 | cases/chinese-line-breaker/README.md | 63,92 | §1 |
| 3 | cases/concurrent-rate-limiter/README.md | 22,31 | §1 |
| 4 | cases/coroutine/README.md | 22,31 | §1 |
| 5 | cases/default-manga-reader-session/README.md | 24,37 | §1 |
| 6 | cases/epub-bom/README.md | 61,82 | §1 |
| 7 | cases/epub-media-types/README.md | 151,175 | §1 |
| 8 | cases/epub-metadata/README.md | 88,105 | §1 |
| 9 | cases/epub-relator/README.md | 74,95 | §1 |
| 10 | cases/epub-string-util/README.md | 51,71 | §1 |
| 11 | cases/http-tts-synthesis-limiter/README.md | 59,80 | §1 |
| 12 | cases/js-ts/README.md | 93,126,137 | §1 |
| 13 | cases/js-ts-yoga/README.md | 90…234（共 5 行） | §1 |
| 14 | cases/latest-chapter-scheduler/README.md | 22,28,33 | §1 |
| 15 | cases/legado/README.md | 27 | §1 |
| 16 | cases/local-character-resolver/README.md | 62,89 | §1 |
| 17 | cases/manga-export-writer/README.md | 24,38 | §1 |
| 18 | cases/okhttp-utils/README.md | 22,31 | §1 |
| 19 | cases/progress-manager/README.md | 33,41,46 | §1 |
| 20 | cases/read-aloud-audio-store/README.md | 38,45,50 | §1 |
| 21 | cases/read-bookmark-delegate/README.md | 24,40 | §1 |
| 22 | cases/read-record-alias-delegate/README.md | 33,49 | §1 |
| 23 | cases/read-record-repository-codec/README.md | 47 | §1 |
| 24 | cases/read-record-repository-dao-stub/README.md | 44 | §1 |
| 25 | cases/read-settings-repository-defaults-a/README.md | 33 | §1 |
| 26 | cases/read-settings-repository-defaults-b/README.md | 29 | §1 |
| 27 | cases/read-settings-repository-writes/README.md | 62 | §1 |
| 28 | cases/readaloud-segmenter/README.md | 66,94 | §1 |
| 29 | cases/reader-paginator/README.md | 139,171 | §1 |
| 30 | cases/reader-session/README.md | 22,38 | §1 |
| 31 | cases/regex-cast-store/README.md | 21,36 | §1 |
| 32 | cases/resolve-bookshelf-conflict-usecase/README.md | 42,49,54 | §1 |
| 33 | cases/rss-repository/README.md | 33,42 | §1 |
| 34 | cases/rule-big-data-help/README.md | 37,44,49 | §1 |
| 35 | cases/save-marking-usecase/README.md | 27 | §1 |
| 36 | cases/string-utils/README.md | 27,33,45 | §1 |
| 37 | cases/translation-cache-repository/README.md | 22,31 | §1 |
| 38 | cases/translation-manager/README.md | 42,49,54 | §1 |
| 39 | cases/umd-reader/README.md | 36,49 | §1 |
| 40 | cases/whole-book-page-coordinator/README.md | 21,37 | §1 |

## 3. 复算

在仓根跑：```bash
node -e "const fs=require('fs');for(const d of fs.readdirSync('cases')){if(d[0]==='_')continue;const p='cases/'+d+'/README.md';if(!fs.existsSync(p))continue;let h=0;for(const l of fs.readFileSync(p,'utf8').split('\n'))if(l.indexOf('APK2HAP_BIN=$')===0||l.indexOf('工具为全局 CLI，仓内无副本；')===0)h++;if(h)console.log(p,h)}"
```
