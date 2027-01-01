import { BookDomainRepository } from '../repository/BookDomainRepository';

/**
 * 上游 domain/usecase/RemoveBookGroupAssignmentUseCase.kt（12 行）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；Long -> number。委托目标 = domain/repository/BookDomainRepository
 * （已落地），不再内联最小端口。
 */
export class RemoveBookGroupAssignmentUseCase {
  private readonly bookRepository: BookDomainRepository;

  constructor(bookRepository: BookDomainRepository) {
    this.bookRepository = bookRepository;
  }

  /** 上游 suspend fun execute(groupId: Long) */
  async execute(groupId: number): Promise<void> {
    await this.bookRepository.removeGroupFromBooks(groupId);
  }
}
