/**
 * cases/backup-restore-repository/stub-gateway.ts —— domain/gateway/BackupRestoreGateway.ets 的替身。
 *
 * 产品仓储写的是 `implements BackupRestoreGateway`；implements 子句在类型擦除后不留运行时引用，
 * 这里只需让 import 说明符能解析（导出同名绑定即可）。端口声明本身由 B 类结构断言覆盖。
 */
export const BackupRestoreGateway = {};
