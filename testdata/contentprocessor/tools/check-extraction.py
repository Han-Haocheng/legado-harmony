#!/usr/bin/env python3
"""抽取 + 移植的机械自检（幂等、只读）。

检查四类"声明过但没验证"的东西，任何一条不满足就 exit 1：

  A. 上游没变：ContentProcessor.kt 的 sha256 与记录值一致（上游改动 → 本案例的 golden 需重跑）
  B. 抽取真的剥掉了平台边界：src/ 里不出现 TextProjection / presentation / jsoup / appDb / android.
  C. 阶段顺序与上游一致：src 的 getContent 里 9 个阶段标记的先后顺序 == 上游 getContent 的同一组标记
  D. 交付的 .ets 只依赖同工程的三个模块，且与 .ts 的差异只在 import 后缀
"""
import hashlib
import re
import sys
from pathlib import Path

CASE = Path(__file__).resolve().parent.parent
SRC = CASE / "src"
UPSTREAM = Path("/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app/help/book/ContentProcessor.kt")

# 记录值：上游 417 行版本的 sha256（上游一改就要重跑 golden 并复核阶段顺序）
UPSTREAM_SHA256 = "182c92d2045bca849938b80f001c4d931775254ca2fd5751078273c195067569"

# 阶段标记：列表顺序就是验收顺序
STAGE_MARKERS = [
    "val indent = paragraphIndent",
    'if (content != "null")',
    "//去除重复标题",
    "if (reSegment && book.getReSegment())",
    "if (chineseConvert)",
    "//替换",
    "if (includeTitle)",
    "if (isAndroid8)",
    "MixedContentSegments.paragraphs(",
]

FORBIDDEN = ["TextProjection", "presentation", "projection", "jsoup", "org.jsoup",
             "appDb", "android.", "GSON", "toastOnUi"]

failures = []


def fail(message):
    failures.append(message)


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def get_content_region(text):
    """只取**真正的** getContent 方法体（上游有重载，锚定 'if (content != "null")' 所在的那个）。"""
    anchor = text.find('if (content != "null")')
    if anchor < 0:
        return ""
    start = text.rfind("fun getContent(", 0, anchor)
    if start < 0:
        return ""
    rest = text[start:]
    match = re.search(r"\n    (?:private |internal )?(?:fun|suspend fun) ", rest)
    return rest[:match.start()] if match else rest


def strip_comments(text):
    """去掉 // 行注释与 /* */ 块注释（含 KDoc）。

    自检只关心**代码**里的平台符号引用；抽取说明里当然会写"删掉了 TextProjection / jsoup"，
    那是文档不是引用。字符串里没有 // 或 /* 的组合，用简单剥离足够（本案例自检用）。
    """
    without_block = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"//[^\n]*", "", without_block)


# ---- A. 上游指纹 ----
if not UPSTREAM.is_file():
    fail("找不到上游文件: " + str(UPSTREAM))
    upstream_text = ""
else:
    upstream_text = UPSTREAM.read_text(encoding="utf-8")
    actual_sha = sha256(UPSTREAM)
    if actual_sha != UPSTREAM_SHA256:
        fail("上游 ContentProcessor.kt 已变化（sha256 " + actual_sha[:16] + " != 记录 "
             + UPSTREAM_SHA256[:16] + "）：需重跑 golden 并复核阶段顺序")

# ---- B. 平台边界已剥离 ----
src_files = sorted(SRC.rglob("*.kt"))
if not src_files:
    fail("src/ 下没有 .kt")
for path in src_files:
    if path.name in ("ContentHelp.kt", "ReplaceRule.kt"):
        continue  # 前两个案例原样复用的文件，不在本次剥离范围内
    text = strip_comments(path.read_text(encoding="utf-8"))
    for token in FORBIDDEN:
        if token in text:
            fail(path.name + " 仍引用平台符号: " + token)

# ---- C. 阶段顺序（上游 <-> 抽取版） ----
src_processor = SRC / "io/legado/app/help/book/ContentProcessor.kt"
if upstream_text and src_processor.is_file():
    upstream_positions = [get_content_region(upstream_text).find(m) for m in STAGE_MARKERS]
    if any(p < 0 for p in upstream_positions):
        fail("上游 getContent 里找不到部分阶段标记: "
             + str([m for m, p in zip(STAGE_MARKERS, upstream_positions) if p < 0]))
    elif upstream_positions != sorted(upstream_positions):
        fail("上游阶段顺序与标记表不一致（标记表需要更新）: " + str(upstream_positions))

    src_positions = [get_content_region(src_processor.read_text(encoding="utf-8")).find(m)
                     for m in STAGE_MARKERS]
    if any(p < 0 for p in src_positions):
        fail("抽取版 getContent 里找不到部分阶段标记: "
             + str([m for m, p in zip(STAGE_MARKERS, src_positions) if p < 0]))
    elif src_positions != sorted(src_positions):
        fail("抽取版阶段顺序与上游标记顺序不同: " + str(src_positions))
else:
    fail("缺少抽取版 ContentProcessor.kt")

# ---- D. .ets 依赖与 TS 差异 ----
ets_dir = CASE / "ets" / "service"
if not ets_dir.is_dir():
    fail("缺少 ets/service/（先跑 adapt-arkts）")
else:
    ets_imports = set()
    for path in sorted(ets_dir.glob("*.ets")):
        for spec in re.findall(r'from "([^"]+)"', path.read_text(encoding="utf-8")):
            if spec.startswith("."):
                ets_imports.add(spec)
    allowed = {"../model/ReplaceRule", "./ReplaceRuleEngine", "./ContentHelp", "./MixedContentSegments"}
    unexpected = sorted(ets_imports - allowed)
    if unexpected:
        fail("交付 .ets 出现预期外的相对 import: " + str(unexpected))
    for name in ("ContentProcessor", "MixedContentSegments"):
        ts_text = (CASE / "ts" / "service" / (name + ".ts")).read_text(encoding="utf-8")
        ets_text = (ets_dir / (name + ".ets")).read_text(encoding="utf-8")
        normalized = re.sub(r'(from "\.[^"]*?)\.ts"', r'\1"', ts_text)
        if normalized != ets_text:
            fail(name + ": .ets 与 .ts 的差异不止 import 后缀（adapt-arkts 之后被手工改过？）")

# ---- 汇总 ----
if failures:
    print("check-extraction: FAIL")
    for item in failures:
        print("  - " + item)
    sys.exit(1)
print("check-extraction: PASS（上游指纹 / 平台符号剥离 / 9 个阶段顺序 / .ets 依赖与 TS 等价）")
print("  源文件: " + ", ".join(str(p.relative_to(CASE)) for p in src_files))
