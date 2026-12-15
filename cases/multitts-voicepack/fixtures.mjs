// fixture 物化：仓内 fixture 存成 `<name>.yaml.fixture`，避免 CI 的 `git ls-files '*.yaml'` 用 pyyaml 解析它们
// （MultiTTS 的 `!!` 全局标签对通用解析器就是非法输入——这正是本端手写解析器的理由；CI 那条是 Issue Forms/workflow 的守卫）。
// 物化产物落 out/case/multitts-voicepack/fixtures/<dir>/<name>.yaml（不入库），解析链只读它。
import { copyFileSync, existsSync, mkdirSync, readdirSync, statSync } from 'node:fs';
import { join, resolve } from 'node:path';

export const CASE_DIR = resolve(import.meta.dirname);
export const REPO_ROOT = resolve(CASE_DIR, '..', '..');
export const SRC_ROOT = join(CASE_DIR, 'fixtures');
export const OUT_ROOT = join(REPO_ROOT, 'out', 'case', 'multitts-voicepack', 'fixtures');

/** 把 fixtures 下的 .yaml.fixture 物化成 out 下的真名 yaml；返回落点。 */
export function materializeFixtures() {
  mkdirSync(OUT_ROOT, { recursive: true });
  let copied = 0;
  for (const dir of readdirSync(SRC_ROOT)) {
    const src = join(SRC_ROOT, dir);
    if (!statSync(src).isDirectory() || dir === 'zip') continue;
    mkdirSync(join(OUT_ROOT, dir), { recursive: true });
    for (const name of readdirSync(src)) {
      if (!name.endsWith('.yaml.fixture')) continue;
      copyFileSync(join(src, name), join(OUT_ROOT, dir, name.slice(0, -'.fixture'.length)));
      copied++;
    }
  }
  return { root: OUT_ROOT, copied };
}

export function assertMaterialized() {
  if (!existsSync(OUT_ROOT)) {
    console.error('未物化 fixture：' + OUT_ROOT + '（先跑 node cases/multitts-voicepack/prepare.mjs）');
    process.exit(2);
  }
  return OUT_ROOT;
}
