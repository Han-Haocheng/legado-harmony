import { BookDomainRepository } from '../repository/BookDomainRepository';
import { BookGroupAssignment } from '../model/BookGroupAssignment';

/**
 * 上游 domain/usecase/UpdateBooksGroupUseCase.kt（25 行）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；(Long) -> Long -> (group: number) => number；
 * Set<String> 在仓库边界转成 string[]（本端 BookDomainRepository 的数组签名）。
 *
 * 两处照抄上游的行为：
 *  1. bookUrls 为空直接返回，不查库、不调 transform；
 *  2. 只提交 group 真的变了的行（transform 后仍等于原值就丢弃），与上游 mapNotNull 一致；
 *     bookUrls 非空时 updateBookGroups 仍会被调用（即便变更列表为空，如上游）。
 */
export class UpdateBooksGroupUseCase {
  private readonly bookRepository: BookDomainRepository;

  constructor(bookRepository: BookDomainRepository) {
    this.bookRepository = bookRepository;
  }

  /** 上游 suspend fun replaceGroup(bookUrls: Set<String>, groupId: Long) */
  async replaceGroup(bookUrls: Set<string>, groupId: number): Promise<void> {
    await this.updateGroups(bookUrls, (_group: number): number => groupId);
  }

  /** 上游 suspend fun updateGroups(bookUrls: Set<String>, transform: (Long) -> Long) */
  async updateGroups(bookUrls: Set<string>, transform: (group: number) => number): Promise<void> {
    if (bookUrls.size === 0) {
      return;
    }
    const assignments: BookGroupAssignment[] =
      await this.bookRepository.getBookGroupAssignments(Array.from(bookUrls));
    const updateGroups: BookGroupAssignment[] = [];
    for (let i: number = 0; i < assignments.length; i++) {
      const book: BookGroupAssignment = assignments[i];
      const targetGroup: number = transform(book.group);
      if (targetGroup === book.group) {
        continue;
      }
      updateGroups.push(new BookGroupAssignment(book.bookUrl, targetGroup));
    }
    await this.bookRepository.updateBookGroups(updateGroups);
  }
}
