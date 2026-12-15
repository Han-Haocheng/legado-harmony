# engine-registry-wiring —— #407 朗读引擎通道接线证据

被测物（产品真身）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/help/audio/TtsEnginePort.ets` | 注册表两槽位（`registerShell`/`createShell`、`registerPlatform`/`createPlatform`）与不可用原因出口 |
| `entry/src/main/ets/help/audio/SystemTtsEngine.ets` | 系统外壳；`create()` 只读平台槽位 |
| `entry/src/main/ets/help/audio/TTS.ets` | 通用入口；初始化走 `createShell()` |
| `entry/src/main/ets/service/audio/TTSReadAloudService.ets` | 朗读服务；初始化走 `createShell()` |
| `entry/src/main/ets/entryability/EntryAbility.ets` | 启动装配行：`registerShell(() => new SystemTtsEngine())` |

## 证据边界（不许夸大）

- **无 golden / 无 fidelity**：本 case 断言的是**接线契约**（注册点、装配点、直连归零、显式报原因），
  不是实现等价。上游 legado-with-MD3 没有「引擎注册表」对应物（Android 直接用平台自带 `TextToSpeech`），
  因此不存在可与上游逐字对拍的产物，本 case 不产 golden。
- **断言是源级读 + 结构比对**：`verify.mjs` 去注释后匹配锚点与调用点计数，**不执行产品 .ets**，
  也不证明 ArkTS 运行时行为等价（PIPELINE 硬性规则 8）。
- **运行时发声未验证**：本构建 SDK（OpenHarmony 26.0.0）无系统语音合成 API，
  `capability().available` 恒为 `false` 且 `reason` 写明原因是**预期行为**；有声链路需 HMS SDK 或
  云端/HTTP 引擎落地后另行点检。
- **设备项未验证**：本 PR 只保证编译、构建与静态读数，未做模拟器/真机点检。
- **未验证项**：端口形态边界（引擎自带播放 / 合成落盘）是**只读结论**，未改接口语义、未新增字段。

## 复现

```bash
node cases/engine-registry-wiring/verify.mjs          # 人读（逐项 PASS/FAIL）
node cases/engine-registry-wiring/verify.mjs --json   # 机读
node scripts/gate-harmony-slice.mjs --changed --json  # 切片门禁（含 conventions）
```

判据：`verify.mjs` 退出码 0 且 `passed=17 / failed=0 / scenarios=5`；门禁 `pass=true`、`fail=0`、`skip=0`。
全量构建复现（任务书口径）：`DEVECO_SDK_HOME=/opt/deveco-sdk bash scripts/build.sh` → rc=0、ERROR 0。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/engine-registry-wiring/verify.mjs` | `09a05d5970fd7ac5c85dfa43f046f1e3542cb2fb5536299ed71de83a125cac31` |
| `cases/engine-registry-wiring/case.json` | `b41105c0184b455d0759bada238c57403deffb48f5a0b219640b0d238dae0c18` |
| `entry/src/main/ets/help/audio/TtsEnginePort.ets` | `02f6aab8313c3ef1c80bbc30e775cb71c56d87d0b8d24a60976ee61d1558b7c7` |
| `entry/src/main/ets/help/audio/SystemTtsEngine.ets` | `42493ca984bba272c8157dcaaeb34eba466f7a30301b91d3b4c7579ffd983419` |
| `entry/src/main/ets/help/audio/TTS.ets` | `c27721c679c3b5bcf922c354c4f1e09b1691d52498b53997b321073dccad77e0` |
| `entry/src/main/ets/service/audio/TTSReadAloudService.ets` | `d9e8d56b2625720a21bc123ae9546e152355318b0e3f10274564ed917977372a` |
| `entry/src/main/ets/entryability/EntryAbility.ets` | `693ec6a57fd20e6d2335220b70920bbc1282a58dd76bd365f303ce2ab9cc031e` |

上表锁的是**被测物与 harness 本体**：产物改动即哈希变化，便于复核。复验方式：重跑上方命令并重算 `sha256sum`。

## 断言结构（5 场景 17 项）

| 场景 | 断言内容 |
|---|---|
| s1 装配注册 | `EntryAbility.onCreate` 出现 `TtsEngineRegistry.registerShell(() => new SystemTtsEngine())` |
| s2 两处装配点 | `createShell()` 恰好 2 处；两处直连 `new SystemTtsEngine()` 归零 |
| s3 两槽位不递归 | 注册表 shell / platform 槽位分开；`SystemTtsEngine.create()` 只读 `createPlatform()` |
| s4 显式报原因 | 两处在 `createShell()` 为 null 时经 `unavailableReasonText()` 报出原因，不静默回落 |
| s5 端口形态边界 | 端口只承载「文本→平台发声」；「引擎自带播放」「合成落盘」记为未覆盖 |

## 未覆盖（登记，不阻塞）

- 运行时发声与音色目录枚举（需平台实现）。
- 设备点检（模拟器/真机），归 device 角色。
- 百度路线 A/B 所需的端口扩展（另立接口），不在本卡写域。
