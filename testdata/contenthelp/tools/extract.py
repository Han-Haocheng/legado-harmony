
import os, io, sys
BASE='/mnt/d/Project/legado-with-MD3/.refs/closure-bookhelp/app/src/main/java/io/legado/app/help/book/ContentHelp.kt'
CASE='/mnt/d/Project/legado-with-MD3/.refs/contenthelp-case'
OUT=os.path.join(CASE,'src/io/legado/app/help/book/ContentHelp.kt')
src=open(BASE,encoding='utf-8').read()

def rep(old,new,count=1,label=''):
    global src
    c=src.count(old)
    assert c==count, 'count %d != %d for %r (%s)' % (c,count,old[:70],label)
    src=src.replace(old,new,count)

# 1) 去掉两个 import
rep('import io.legado.app.domain.model.TextProjection\n','',label='import TextProjection')
rep('import io.legado.app.utils.replaceMapped\n','',label='import replaceMapped')

# 2) 签名：去掉 projection 形参
rep('fun reSegment(content: String, chapterName: String): String = reSegmentMapped(content, chapterName, null)',
    'fun reSegment(content: String, chapterName: String): String = reSegmentMapped(content, chapterName)',
    label='reSegment')
rep('internal fun reSegmentMapped(content: String, chapterName: String, projection: TextProjection?): String {',
    'internal fun reSegmentMapped(content: String, chapterName: String): String {',
    label='reSegmentMapped')
rep('private fun findNewLines(str: String, dict: List<String>, projection: TextProjection? = null): String {',
    'private fun findNewLines(str: String, dict: List<String>): String {',
    label='findNewLines')

# 3) 删掉 reSegmentMapped 里的 projection 校验块
rep('''        if (projection != null) {
            val before = if (dropTitle) {
                projection.replace(0, p[0].length, 0)
                prepared.substring(p[0].length)
            } else prepared
            check(projection.bindWhitespace(before, buffer.toString()))
        }
''','',label='bindWhitespace block 1')

# 4) replaceMapped -> replace，去掉 projection 实参
src=src.replace('.replaceMapped(','.replace(')
src=src.replace(', projection)',' )'.replace(' )',')'))
rep('                "$1。\\n", projection\n','                "$1。\\n"\n',label='multiline projection arg')

# 5) 投影分片循环 -> 纯文本循环
rep('''        val projectedParts = mutableListOf<TextProjection>()
        var partStart = 0
        for (s in p) {
            buffer.append("\\n")
            val part = projection?.slice(partStart, partStart + s.length)
            buffer.append(findNewLines(s, dict, part))
            if (part != null) projectedParts += part
            partStart += s.length + 1
        }
        projection?.join(projectedParts, prefixLength = 1, separatorLength = 1)
        val beforeReduce = if (projection != null) buffer.toString() else null
        buffer = reduceLength(buffer)
        if (projection != null) check(projection.bindWhitespace(checkNotNull(beforeReduce), buffer.toString()))
''','''        for (s in p) {
            buffer.append("\\n")
            buffer.append(findNewLines(s, dict))
        }
        buffer = reduceLength(buffer)
''',label='slice/join/beforeReduce')

# 6) findNewLines 里的 pieces 记账
rep('        val pieces = mutableListOf<TextProjection.Piece>()\n','',label='pieces decl')
rep('''                    if (projection != null) {
                        val previous = pieces.removeAt(pieces.lastIndex)
                        pieces += previous.copy(endExclusive = previous.endExclusive - 1)
                        pieces += TextProjection.Piece(previous.endExclusive - 1, previous.endExclusive - 1, 2)
                        pieces += TextProjection.Piece(previous.endExclusive - 1, previous.endExclusive)
                    }
''','',label='pieces else-branch')
out_lines=[]
for line in src.split('\n'):
    st=line.strip()
    if st.startswith('if (projection != null) pieces +='):
        continue
    if st=='projection?.rebuild(pieces)':
        continue
    out_lines.append(line)
src='\n'.join(out_lines)

left=[l for l in src.split('\n') if 'projection' in l.lower()]
assert not left, left[:5]
assert 'TextProjection' not in src
os.makedirs(os.path.dirname(OUT),exist_ok=True)
open(OUT,'w',encoding='utf-8',newline='\n').write(src)
print('OK lines=%d bytes=%d' % (src.count('\n')+1, len(src.encode('utf-8'))))

