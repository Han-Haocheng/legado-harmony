/** 书籍分组写入端口（上游 domain/repository/BookDomainRepository 的最小投影） */
export interface BookGroupAssignmentPort {
  /** 上游 removeGroupFromBooks(groupId)：把书从该分组移出 */
  removeGroupFromBooks(groupId: number): Promise<void>;
}

/**
 * 上游 domain/usecase/RemoveBookGroupAssignmentUseCase.kt（13 行）逐行复刻。
 *
 * 依赖方向：usecase → 端口接口，不直接摸 AppModule；AppModule 在 di 里做适配。
 */
export class RemoveBookGroupAssignmentUseCase {
  private readonly bookRepository: BookGroupAssignmentPort;

  constructor(bookRepository: BookGroupAssignmentPort) {
    this.bookRepository = bookRepository;
  }

  async execute(groupId: number): Promise<void> {
    await this.bookRepository.removeGroupFromBooks(groupId);
  }
}
