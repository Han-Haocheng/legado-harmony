/*
 * include_flutter.ts —— 仓根 Flutter 集成入口（issue #511 B0，唯一入口）。
 *
 * 上游官方样例（flutter_tools/templates/module/ohos/hvigor_plugin/include_flutter.ts.tmpl）在宿主侧只做两件事：
 *   1. flutterHvigorPlugin(getFlutterProjectPath(), 1)  -> app overrides + entry 依赖注入
 *   2. injectNativeModules(__dirname, getFlutterProjectPath(), 1) -> hvigorconfig includeNode('flutter_module')
 * 本仓同形；差异只有一处：**工具链缺失时降级为「无 Flutter 集成」而不是构建报错**——
 * 这样没有 flutter 工具链的机器/CI 仍能跑 ArkTS 侧的 hvigor 门禁（Flutter 资产由 build.sh 的后置断言兜底）。
 */

import fs from 'fs'
import path from 'path'
import type { HvigorPlugin } from '@ohos/hvigor'

interface FlutterPluginModule {
  flutterHvigorPlugin(flutterProjectPath: string, flutterProjectType?: number): HvigorPlugin
  injectNativeModules(nativeProjectPath: string, flutterProjectPath: string, flutterProjectType?: number): void
}

/** flutter module 工程根（含 .ohos/）；本仓固定为 <repo>/flutter_module，可用 LEGADO_FLUTTER_MODULE_PATH 覆盖 */
export function getFlutterProjectPath(): string {
  return process.env.LEGADO_FLUTTER_MODULE_PATH ?? path.join(__dirname, 'flutter_module')
}

/** flutter-hvigor-plugin 目录（本机工具链内，由 build.sh 软链到 node_modules/flutter-hvigor-plugin） */
function pluginRoot(): string | null {
  const candidates: string[] = []
  if (process.env.FLUTTER_HVIGOR_PLUGIN) {
    candidates.push(process.env.FLUTTER_HVIGOR_PLUGIN)
  }
  candidates.push(path.join(__dirname, 'node_modules', 'flutter-hvigor-plugin'))
  for (const candidate of candidates) {
    if (fs.existsSync(path.join(candidate, 'index.ts'))) {
      return candidate
    }
  }
  return null
}

function loadPlugin(): FlutterPluginModule | null {
  const root = pluginRoot()
  if (root === null) {
    console.warn('[legado] flutter-hvigor-plugin 缺失：跳过 Flutter 集成（ArkTS 侧仍可构建）')
    return null
  }
  try {
    // eslint-disable-next-line @typescript-eslint/no-var-requires
    return require(root) as FlutterPluginModule
  } catch (error) {
    console.warn('[legado] flutter-hvigor-plugin 加载失败：' + String(error))
    return null
  }
}

/** hvigorfile.ts 的 plugins 数组（工具链缺失时为空数组） */
export function flutterPlugins(): HvigorPlugin[] {
  const plugin = loadPlugin()
  if (plugin === null) {
    return []
  }
  return [plugin.flutterHvigorPlugin(getFlutterProjectPath(), 1)]
}

/** hvigorconfig.ts：把 flutter_module 节点注入 hvigor 模块图（官方 includeNode 口径） */
export function injectFlutterModules(): void {
  const plugin = loadPlugin()
  if (plugin === null) {
    return
  }
  plugin.injectNativeModules(__dirname, getFlutterProjectPath(), 1)
}
