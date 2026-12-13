# 构建说明（HarmonyOS 7 / API 26）

本工程是 **纯命令行构建**，不依赖 DevEco Studio（DevEco 只有 Windows/macOS 版）。

## 1. 环境要求

| 组件 | 版本 | 说明 |
| --- | --- | --- |
| OpenHarmony SDK | 7.0-Release，API **26** | 公开下载，见下 |
| hvigor | 6.26.x（实测 6.26.9） | 从华为 npm 源取 |
| Node.js | ≥ 18（实测 26） | 系统 node 即可 |
| JDK | 不强制 | 只有签名工具链需要 |

另需 `curl`、`tar`、`node`（安装 ohpm 依赖，见 §4）。

## 2. 安装 SDK

```bash
mkdir -p .ohos-sdk && cd .ohos-sdk
curl -LO https://repo.huaweicloud.com/openharmony/os/7.0-Release/ohos-sdk-windows_linux-public.tar.gz
curl -LO https://repo.huaweicloud.com/openharmony/os/7.0-Release/ohos-sdk-windows_linux-public.tar.gz.sha256
sha256sum -c ohos-sdk-windows_linux-public.tar.gz.sha256

tar xzf ohos-sdk-windows_linux-public.tar.gz --wildcards 'ohos-sdk/linux/*'
mkdir -p linux && cd ohos-sdk/linux
for z in *.zip; do unzip -q "$z" -d ../../linux; done
```

**目录必须是版本号子目录**，否则 hvigor 报 `00308018 SDK management mode has changed`：

```
.ohos-sdk/linux/26.0.0/{ets,js,native,toolchains,previewer}
```

## 3. 安装 hvigor

```bash
mkdir -p .ohos-tools && cd .ohos-tools
curl -sSLO "https://repo.harmonyos.com/npm/@ohos/hvigor/-/@ohos/hvigor-6.26.9.tgz"
curl -sSLO "https://repo.harmonyos.com/npm/@ohos/hvigor-ohos-plugin/-/@ohos/hvigor-ohos-plugin-6.26.9.tgz"
mkdir -p node_modules/@ohos/hvigor node_modules/@ohos/hvigor-ohos-plugin
tar xzf hvigor-6.26.9.tgz -C node_modules/@ohos/hvigor --strip-components=1
tar xzf @ohos/hvigor-ohos-plugin-6.26.9.tgz -C node_modules/@ohos/hvigor-ohos-plugin --strip-components=1
```

## 4. 依赖安装

`entry/oh-package.json5` 声明了 11 个 ohpm 依赖（书源规则引擎用的 CSS 选择器 / HTML DOM 栈）。依赖目录
`entry/oh_modules` 被 `.gitignore` 里的 `**/oh_modules` 忽略、**不入库**，所以全新 checkout
在构建前必须先装依赖。

本机没有 ohpm CLI 时，用脚本代替 `ohpm install`：

```bash
bash scripts/setup-deps.sh          # 首次安装或补装；已装且版本一致则跳过
bash scripts/setup-deps.sh --force  # 忽略已装目录与 HAR 缓存，全部重装
```

脚本流程：

1. 从 `entry/oh-package.json5` 的 `dependencies` 读取包名和版本（只接受精确版本，如 `5.1.0`）；
2. 从 `https://ohpm.openharmony.cn/ohpm/<name>/-/<basename>-<version>.har` 下载 HAR——registry 会 302
   到 CDN，脚本用 `curl -L` 跟随；HAR 缓存到 `${XDG_CACHE_HOME:-$HOME/.cache}/legado-ohpm-har`
   （可用 `OHPM_CACHE_DIR` 覆盖；默认目录不可写时自动回退到 `${TMPDIR:-/tmp}/legado-ohpm-har`），
   同一版本不重复下载；
3. 解包 `package/` 到 `entry/oh_modules/<name>`，作用域包落到 `@scope/` 下；
4. 如果包内没有 `oh-package.json5`（npm 镜像来的 HAR 只有 `package.json`），从 `package.json` 生成一份，
   字段为 `name/version/description/main(module||main)/types/license/dependencies`。hvigor 的
   `GeneratePkgContextInfo` **只认 `oh-package.json5`**，缺了会在编译期报
   `Failed to resolve OhmUrl ... imported by ...`；
5. 逐个校验版本、`main` 入口文件和 `oh-package.json5` 存在；任一失败以非零码退出，错误信息带包名和
   HTTP 状态码。

前置条件：`curl`、`tar`、`node ≥ 18`，能访问 `ohpm.openharmony.cn`。脚本是幂等的，可反复执行；
装完无需再跑 `ohpm install`。

**为什么依赖不入库**：11 个包合计约 478 个文件 / 6.6 MB，基本都是上游 npm、ohpm 发布物（含 `.d.ts.map`、
README、多份构建产物），提交进仓库只会带来噪声 diff，而公开 registry 上的同一版本可以精确复现。
脚本补写的 `oh-package.json5` 也属于安装产物，不单独入库。

