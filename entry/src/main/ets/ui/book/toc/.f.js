const fs = require('fs');
const j = JSON.parse(fs.readFileSync('/tmp/probe.json', 'utf8'));
const errs = (j.errors || j.diagnostics || j.messages || []).map(e => typeof e === 'string' ? e : ((e.file || '') + ' :: ' + (e.message || e.text || '')));
const mine = errs.filter(s => s.indexOf('/ui/book/toc/') >= 0);
console.log('total=' + errs.length + ' toc=' + mine.length);
mine.slice(0, 20).forEach(m => console.log('TOC ' + m.slice(0, 200)));
