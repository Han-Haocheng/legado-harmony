/**
 * case-product-pin.mjs —— case 产品依赖显式钉（#459）的**唯一**断言实现。
 *
 * 判据主源 = scripts/check-case-pin-drift.mjs 头部注释（钉形①：成对 ['<产品路径>', '<64 位 sha256>']，
 * 路径一行、sha 下一行的跨行写法）。本模块只把「钉值是否仍等于产品真身」做成 fail-closed 断言，
 * 供各 case 的 prepare.mjs 调用；**判据不在这里另立一套**，也不替任何 case 决定钉值 ——
 * 钉值只在产品文件真变了以后按上游口径刷新。
 *
 * 为什么只此一份：4 个 case 若各写一份同形态的循环，就是同一判据的第二份实现（AGENTS.md §5.1），
 * check-no-dup 也会把它记成新族。case 侧只提供数据（产品路径 / 钉值 / 镜像路径）。
 *
 * 调用：
 *   assertProductPins({
 *     selfRoot: resolve(caseDir, "../.."),     // 本仓根（产品真身所在）
 *     caseDir,                                 // case 目录（镜像文件所在）
 *     pins: [['<产品路径>', '<64 位 sha>'], …],
 *     mirrors: { '<产品路径>': 'src/xxx.ts' },  // 可选：与产品真身逐字节相同的 case 镜像
 *     fail,                                    // 可选：调用方自己的 fail(msg)；缺省打印并 exit 2
 *   });
 *
 * 断言三条（任一不满足即 fail-closed）：① 产品文件存在；② 产品文件 sha256 == 钉值；
 * ③ 有镜像时镜像 sha256 == 同一条钉值（镜像与产品真身必须逐字节相同）。
 */
import { createHash } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const sha256Of = (abs) => createHash('sha256').update(readFileSync(abs)).digest('hex');

export function assertProductPins({ selfRoot, caseDir, pins, mirrors, fail }) {
  const bail = fail ?? ((msg) => { process.stderr.write('case-product-pin: ' + msg + '\n'); process.exit(2); });
  const mirrorOf = mirrors ?? {};
  if (!Array.isArray(pins) || pins.length === 0) {
    bail('pins 为空：至少要钉一处产品依赖');
    return;
  }
  for (const [rel, want] of pins) {
    const abs = resolve(selfRoot, rel);
    if (!existsSync(abs)) {
      bail('产品文件缺失（结构化声明的依赖不存在）：' + rel);
      continue;
    }
    const got = sha256Of(abs);
    if (got !== want) {
      bail('产品文件已变（钉值过期）：' + rel + ' 实际 ' + got + ' 期望 ' + want);
      continue;
    }
    const mirror = mirrorOf[rel];
    if (mirror === undefined) continue;
    const mirrorAbs = resolve(caseDir, mirror);
    if (!existsSync(mirrorAbs)) {
      bail('case 镜像缺失：' + mirror);
      continue;
    }
    if (sha256Of(mirrorAbs) !== want) {
      bail('镜像与产品真身不一致：' + mirror + '（应等于产品 sha ' + want + '）');
    }
  }
}
