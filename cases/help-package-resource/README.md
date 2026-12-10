# help-package-resource（上游 `help/config/PackageResource.kt` → 本端 `entry/src/main/ets/help/config/PackageResource.ets`）

气泡包资源清单校验：别名/路径规范化、重复检测、类型与扩展名匹配、文件头魔数校验、别名与相对路径解析。

## 上游与闭包

- pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（`PackageResource.kt` 173 行；同文件含 `PackageResource` 与 `PackageResourcePolicy`）
- 闭包：`refs/b2/help-package-resource/closure-min`，1 文件 173 行
- **唯一桩**：`androidx.annotation.Keep`（`cases/help-package-resource/manual-extractions.json` 内联）——只声明注解、无行为，silent-keep 不影响任何断言

## 判据

| 项 | 读数 |
|---|---|
| golden | `scenarios=1 items=24`（`stable:true`） |
| fidelity | `verdict=PASS fidelityPct=100 totalItems=24 sameItems=24 missingScenarios=0` |
| case | `pass=true counts={pass:4,warn:0,fail:0,skip:0}` |

## 覆盖内容（24 项）

- `normalize`：正常条目、别名重复（大小写不敏感）、别名非法、路径重复（大小写不敏感）、类型非法、扩展名与类型不匹配、路径逃逸 `../`、含 `?`、根目录不是 `assets/images`
- `normalizePath`：正常、绝对路径拒绝、Windows 盘符拒绝
- `isSafeReference`：`asset://` 合法/非法别名、相对路径、逃逸路径
- `validateFiles`：PNG/TTF/SVG/WebP 四类魔数通过、文件缺失、内容与扩展名不符、空文件（0 字节）
- `resolve`：别名命中（大小写不敏感）、类型不匹配返回 null、空白返回 null、非法引用返回 null

## C 类（平台替身）说明

- `File` → 路径 string；`canonicalFile` 的**符号链接规范化未实现**（鸿蒙 `fileIo` 无 realpath），改为「去掉 `.`/`..` 后的前缀包含」判断。
  可证范围：无符号链接的普通目录（24 项全部如此）。失效范围：root 内存在指向外部的符号链接时，逃逸判断可能放行。
- `File.inputStream()` → `openSync+readSync(16 字节)`；SVG 的「读 16 行」→ `readTextSync` 后取前 16 行（整文件读入，对大文件的内存行为不同）。
  可证范围：魔数与前 16 行内容（v1/v3/v4 等覆盖）。失效范围：超大 SVG 的内存占用特征。
- `Locale.ROOT.lowercase()` → `toLowerCase()`（ArkTS 无 locale 参数）。

## 证据边界（未覆盖）

- `MAX_RESOURCES`/`MAX_TOTAL_BYTES` 的边界（513 条、>256MB）未构造，只覆盖常量存在；这两条属「上限判定」，逻辑与消息文本已 1:1。
- 真实图片解码不参与：只校验文件头，不校验可解码性（与上游一致）。

## 替换即删除

- 新移植文件，本端此前无同名实现；无删除项。

## 复现

```
node cases/help-package-resource/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/help-package-resource/closure-min --main refs/b2/help-package-resource/closure-min/Main.kt --manual-extractions cases/help-package-resource/manual-extractions.json --out out/case/help-package-resource/golden --json
node cases/_shared/runner.mjs --case help-package-resource --golden > out/case/help-package-resource/actual.json
apk2hap verify-fidelity --golden cases/help-package-resource/golden.json --actual out/case/help-package-resource/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/PackageResource.ets` | `c9b2f994edb2724f71d17b02322830425e7fe76b6690d0edf5a7d38768245b0d` |
| `cases/help-package-resource/golden.json` | `2b7d5ca7cd4a47ab4d0fdf1ecec72550143c8d9b3e064f70ab8036f75025d91f` |
| `cases/help-package-resource/harness/Main.kt` | `d7eeec3bd1bdde375254e3541c1c05e70592e6734fa06a971868773fac9e52da` |
