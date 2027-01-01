# case: epub-zip-surface（modules/book 批次 2 切片 5 · zip 读包面）

> **证据边界（先读这条）**：golden 来自上游 `AndroidZipFile/AndroidZipEntry/ZipConstants/ZipException/ZipEntryWrapper/ZipFileWrapper` 加 `PfdHelper/ThrowableUtils` 共 8 文件 / 1,251 行，在 JDK 27 上以固定 633 字节 zip fixture 运行；Android ParcelFileDescriptor/Os/OsConstants/ErrnoException/StructStat 与 androidx NonNull 由平台替身提供，故 golden 证明的是「上游 zip 逻辑 + 平台替身语义」，**不等于**与原 Android 实现等价。

## 范围与闭包

- 上游入口：`util/zip/AndroidZipFile.java`、`AndroidZipEntry.java`、`base/PfdHelper.java`，pin `2e2c63c3a7d2`。
- 闭包实测：prepare files=8、totalLines=1251；fixture 为 Python zipfile 生成后内嵌 hex 的 633 字节包（Java 与 TS replay 逐字节同源）。
- 3b：闭包内无 tools/、cases/；fixture 写在临时目录、不落仓库。
- 3c：JDK zip/Inflater + Android 平台类，无第三方库，通过。3d：manual-extractions 6 项（全部 Android/AndroidX 平台面，无自研类替身）< 8，通过。

## 替身登记（第四档：平台替身）

| 符号 | 做法 | 可证范围 | 失效范围 |
|---|---|---|---|
| android.os.ParcelFileDescriptor | 映射 FileDescriptor→RandomAccessFile 的只读替身（open/getFileDescriptor/close） | open(File, MODE_READ_ONLY)、getFileDescriptor、close 与 PfdHelper 配套可运行 | 写模式、共享内存、进程间传递、权限/路径异常语义不模拟 |
| android.system.Os | lseek/fstat/read 三方法基于同一 RandomAccessFile | SEEK_SET/CUR/END 定位、st_size 长度、顺序读与 EOF 行为 | 其它 syscall、Errno 具体错误码语义、并发偏移共享未覆盖 |
| android.system.OsConstants/ErrnoException/StructStat | 最小常量与数据类 | PfdHelper 编译与三方法调用契约 | 额外 errno/stat 字段不模拟 |
| androidx.annotation.NonNull | TYPE_USE 注解空实现 | 只影响编译标注 | 无运行时行为 |
| TS Buffer-backed SeekableByteSource + node:zlib Inflater（replay 侧） | 平台替身接口注入 | 与 Java 同 fixture 的条目读取/解压字节一致 | 非 harness 压缩算法（如加密/非 0/8 方法）未验 |

## 九阶段读数（2026-01-02 实测）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用既有栈结论，无新增 blockers |
| 2 闭包 | files=8 / totalLines=1251 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选；入口为 AndroidZipFile/AndroidZipEntry/PfdHelper |
| 4 边界 stub | manual-extractions 6 个平台类；javac 0 未解析 |
| 5 harness | 6 场景（entries/get/close、流读取、错误分支、PfdHelper、Wrapper 双分支、Entry 单元面） |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | src/epubZip.ts 782 行（8 文件读面等价物） |
| 8 重放 | 6 场景 / 62 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（62/62 项、6/6 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts 残留 0（扫描 1 文件） |

## 覆盖面（golden 断言点）

