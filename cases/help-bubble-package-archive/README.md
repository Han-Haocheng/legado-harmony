# help-bubble-package-archive（上游 `help/config/BubblePackageArchive.kt` → 本端 `entry/src/main/ets/help/config/BubblePackageArchive.ets`）

气泡包 ZIP 的解包入口 + 六条安全闸。上游用 `java.util.zip.ZipFile` 逐条目读；本端没有 zip 条目枚举能力
（`utils/ZipUtils.ets` 无枚举、`help/http/Zlib.ets` 只有 inflate、`@ohos.zlib` 只做整包解压），因此在本文件内部
实现 ZIP 中央目录解析（EOCD → central directory → 条目 → `inflateRaw`），作为**内部实现差异**（C 类）。

## 上游与闭包

- pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（`BubblePackageArchive.kt` 130 行）
- 闭包：`refs/b2/help-bubble-package-archive/closure-min`，1 文件，无桩
- 输入 fixtures：`cases/help-bubble-package-archive/fixtures/*.zip`（**入库**，生成命令见下）

## 判据

| 项 | 读数 |
|---|---|
| golden | `scenarios=1 items=13`（`stable:true`） |
| fidelity | `verdict=PASS fidelityPct=100 totalItems=13 sameItems=13 missingScenarios=0` |
| case | `pass=true counts={pass:4,warn:0,fail:0,skip:0}` |

## 六条安全闸与样本覆盖（逐个交代）

| 闸 | 有 scenario（fixture） | 仅码上保留（未构造，理由与复核路径） |
|---|---|---|
| 1 条目名校验（`../` 穿越、绝对路径、盘符、反斜杠、NUL、空段） | 穿越 `traversal.zip`（`../evil.txt`）、绝对 `absolute.zip`（`/etc/evil`） | 盘符 `C:/`、反斜杠、NUL、空段未造；复核：用 `python3` 写指定条目名即可（见「fixtures 生成命令」的 `w()`） |
| 2 条目数上限 2048 | `many.zip`（2048 空文件 + manifest = 2049 条，192 KB） | — |
| 3 单文件 128 MiB | 无 | 入库上百 MB 代价过高；复核：`python3 -c "import zipfile;z=zipfile.ZipFile('big.zip','w');z.writestr('bubble.json','{}');z.writestr('big.bin',b'0'*(129*1024*1024));z.close()"`，把 `replay.ts` 的 `extractCase` 指向它，期望 `ERR:bubble package entry is too large` |
| 4 总解压 512 MiB | 无 | 同上，需要 5 个 128 MiB 条目才越界；复核：同脚本改成 5 个 `big%d.bin`，期望 `ERR:bubble package expands beyond the allowed size` |
| 5 压缩比 > 250 | `ratio.zip`（2 MiB 全零 DEFLATED，压缩后 2267 B，比值约 925） | — |
| 6 重复路径拒绝（大小写不敏感） | `dup.zip`（`a.txt` 两次） | 仅大小写不同（`A.txt` 与 `a.txt`）未造；复核：`writestr` 两个大小写不同的名字即可 |

> 未构造样本的闸**不是「已证」**：只证明代码保留该分支与消息文本；按上表命令补 fixture 即可转成「有 scenario」。

## 其余覆盖

- 成功路径：`ok.zip`（manifest + `assets/a.png`，3 条目）、`nested.zip`（目录条目 + 子目录）
- 缺 manifest：`no-manifest.zip`；多条 manifest：`multi-manifest.zip`（`a/bubble.json` 与 `b/bubble.json`）
- 目标目录已存在：`a10-dest-exists`（同一 `ok.zip`，预建目录）
- `containsManifest`：`ok.zip`→true、`no-manifest.zip`→false、`traversal.zip`（根有 manifest）→true

## fixtures 生成命令（可复跑）

