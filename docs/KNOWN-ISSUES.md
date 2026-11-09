# 已知问题

## 1. 覆盖安装同 bundleName 的其他构建会导致数据库初始化失败

**现象**：应用启动后书架为空，hilog 出现：

```
Legado: DbHelper init failed: StoreConfig is changed.
Legado: AppServices init failed: {"code":14800017}
Legado: loadReplaceRules failed: AppServices not initialized
```

**原因**：错误码 14800017 表示库文件已存在、但创建它时的 `StoreConfig` 与当前不一致。
典型触发：设备上曾装过**同 bundleName（`io.legato.kazusa`）**的其他构建
（例如社区移植版），它用不同配置建过 `legado.db`。

**已修**：`data/DbHelper.ets` 的 `openStore` 捕获 14800017，删除旧库后重建。
旧库对本应用本来就不可读，删除不损失可用数据。

**验证状态**：干净安装已验证正常；「覆盖安装」场景的恢复逻辑待真机复核。

## 2. 阅读器 / 书签路径未做真机自动化验证

导入本地书要经过系统文件选择器，无法用 `uitest` 自动化。
阅读页、书签面板、净化规则的实际生效需要人工导入一本书后验证。
