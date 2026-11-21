# domain/usecase 挂起清单（一行转发的 gateway 薄壳）

判定口径：这些类的方法体是「一行转发到 gateway」，价值全在接口隔离；跳过 gateway 层时它们没有落点，因此挂起。
任何一个功能要做时，按下面的 gateway 名直接查到该翻哪个文件。

| 文件 | 行数 | 依赖 gateway | 备注 |
|---|---|---|---|
| domain/usecase/BookSourceCheckUseCases.kt | 9 | BookSourceCheckGateway |  |
| domain/usecase/SaveSearchBooksUseCase.kt | 12 | (无 gateway，依赖其它层) |  |
| domain/usecase/ShrinkDatabaseUseCase.kt | 12 | DatabaseMaintenanceGateway |  |
| domain/usecase/AppStartupMaintenanceUseCase.kt | 13 | AppStartupGateway |  |
| domain/usecase/UploadReadingProgressUseCase.kt | 14 | ReadingProgressGateway |  |
| domain/usecase/BackupRestoreUseCase.kt | 16 | BackupRestoreGateway |  |
| domain/usecase/ClearBookCacheUseCase.kt | 22 | BookCacheCleanupGateway |  |
| domain/usecase/GetReadingProgressUseCase.kt | 27 | ReadingProgressGateway |  |
| domain/usecase/CacheBookChaptersUseCase.kt | 37 | BookCacheDownloadGateway |  |
| domain/usecase/CoverAlbumUseCase.kt | 39 | CoverAlbumGateway |  |
| domain/usecase/AddToBookshelfUseCase.kt | 42 | (无 gateway，依赖其它层) | 另依赖 service/help |
| domain/usecase/WebDavBackupUseCase.kt | 42 | WebDavBackupGateway |  |
| domain/usecase/GetChapterContentUseCase.kt | 59 | (无 gateway，依赖其它层) |  |
| domain/usecase/RefreshTocUseCase.kt | 64 | (无 gateway，依赖其它层) | 另依赖 service/help |
| domain/usecase/SyncHttpTtsCatalogUseCase.kt | 67 | (无 gateway，依赖其它层) |  |
| domain/usecase/FindBookshelfConflictUseCase.kt | 71 | (无 gateway，依赖其它层) |  |
| domain/usecase/SaveBookContentProcessUseCase.kt | 72 | BookContentProcessGateway |  |
| domain/usecase/ExportBookshelfUseCase.kt | 80 | (无 gateway，依赖其它层) |  |
| domain/usecase/AddBookUseCase.kt | 81 | OtherSettingsGateway |  |
| domain/usecase/ExploreBooksUseCase.kt | 85 | ExploreBooksGateway |  |
| domain/usecase/AnalyzeChapterSpeechUseCase.kt | 98 | ChapterSpeechGateway | 另依赖 service/help |
| domain/usecase/SyncReadAloudVoicesUseCase.kt | 104 | ReadAloudVoiceGateway |  |
| domain/usecase/ResolveLocalSpeakersUseCase.kt | 107 | BookKnowledgeGateway | 另依赖 service/help |
| domain/usecase/ImportBookshelfUseCase.kt | 111 | DownloadCacheSettingsGateway | 另依赖 service/help |
| domain/usecase/BookMigration.kt | 118 | (无 gateway，依赖其它层) | 另依赖 service/help |
| domain/usecase/SaveMarkingUseCase.kt | 148 | BookMarkingGateway |  |
| domain/usecase/ChangeBookSourceUseCase.kt | 250 | OtherSettingsGateway | 另依赖 service/help |
| domain/usecase/ChangeSourceSearchUseCase.kt | 380 | BookSearchGateway | 另依赖 service/help |
| domain/usecase/SearchBooksUseCase.kt | 399 | BookSearchGateway |  |

共 29 个。
