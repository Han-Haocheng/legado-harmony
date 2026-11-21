// 把 harmony 的 RSS 翻译产物（.ets）复制成 .ts 并重写 import，供 Node 逐行重放（PIPELINE §8 的替代验证）。
// 只改 import 路径与后缀，不改任何代码行；重放树见 parity/，引擎复用 .refs/source-l1a/ts（已对上游 100% 验证）。
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const repo = resolve(here, "../../..");
const harmony = join(repo, "harmony/entry/src/main/ets");
const out = join(here, "..", "parity");

/** 源文件 → 目标相对路径 + import 重写表 */
const files = [
  ["data/entities/BaseRssArticle.ets", "entities/BaseRssArticle.ts", [
    ["from '../../model/analyzeRule/AnalyzeRule'", "from '../engine/analyzeRule.ts'"],
    ["from '../../model/rss/RssBigData'", "from '../model/RssBigData.ts'"],
  ]],
  ["data/entities/RssArticle.ets", "entities/RssArticle.ts", [
    ["from './BaseRssArticle'", "from './BaseRssArticle.ts'"],
    ["from './RssReadRecord'", "from './RssReadRecord.ts'"],
    ["from './RssStar'", "from './RssStar.ts'"],
  ]],
  ["data/entities/RssStar.ets", "entities/RssStar.ts", [
    ["from './BaseRssArticle'", "from './BaseRssArticle.ts'"],
    ["from './RssArticle'", "from './RssArticle.ts'"],
    ["from './RssReadRecord'", "from './RssReadRecord.ts'"],
  ]],
  ["data/entities/RssReadRecord.ets", "entities/RssReadRecord.ts", [
    ["from './RssArticle'", "from './RssArticle.ts'"],
    ["from './RssStar'", "from './RssStar.ts'"],
  ]],
  ["data/entities/RssSource.ets", "entities/RssSource.ts", []],
  ["model/rss/RssBigData.ets", "model/RssBigData.ts", [
    ["from '../../utils/MD5Utils'", "from '../engine/md5.ts'"],
  ]],
  ["model/rss/RssDebug.ets", "model/RssDebug.ts", [
    ["from '../../utils/AppLog'", "from '../engine/applog.ts'"],
  ]],
  ["model/rss/RssXmlPull.ets", "model/RssXmlPull.ts", []],
  ["model/rss/RssParserDefault.ets", "model/RssParserDefault.ts", [
    ["from '../../data/entities/RssArticle'", "from '../entities/RssArticle.ts'"],
    ["from './RssDebug'", "from './RssDebug.ts'"],
    ["from './RssXmlPull'", "from './RssXmlPull.ts'"],
  ]],
  ["model/rss/RssParserByRule.ets", "model/RssParserByRule.ts", [
    ["from '../../data/entities/RssArticle'", "from '../entities/RssArticle.ts'"],
    ["from '../../data/entities/RssSource'", "from '../entities/RssSource.ts'"],
    ["from '../../service/localBook/import/Models'", "from '../engine/models.ts'"],
    ["from '../../service/source/engine/Utils'", "from '../engine/utils.ts'"],
    ["from '../analyzeRule/AnalyzeRule'", "from '../engine/analyzeRule.ts'"],
    ["from './RssDebug'", "from './RssDebug.ts'"],
    ["from './RssParserDefault'", "from './RssParserDefault.ts'"],
  ]],
];

let changed = 0;
for (const [srcRel, dstRel, rewrites] of files) {
  let text = readFileSync(join(harmony, srcRel), "utf8");
  for (const [from, to] of rewrites) {
    if (!text.includes(from)) {
      throw new Error("rewrite miss in " + srcRel + ": " + from);
    }
    text = text.split(from).join(to);
    changed += 1;
  }
  const target = join(out, dstRel);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, text);
  console.log("parity:", srcRel, "->", dstRel);
}
console.log("files=" + files.length + " rewrites=" + changed);
