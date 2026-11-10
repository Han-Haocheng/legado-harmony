/**
 * AnalyzeByRegex —— 上游 model/analyzeRule/AnalyzeByRegex.kt 的 TS 转写。
 */
export class AnalyzeByRegex {
  static getElement(res: string, regs: string[], index: number = 0): string[] | null {
    let vIndex = index;
    const regex = new RegExp(regs[vIndex]);
    const firstMatch = regex.exec(res);
    if (firstMatch === null) return null;
    if (vIndex + 1 === regs.length) {
      const info: string[] = [];
      for (let i = 0; i < firstMatch.length; i++) {
        info.push(firstMatch[i] === undefined ? '' : firstMatch[i]);
      }
      return info;
    }
    let result = '';
    const global = new RegExp(regs[vIndex], 'g');
    let m: RegExpExecArray | null;
    while ((m = global.exec(res)) !== null) {
      result += m[0];
      if (m.index === global.lastIndex) global.lastIndex++;
    }
    return AnalyzeByRegex.getElement(result, regs, ++vIndex);
  }

  static getElements(res: string, regs: string[], index: number = 0): string[][] {
    let vIndex = index;
    const regex = new RegExp(regs[vIndex]);
    if (regex.exec(res) === null) return [];
    if (vIndex + 1 === regs.length) {
      const books: string[][] = [];
      const global = new RegExp(regs[vIndex], 'g');
      let m: RegExpExecArray | null;
      while ((m = global.exec(res)) !== null) {
        const info: string[] = [];
        for (let i = 0; i < m.length; i++) info.push(m[i] === undefined ? '' : m[i]);
        books.push(info);
        if (m.index === global.lastIndex) global.lastIndex++;
      }
      return books;
    }
    let result = '';
    const global2 = new RegExp(regs[vIndex], 'g');
    let m2: RegExpExecArray | null;
    while ((m2 = global2.exec(res)) !== null) {
      result += m2[0];
      if (m2.index === global2.lastIndex) global2.lastIndex++;
    }
    return AnalyzeByRegex.getElements(result, regs, ++vIndex);
  }
}
