/**
 * 换源迁移开关。上游：`app/src/main/java/io/legado/app/domain/usecase/ChangeBookSourceUseCase.kt`
 * 里的 `ChangeSourceMigrationOptions`；9 个开关顺序与默认值逐字对齐。
 *
 * 落点（2026-12-16 前后端解耦第一步）：原定义在 `ui/book/info/BookInfoContract.ets`，
 * 但数据层 / 领域层有 5 处引用（ChangeSourceSettingsRepository / ChangeSourceSettingsGateway /
 * BookMigration / ChangeBookSourceUseCase / ResolveBookshelfConflictUseCase），形成反向依赖；
 * 按上游落点迁到 domain/model，成为该类型的唯一真源。
 */
export class ChangeSourceMigrationOptions {
  migrateChapters: boolean = true;
  migrateReadingProgress: boolean = true;
  migrateGroup: boolean = true;
  migrateCover: boolean = true;
  migrateCategory: boolean = true;
  migrateRemark: boolean = true;
  migrateAuthor: boolean = true;
  migrateReadConfig: boolean = true;
  deleteDownloadedChapters: boolean = false;

  copyOf(): ChangeSourceMigrationOptions {
    const next: ChangeSourceMigrationOptions = new ChangeSourceMigrationOptions();
    next.migrateChapters = this.migrateChapters;
    next.migrateReadingProgress = this.migrateReadingProgress;
    next.migrateGroup = this.migrateGroup;
    next.migrateCover = this.migrateCover;
    next.migrateCategory = this.migrateCategory;
    next.migrateRemark = this.migrateRemark;
    next.migrateAuthor = this.migrateAuthor;
    next.migrateReadConfig = this.migrateReadConfig;
    next.deleteDownloadedChapters = this.deleteDownloadedChapters;
    return next;
  }
}
