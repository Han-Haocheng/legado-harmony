/** 书的分组归属（上游 BookDomainRepository.getBookGroupAssignments 的元素） */
export interface BookGroupAssignmentView {
  bookUrl: string;
  group: number;
}

/** 书籍分组写入端口（上游 domain/repository/BookDomainRepository 的最小投影） */
export interface BookGroupUpdatePort {
  getBookGroupAssignments(bookUrls: Set<string>): Promise<BookGroupAssignmentView[]>;
  updateBookGroups(items: BookGroupAssignmentView[]): Promise<void>;
}

/**
 * 上游 domain/usecase/UpdateBooksGroupUseCase.kt（26 行）逐行复刻。
 *
 * 两处照抄上游的行为：
 *  1. bookUrls 为空直接返回，不查库；
 *  2. 只提交 group 真的变了的行（transform 后仍等于原值就丢弃），与上游 mapNotNull 一致。
 */
export class UpdateBooksGroupUseCase {
  private readonly bookRepository: BookGroupUpdatePort;

  constructor(bookRepository: BookGroupUpdatePort) {
    this.bookRepository = bookRepository;
  }

  async replaceGroup(bookUrls: Set<string>, groupId: number): Promise<void> {
    await this.updateGroups(bookUrls, (_group: number): number => groupId);
  }

  async updateGroups(bookUrls: Set<string>, transform: (group: number) => number): Promise<void> {
    if (bookUrls.size === 0) {
      return;
    }
    const assignments: BookGroupAssignmentView[] =
      await this.bookRepository.getBookGroupAssignments(bookUrls);
    const changed: BookGroupAssignmentView[] = [];
    for (const assignment of assignments) {
      const targetGroup: number = transform(assignment.group);
      if (targetGroup === assignment.group) {
        continue;
      }
      const updated: BookGroupAssignmentView = { bookUrl: assignment.bookUrl, group: targetGroup };
      changed.push(updated);
    }
    await this.bookRepository.updateBookGroups(changed);
  }
}
