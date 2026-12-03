# case README 复现段标准（单源，2026-12-03）

树 sha：feat/no-dup-guard @ 52ef0f1+ ｜ 日期：2026-12-03 ｜ 状态：实测（§3 命令现算）｜ 依据：AGENTS.md §5.1（文本单源）。

## 1. 工具与环境（唯一原文）

各 case README 只许写一行指针：`复现环境与 CLI 说明见 docs/facts/case-readme-standard.md §1。`

本页是「全局 CLI」那段写法的唯一真身：

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap} # 工具为全局 CLI，仓内无副本
"$APK2HAP_BIN" extract-closure --root "$APK2HAP_UPSTREAM_ROOT" --entry <File.kt> --out out/<case>/closure
```

工具为全局 CLI，仓内无副本；外部语料需 APK2HAP_CODE_ROOT 指向自造数据根。

## 2. 迁移状态

**已完成**：命中样板的 51 份 README 已迁移 50 份，全部改为上面那一行指针（分 4 批 10+10+10+20）。

唯一未迁移：cases/book-group-repository/README.md 第 30 行——那是 case 特化行为描述（闭包缺失时就地调 extract-closure），按「不动特化内容」保留，不计入重复段。

分批表已删除——表留着就是又一份要被维护的重复；复核跑 §3。

## 3. 复算

```bash
node scripts/check-no-dup.mjs --family textDupLine
grep -rl "$APK2HAP_BIN=" cases/*/README.md | wc -l
grep -rl "复现环境与 CLI 说明见" cases/*/README.md | wc -l
```
