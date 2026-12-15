// cases/manga-page-source-extract/src/replay.mjs
// 由 cases/_shared/runner.mjs 复制产品代码后执行的本 case 入口：
//   out/case/manga-page-source-extract/replay/MangaChapterPageLoader.ts（岗位产品代码副本，import 只换后缀）
//   out/case/manga-page-source-extract/replay/Utils.ts（岗位产品代码副本，无替换）
//   out/case/manga-page-source-extract/replay/stub-entities.ts（边界替身）
//
// 与 src/oracle.mjs 同场景、同 shape（canonical results），stdout 即 actual。
// #375：产品 extractImageUrls 已按上游 load 调用点去连续重复；`distinct` 列由产品 urls 就地过滤，与 `urls` 收敛。

import { MangaChapterPageLoader } from './MangaChapterPageLoader.ts';
import { Book, BookChapter } from './stub-entities.ts';

function esc(v) { return JSON.stringify(v === undefined ? null : v); }

const scenarios = [];
function scenario(name, chapterUrl, content, flag) {
  const ch = new BookChapter();
  ch.url = chapterUrl;
  ch.baseUrl = chapterUrl;
  // 产品侧调用点：MangaChapterPageLoader.extractImageUrls(chapter, content)
  const urls = MangaChapterPageLoader.extractImageUrls(ch, content);
  const distinct = urls.filter((u, i) => i === 0 || u !== urls[i - 1]);
  const results = [
    { case: 'urls', value: urls.map(esc).join('|') },
    { case: 'distinct', value: distinct.map(esc).join('|') },
    { case: 'n', value: String(urls.length) },
    { case: 'nd', value: String(distinct.length) }
  ];
  if (flag !== undefined) results.push({ case: 'flag', value: flag });
  scenarios.push({ scenario: name, results });
  void Book;
}

scenario('s01_mixed_relative', 'https://a.example.com/manga/ch1.html',
  '<img src="p1.jpg"><img src="/g/2.jpg"><img src="//cdn.example.net/3.jpg"><img src="https://z.example.com/4.jpg">');
scenario('s02_consecutive_dups', 'https://a.example.com/m/',
  '<img src="1.png"><img src="1.png"><img src="2.png"><img src="2.png"><img src="2.png"><img src="3.png">');
scenario('s03_quote_and_empty', 'https://a.example.com/m/',
  "<img src='x.png'><img data-src=\"y.png\"><img src=\"\"><img src=\"\" ><img src=\"z.png\">");
scenario('s04_trim_js_data', 'https://a.example.com/dir/list,{method:\"get\"}',
  '<img src="   a.png   "><img src="javascript:void(0)"><img src="data:image/png;base64,AA=="><img src="b.png">');
scenario('s05_empty_base', '',
  '<img src="   rel.png   ">');
scenario('s06_base_relative', 'ch1.html',
  '<img src="p.png">');
scenario('s07_attrs_after_src', 'https://a.example.com/m/',
  '<img src="a.png" class="x" alt="t"><img alt="\"quoted\"" src="b.png">');
scenario('s08_no_img', 'https://a.example.com/m/',
  '<p>纯文本</p><div>no images</div>', 'empty-underlying-content');
scenario('s09_case_and_query', 'https://a.example.com/m/',
  '<img src="HTTP://UP.example.com/a.png"><img src="p2.png?v=2">');
scenario('s10_file_base', 'file:///manga/ch1.html',
  '<img src="p.png"><img src="file:///abs/q.png">');
scenario('s11_multiline_tags', 'https://a.example.com/m/',
  '<img\nsrc="m1.png"\nclass="a">\n<img src="m2.png">');
scenario('s12_fragment_and_empty_rel', 'https://a.example.com/m/x.html#frag',
  '<img src=""><img src="n.png">');
scenario('s13_nonconsecutive_dups', 'https://a.example.com/m/',
  '<img src="1.png"><img src="2.png"><img src="1.png">');

process.stdout.write(JSON.stringify(scenarios));
