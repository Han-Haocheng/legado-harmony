#!/usr/bin/env python3
"""从上游源码程序化抽取 batch1 的 Kotlin 最小集（不手抄正则/方法体）。

产物（均在 .refs/htmlformatter-case/src-batch1/）：
  io/legado/app/utils/HtmlFormatter.kt           上游 11-17 + 42-49 + 75-89 + 155-194
  io/legado/app/utils/TextProjectionExtensions.kt 上游全文（80 行）
  io/legado/app/domain/model/TextProjection.kt    上游全文（178 行）
  io/legado/app/model/analyzeRule/AnalyzeUrl.kt   manual-extractions.json 的 stub（逐字节）
  io/legado/app/utils/NetworkUtils.kt             manual-extractions.json 的 stub（逐字节）
  MainBatch1.kt                                   扩展 golden harness（本目录已存在，不覆盖）

用法：python3 tools/prepare-src-batch1.py [--check]
"""
import json
import pathlib
import sys

CASE = pathlib.Path(__file__).resolve().parent.parent
REPO = CASE.parent.parent
UPSTREAM = REPO / "app/src/main/java/io/legado/app/utils/HtmlFormatter.kt"
OUT = CASE / "src-batch1"

def read_lines(path):
    return path.read_text(encoding="utf-8").splitlines()

def extract(path, ranges):
    lines = read_lines(path)
    out = []
    for start, end in ranges:
        out.extend(lines[start - 1:end])
        out.append("")
    return "\n".join(out).rstrip() + "\n"

formatter_body = extract(UPSTREAM, [(11, 17), (42, 49), (75, 89), (155, 194)])
formatter = (
    "package io.legado.app.utils\n"
    "\n"
    "import io.legado.app.domain.model.TextProjection\n"
    "import io.legado.app.model.analyzeRule.AnalyzeUrl\n"
    "import java.net.URL\n"
    "\n"
    "// 程序化抽取：上游 HtmlFormatter.kt 的 11-17 / 42-49 / 75-89 / 155-194 行。\n"
    "@Suppress(\"RegExpRedundantEscape\")\n"
    "object HtmlFormatter {\n"
    + "\n".join("    " + line if line else "" for line in formatter_body.splitlines())
    + "\n}\n"
)

files = {
    OUT / "io/legado/app/utils/HtmlFormatter.kt": formatter,
    OUT / "io/legado/app/utils/TextProjectionExtensions.kt": (REPO / "app/src/main/java/io/legado/app/utils/TextProjectionExtensions.kt").read_text(encoding="utf-8"),
    OUT / "io/legado/app/domain/model/TextProjection.kt": (REPO / "app/src/main/java/io/legado/app/domain/model/TextProjection.kt").read_text(encoding="utf-8"),
}
manual = json.loads((CASE / "manual-extractions.json").read_text(encoding="utf-8"))
for stub in manual["stubs"]:
    files[OUT / stub["path"]] = stub["content"]

check = "--check" in sys.argv
problems = []
for path, content in files.items():
    if check:
        if not path.exists() or path.read_text(encoding="utf-8") != content:
            problems.append(str(path.relative_to(CASE)))
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
if problems:
    print("STALE " + " ".join(problems))
    sys.exit(1)
print("src-batch1: " + str(len(files)) + " files " + ("verified" if check else "written"))
