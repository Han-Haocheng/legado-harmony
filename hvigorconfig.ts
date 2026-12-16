import { injectFlutterModules } from './include_flutter'

// Flutter module 节点注入（issue #511 B0 资产落位 (i)）：官方 includeNode 口径。
// 与 build-profile.json5 的 flutter_module 登记同时生效；插件缺失时本函数直接返回（见 include_flutter.ts）。
injectFlutterModules()