**装一次要多久**：本机（Linux + 国内网络）冷装（无 HAR 缓存）约 **3 秒**（实测 2.4–5 s 墙钟，
取决于网络）；已装好后重跑约 0.7 秒（全部跳过）；`--force` 全量重装约 3 秒。占用约 6.6 MB。

## 5. 构建

首次构建、或删过 `entry/oh_modules` 之后，先执行 §4 的依赖安装。

```bash
scripts/build.sh                    # main 包，debug
scripts/build.sh release            # main 包，release
scripts/build.sh --source=main      # 同上（--source 默认 main）
scripts/build.sh debug --source=subtree   # subtree 包：@legado/jsengine HAR
```

脚本等价于：

```bash
cd harmony
OHOS_BASE_SDK_HOME=<repo>/.ohos-sdk/linux \
NODE_HOME=/usr/bin \
NODE_PATH=<repo>/.ohos-tools/node_modules \
node <repo>/.ohos-tools/node_modules/@ohos/hvigor/bin/hvigor.js \
  --mode module -p product=default -p buildMode=debug assembleHap --no-daemon
```

### 双包（issue #194）

`build.sh` 一条命令打两种包，用 `--source=<main|subtree>` 选择（默认 main）；版本号一律从
`AppScope/app.json5` 现读，不写死，短 sha 取当前 HEAD。

**main 包**（应用包，流程与旧版完全一致）：

- hvigor `assembleHap`（product=default，debug/release 由第一个位置参数选择）；
- 产物一（旧名保留，装机链 `device-check.sh` / `l3-install.sh` 默认值不变）：
  `entry/build/default/outputs/default/entry-default-unsigned.hap`
- 产物二（带来源名副本，仅额外复制，不替代旧名）：
  `out/legado-<versionName>-main-<短sha>.hap`（如 `out/legado-3.26.47-main-2989291.hap`）。

**subtree 包**（库包，`@legado/jsengine` HAR，unsigned——HAR 是库不是应用，不签名不安装不上设备）：

- `git subtree split --prefix=lib/quickjs` 拆出模块子树（完整历史含
  `libs/arm64-v8a/libquickjsbridge.so`）→ 临时 worktree → 生成项目级 build-profile →
  hvigor `assembleHar` → 清理临时分支与 worktree；
- 产物：`out/legado-jsengine-<versionName>-subtree-<短sha>.har`
  （如 `out/legado-jsengine-3.26.47-subtree-2989291.har`）；
- 包名 `@legado/jsengine`，导出面与 `lib/quickjs/Index.ets` 一致；消费方
  `entry/oh-package.json5`（`file:../lib/quickjs`）不受影响。

签名与安装口径不变：两种包都出 unsigned 产物，签名安装走 §6 与「本地签名（自动化）」；HAR 不进装机链。

## 6. 签名

工程不带 `signingConfigs`，产出的是**未签名 HAP**，不能直接安装。两条路：

- 小白安装助手（读设备 UDID 自动申请 Profile 并签名安装）
- DevEco Studio 打开工程 → Project Structure → Signing Configs → 自动生成签名

## 7. 已知构建坑

| 报错 | 原因 | 处理 |
| --- | --- | --- |
| `00308018 SDK management mode has changed` | SDK 组件没放在 `<version>/` 子目录 | 见 §2 目录结构 |
| `00306042 Specification Limit Violation` | API ≥ 26 的 SDK 版本号必须写成字符串 | `compileSdkVersion: "26.0.0"` |
| `00303060` syscap 交集为空 | `deviceTypes` 写了 `phone` | OpenHarmony SDK 只认 `default/tablet/2in1/tv/wearable/liteWearable` |
| `Failed to resolve OhmUrl ... imported by ...` | 依赖包只有 `package.json`、缺 `oh-package.json5`，hvigor 不收录 | `bash scripts/setup-deps.sh --force` 重装（见 §4） |

## 本地签名（自动化）

HAP 需要签名才能安装。除了用 HoKit 图形界面，也可以直接用 SDK 自带的
`hap-sign-tool.jar` 命令行签名——所需材料 HoKit 已经准备在本机：

| 材料 | 位置 |
| --- | --- |
| keystore（私钥） | HoKit 应用包内 `assets/tools/sign/store/ho-kit.p12`，别名 `hokit` |
| 证书链 | `~/.config/ho-kit/sign/certs/hokit_debug_<账号ID>_<有效期>.cer`（根/中间/叶子三张） |
| 授权文件 | `~/.config/ho-kit/sign/provisions/<bundleName>_<账号ID>_<hash>.p7b` |

签名命令：

```bash
java -jar <hap-sign-tool.jar> sign-app \
  -keyAlias hokit -keyPwd <pwd> -keystorePwd <pwd> \
  -signCode 1 -signAlg SHA256withECDSA -mode localSign \
  -appCertFile <证书链.cer> -profileFile <授权.p7b> -keystoreFile <ho-kit.p12> \
  -inFile <unsigned.hap> -outFile <signed.hap>
```

注意：keystore 里的自签证书和 `.cer` 里的叶子证书**公钥相同、指纹不同**（前者是本地自签，
后者是 AGC 用同一把公钥签发的），所以必须用 `.cer` 而不是 p12 里的证书去签。
