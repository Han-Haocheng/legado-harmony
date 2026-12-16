import { appTasks } from '@ohos/hvigor-ohos-plugin';
import { flutterPlugins } from './include_flutter';

// Flutter 集成（issue #511 B0）：工具链缺失时 flutterPlugins() 返回空数组，ArkTS 侧照常可构建。
export default {
  system: appTasks,
  plugins: flutterPlugins()
}
