// 上游 model/localBook/ImportChunks.kt（逐行对照）。
//
// 块事务内不吞异常：任一本抛错即让异常越过块事务边界（整块回滚），该块退回逐本无事务路径重放，
// 单本失败按本隔离计入错误数。

export function importInChunks<T>(
  items: T[],
  chunkSize: number,
  importOne: (item: T) => void,
  runChunkInTransaction: (block: () => void) => void,
  onImportError: (item: T, error: Error) => void,
): void {
  const chunkCount = Math.ceil(items.length / chunkSize);
  for (let c = 0; c < chunkCount; c++) {
    const chunk: T[] = items.slice(c * chunkSize, (c + 1) * chunkSize);
    let chunkFailed = false;
    try {
      runChunkInTransaction((): void => {
        for (let i = 0; i < chunk.length; i++) importOne(chunk[i]);
      });
    } catch (error) {
      chunkFailed = true;
    }
    if (chunkFailed) {
      for (let i = 0; i < chunk.length; i++) {
        const item = chunk[i];
        try {
          importOne(item);
        } catch (error) {
          onImportError(item, error as Error);
        }
      }
    }
  }
}
