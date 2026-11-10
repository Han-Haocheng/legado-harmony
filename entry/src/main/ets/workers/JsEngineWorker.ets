/**
 * J2 Worker 入口。
 *
 * 必须放在 entry/src/main/ets/workers/ 下：ArkTS 只把这个目录（含子目录）里的文件
 * 编译成 worker 模块并写进 modules.abc 的 entry/ets/... 记录；放在别的目录
 * （例如 service/jsengine/）编译不会报错，但运行时 createWorker 会报
 * "The worker file path is invalid"。
 *
 * 真正的逻辑在 service/jsengine/JsEngineWorkerMain.ets，这里只做入口转发。
 */
import { startJsEngineWorker } from '../service/jsengine/JsEngineWorkerMain';

startJsEngineWorker();
