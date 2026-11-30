import { BookDao } from '../dao/BookDao';
import { AppStartupGateway } from '../../domain/gateway/AppStartupGateway';

/**
 * 启动期数据动作。上游：`app/src/main/java/io/legado/app/data/repository/AppStartupRepository.kt`（13 行）。
 *
 * 1:1 口径：类名、方法名、调用序列一致；上游构造参数是 `AppDatabase`，
 * 本端 `data/AppDatabase.ets` 只有静态 store 句柄、没有 `bookDao` 属性，故改为注入 `BookDao`。
 * TODO(依赖缺口)：产品如补 AppDatabase.bookDao 访问器，可改回注入 AppDatabase（当前直接注入 BookDao，行为等价）。
 *
 * 上游接口 `domain/gateway/AppStartupGateway`：本端 domain/gateway 下只有 BookKnowledgeGateway.ets，
 */
export class AppStartupRepository implements AppStartupGateway {
  private readonly bookDao: BookDao;

  constructor(bookDao: BookDao) {
    this.bookDao = bookDao;
  }

  /** 上游 override suspend fun deleteNotShelfBooks() */
  async deleteNotShelfBooks(): Promise<void> {
    await this.bookDao.deleteNotShelfBook();
  }
}
