// 产品侧 actual：BubbleSvgPolicy.ets（含 PackageResource.ets 的 PackageResourcePolicy）跑 18 项
import { BubbleSvgPolicy } from './BubbleSvgPolicy.ts';

function run(name: string, body: () => string): string {
  try {
    return name + '=' + body();
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    return name + '=ERR:' + message;
  }
}

function validate(name: string, svg: string): string {
  return run(name, () => {
    BubbleSvgPolicy.validate(svg);
    return 'ok';
  });
}

const rows: string[] = [];
rows.push(run('e1-escape', () => BubbleSvgPolicy.escapeText("<a href=\"x\">&'</a>")));
rows.push(validate('v1-ok', '<svg xmlns="http://www.w3.org/2000/svg"><rect/></svg>'));
rows.push(validate('v2-not-svg', '<html></html>'));
rows.push(validate('v3-doctype', '<!DOCTYPE svg><svg></svg>'));
rows.push(validate('v4-entity', '<svg><!ENTITY x "y"></svg>'));
rows.push(validate('v5-stylesheet', '<?xml-stylesheet href="a"?><svg></svg>'));
rows.push(validate('v6-script', '<svg><script>alert(1)</script></svg>'));
rows.push(validate('v7-foreign', '<svg><foreignObject></foreignObject></svg>'));
rows.push(validate('v8-event', '<svg onload="x()"></svg>'));
rows.push(validate('v9-href-external', '<svg><image href="https://e.com/a.png"/></svg>'));
rows.push(validate('v10-href-anchor', '<svg><use href="#a"/></svg>'));
rows.push(validate('v11-href-data', '<svg><image href="data:image/png;base64,AA"/></svg>'));
rows.push(validate('v12-href-package', '<svg><image href="assets/a.png"/></svg>'));
rows.push(validate('v13-url-external', '<svg><style>.a{fill:url(https://e.com/x)}</style></svg>'));
rows.push(validate('v14-url-package', '<svg><style>.a{fill:url(assets/x.png)}</style></svg>'));
rows.push(validate('v15-url-quoted', '<svg><style>.a{fill:url(\'assets/y.png\')}</style></svg>'));
rows.push(run('p1-package-refs', () => {
  const refs = BubbleSvgPolicy.packageReferences(
    '<svg><image href="assets/a.png"/><image xlink:href=\'images/b.png\'/>' +
      '<style>.c{fill:url(assets/c.png)}</style><image href="#x"/><image href="data:image/png;base64,AA"/></svg>',
  );
  return Array.from(refs).sort().join(',');
}));
rows.push(run('p2-package-refs-empty', () => String(BubbleSvgPolicy.packageReferences('<svg></svg>').size)));
process.stdout.write(JSON.stringify([{ scenario: 'bubbleSvgPolicy', pages: rows.map((text) => ({ text })) }]) + '\n');
