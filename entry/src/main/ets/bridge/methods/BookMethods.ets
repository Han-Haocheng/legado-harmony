/*
 * methods/BookMethods.ets —— 书籍管理 / 导入 1 点（issue #571 批 1c，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §书籍管理 / 导入 / 详情编辑）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `remoteServer.list` | `limit?,cursor?` | `{items:[{id,name,type,config,sortNumber}],total,nextCursor}` | `AppModule.remoteBookRepository.flowServers()`（同 `ui/book/import/RemoteBookScreen.ets:67`） | `data/repository/RemoteBookRepository.kt:141-143`（flowServers → `serverDao.observeAll()`）+ `data/dao/ServerDao.kt:10-11`（observeAll，ORDER BY sortNumber）+ `data/entities/Server.kt:16-23` |
 *
 * 纯投影：只读 servers 台账，不写任何数据。行内 `config` 为 WebDAV 配置 JSON（含凭据），
 * 与 doc 的 `Server[]` 实体返回类型对齐；Flutter 侧不得直接显示/回显（同批 1b `cloudTts.list` 口径）。
 */

import { AppModule } from '../../di/AppModule';
import { Server } from '../../data/entities/Server';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function serverRow(server: Server): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', server.id);
  row.set('name', server.name);
  row.set('type', server.type);
  row.set('config', server.config);
  row.set('sortNumber', server.sortNumber);
  return row;
}

async function runRemoteServerList(params: BusMap): Promise<BusMap> {
  const servers: Server[] = await AppModule.remoteBookRepository.flowServers();
  const rows: Array<Object> = [];
  for (let i = 0; i < servers.length; i++) {
    rows.push(serverRow(servers[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class RemoteServerListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRemoteServerList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function bookMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'remoteServer.list', params: 'limit:int?, cursor:string?', returns: 'object(items:Server[],total,nextCursor)', handler: new RemoteServerListHandler() }
  ];
}