```
cd cases/help-bubble-package-archive/fixtures

mkdir -p ok_tmp/assets && printf '{"name":"demo"}' > ok_tmp/bubble.json && printf 'PNG' > ok_tmp/assets/a.png
(cd ok_tmp && zip -X -q -r ../ok.zip bubble.json assets) && rm -rf ok_tmp

mkdir -p d_tmp/assets/sub && echo '{}' > d_tmp/bubble.json && echo x > d_tmp/assets/sub/b.bin
(cd d_tmp && zip -X -q -r ../nested.zip bubble.json assets) && rm -rf d_tmp

mkdir -p nm_tmp && echo hi > nm_tmp/a.txt && (cd nm_tmp && zip -X -q ../no-manifest.zip a.txt) && rm -rf nm_tmp

# 其余名字只能由 python3 zipfile 写出（穿越/绝对/重名/超量/高压缩比）
python3 - <<'PY'
import zipfile
def w(name, entries, method=zipfile.ZIP_STORED):
    with zipfile.ZipFile(name, 'w', method) as z:
        for n, data in entries:
            z.writestr(n, data)
w('traversal.zip', [('bubble.json', '{}'), ('../evil.txt', 'x')])
w('absolute.zip', [('bubble.json', '{}'), ('/etc/evil', 'x')])
w('dup.zip', [('bubble.json', '{}'), ('a.txt', '1'), ('a.txt', '2')])
w('multi-manifest.zip', [('a/bubble.json', '{}'), ('b/bubble.json', '{}')])
w('many.zip', [('bubble.json', '{}')] + [('f%04d.txt' % i, '') for i in range(2048)])
w('ratio.zip', [('bubble.json', '{}'), ('zeros.bin', b'\x00' * (2 * 1024 * 1024))], zipfile.ZIP_DEFLATED)
PY
```

## C 类（平台替身）说明

- `java.util.zip.ZipFile/ZipInputStream` → 本文件内的 EOCD + central directory 解析 + `Zlib.ets` 的 `inflateRaw`。
  可证范围：STORE(0)/DEFLATE(8) 两种 method、中央目录给出的条目名与压缩大小、13 项断言。
  失效范围：ZIP64（fixtures 未到 4 GB 边界）、加密条目、data descriptor 与中央目录冲突的破损包、非 UTF-8 文件名（内置解码器按 UTF-8 处理）。
- `File/InputStream` → 路径 string / `Uint8Array`；`deleteRecursively()` → 自底向上递归删除。
- 目标目录创建：`check(destination.mkdirs())` → 先建父级再建自身，再以 `isDirectory` 复核（鸿蒙 `mkdirSync` 无返回值）。

## 对拍抓到的问题（如实分类）

- **产品逻辑错 2 条**：① `readAll` 首版把 `buffer.slice(read)` 当目标缓冲，读进副本后原缓冲全零 → EOCD 找不到、13 项全红；改为「临时块读入 + `target.set` 拼接」。② `mkdirSync` 当布尔用（鸿蒙返回 void）→ 建完立刻抛「failed to create」；改为建后 `isDirectory` 复核。
- **垫片侧 1 条**：重放垫片 `writeSync` 只收 string，产品写 `ArrayBuffer` 时抛 Node 类型错；补 ArrayBuffer 分支后一致。
- 判据、消息文本、fixture 字节一处未改——不属「golden 迁就实现」。

## 证据边界（未覆盖）

- 真机上 `externalFiles` 目录、权限、磁盘写满未验证。
- 上游 `IOException` 类型层次 → `Error`（消息逐字保留）：可证 6 条消息与触发条件；失效 `catch (IOException)` 语义。

## 替换即删除

- 本端此前无 ZIP 条目枚举实现；本文件内的解析器是唯一实现，未新建第二个 zip 库文件，无删除项。

## 复现

```
node cases/help-bubble-package-archive/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/help-bubble-package-archive/closure-min --main refs/b2/help-bubble-package-archive/closure-min/Main.kt --out out/case/help-bubble-package-archive/golden --json
node cases/_shared/runner.mjs --case help-bubble-package-archive --golden > out/case/help-bubble-package-archive/actual.json
apk2hap verify-fidelity --golden cases/help-bubble-package-archive/golden.json --actual out/case/help-bubble-package-archive/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/BubblePackageArchive.ets` | `eb67e4fbaf495f342eee625b9b8635d6c6b02e07d20749e44a015315cc1c5519` |
| `cases/help-bubble-package-archive/golden.json` | `ad495ed32f27779be8304b41d882f2f1e88ffc2406e6ae6c32640ce8c388dd6e` |
| `cases/help-bubble-package-archive/harness/Main.kt` | `f91f72b7fe55d658e8dbfc6086ddc75aaf81bc46aba3dd454ee50fe5c2980197` |