- `AndroidZipFile`：目录/STORED/DEFLATED/UTF-8 名等 5 条 central 目录解析、entries 克隆、getEntry 克隆独立性（改副本不改原件）、size、close 后 size/getEntry/entries 抛 IllegalStateException、非 zip 包 size()=0/entries()=null/getEntry()=null、坏本地头签名 ZipException、未知条目 NoSuchElementException。
- 流读取：STORED/DEFLATED 解压字节一致、单字节 read 路径、目录条目空流、unknown entry、close 后流。
- `PfdHelper`：length/readByte/read(buf,off,len)/skipBytes/getFilePointer/seek/readFully 与越界 EOFException。
- `ZipEntryWrapper`：JDK/Android 两分支的 isDirectory/getName/getSize；非法对象构造抛 RuntimeException（消息「使用了不支持的类」）。
- `ZipFileWrapper`：Android 分支 getName/getComment(上游 bug 返回 name)/entries 原始条目/getEntry 包装/getInputStream/close 传播 IllegalStateException；null 参数抛 RuntimeException；JDK ZipFile 分支条目/流/comment null 对拍。
- `AndroidZipEntry`：默认值与 -1 语义、setSize/setCompressedSize/setCrc/setMethod 合法值与越界 IllegalArgumentException、setExtra/getExtra（null/字节）、setComment、clone、isDirectory、toString、hashCode、nameLen>65535 抛错。

## 转写面（重要）

- 全转读面：上述 8 文件的公开行/方法；`AndroidZipEntry.setTime/getTime` 因默认时区 Calendar 依赖未转写（golden 不输出 getTime，setTime 为空操作）。
- `AndroidZipFile.getInputStream` 返回 `ByteStream`（readAll），对应 Java InputStream；`entries()` 返回条目数组，对应 Java Enumeration。
- `ZipFileWrapper.entries()` 返回底层条目（不套 ZipEntryWrapper），与上游一致；`getEntry(name)` 在缺失时返回包装 null 的 wrapper（`ZipEntryWrapper` 两参构造 allowNull）以复现上游 getEntry(missing) != null 语义。

## 差异登记

- TS `AndroidZipEntry.getTime()` 恒返 -1（时间转换未转写）；其余字段/校验逐项对齐上游。
- TS `ZipEntryWrapper`/`ZipFileWrapper` 构造器以类型检测合并 Java 重载；非法对象的判定与上游一致。
- TS `getZipEntry()/getAndroidZipEntry()` 不对错误分支抛 ClassCastException（未转写该缺陷路径，harness 未断言）。

## 与产品实现关系

证据基座切片：本 PR 不触碰 `entry/**`，旧 zip 实现与接线批统一处理（删除：无）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-zip-surface
node cases/epub-zip-surface/prepare.mjs --refs .tmp-work/refs/epub-zip-surface
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-zip-surface/closure --main .tmp-work/refs/epub-zip-surface/closure/Main.java --manual-extractions cases/epub-zip-surface/manual-extractions.json --out out/case/epub-zip-surface/golden --json
node --experimental-strip-types cases/epub-zip-surface/src/replay.ts > out/case/epub-zip-surface/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-zip-surface/golden.json --actual out/case/epub-zip-surface/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-zip-surface/golden.json | 1 | b9cafe424ec509b93e26a2e3892eb3ee4daee4b51f393877c65d44b6074bd8e9 |
| cases/epub-zip-surface/harness/Main.java | 372 | 4a4f974568f36a63e17890a1c24479a70bf4ec9755cd5bdbaad209bfb45f7356 |
| cases/epub-zip-surface/prepare.mjs | 55 | b8912a836be201d7d7b36160ab362fdd3ff0be0e828bc9989b7c561620c73466 |
| cases/epub-zip-surface/case.json | 119 | 31d2bfb2140b9d510d1bc582733188f9401a344cedc32a751d3e0cd00b01f325 |
| cases/epub-zip-surface/manual-extractions.json | 36 | 5eec8e3dfb0c154eeaff5d0e65d0d203dbb64e3cedc6eac4f36127619dc7a8b2 |
| cases/epub-zip-surface/src/epubZip.ts | 782 | 3f84461837c768bc439dafd94a69e68c3ee1694158f1f0ff2e260c05584d6289 |
| cases/epub-zip-surface/src/replay.ts | 292 | ad1e788c84c5fb525bfb982108d508d95764bd72975966edb38c70f3d3d1238f |

## 未验证项

- 构建/reachability 交由 Lead 攒批，本 PR 未执行。
- Zip64、加密 zip、分卷、非 0/8 压缩方法、注释/extra 解析细节未纳入场景；PFD 写模式与真 Android fd 语义不在替身可证面。