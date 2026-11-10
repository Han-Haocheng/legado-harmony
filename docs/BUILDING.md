# 构建说明（HarmonyOS 7 / API 26）

本工程是 **纯命令行构建**，不依赖 DevEco Studio（DevEco 只有 Windows/macOS 版）。

## 1. 环境要求

| 组件 | 版本 | 说明 |
| --- | --- | --- |
| OpenHarmony SDK | 7.0-Release，API **26** | 公开下载，见下 |
| hvigor | 6.26.x（实测 6.26.9） | 从华为 npm 源取 |
| Node.js | ≥ 18（实测 26） | 系统 node 即可 |
| JDK | 不强制 | 只有签名工具链需要 |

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

## 4. 构建

```bash
harmony/scripts/build.sh          # debug
harmony/scripts/build.sh release  # release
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

产物：`harmony/entry/build/default/outputs/default/entry-default-unsigned.hap`

## 5. 签名

工程不带 `signingConfigs`，产出的是**未签名 HAP**，不能直接安装。两条路：

- 小白安装助手（读设备 UDID 自动申请 Profile 并签名安装）
- DevEco Studio 打开工程 → Project Structure → Signing Configs → 自动生成签名

## 6. 已知构建坑

| 报错 | 原因 | 处理 |
| --- | --- | --- |
| `00308018 SDK management mode has changed` | SDK 组件没放在 `<version>/` 子目录 | 见 §2 目录结构 |
| `00306042 Specification Limit Violation` | API ≥ 26 的 SDK 版本号必须写成字符串 | `compileSdkVersion: "26.0.0"` |
| `00303060` syscap 交集为空 | `deviceTypes` 写了 `phone` | OpenHarmony SDK 只认 `default/tablet/2in1/tv/wearable/liteWearable` |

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
