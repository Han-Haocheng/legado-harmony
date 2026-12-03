// 11 场景的驱动：把产品 .ets（转成 .ts）+ 平台替身跑起来，逐行给出「实际值 / 期望值」。
// 期望值是上游 Kotlin 侧 golden 的同一批字面量（见 golden.json），不 import 产品常量。
import { CastCapsuleStyleStore } from './CastCapsuleStyleStore.ts';
import { CastCapsuleImageCache, capsuleSampleSide } from './CastCapsuleImageCache.ts';
import { CastCapsuleStyle } from './CastCapsuleStyle.ts';
import { fs, fsState } from './stub-fs.ts';
import { imageState } from './stub-image.ts';
import { MemoryContext } from './stub-prefs.ts';

export interface Row {
  scenario: string;
  actual: string;
  expected: string;
}

const rows: Row[] = [];

function row(scenario: string, actual: string, expected: string): void {
  rows.push({ scenario, actual, expected });
}

function fmt(value: number): string {
  return value.toFixed(3);
}

function pathOf(uri: string): string {
  return uri.startsWith('file://') ? uri.substring('file://'.length) : uri;
}

interface FakePixelMap {
  getImageInfoSync(): { size: { width: number; height: number } };
}

function fakePixelMap(width: number, height: number): FakePixelMap {
  return {
    getImageInfoSync(): { size: { width: number; height: number } } {
      return { size: { width, height } };
    },
  };
}

const ROOT: string = '/app/capsule-image-store';
const IMAGE_DIR: string = ROOT + '/cast_capsule_images';
const NAME_SHAPE: RegExp = /^capsule_[0-9]+[.]img$/;

export async function runScenarios(): Promise<Row[]> {
  rows.length = 0;
  fsState.reset();
  imageState.reset();

  const context = new MemoryContext(ROOT);
  CastCapsuleStyleStore.install(context);

  // S1 saveImage：目录/命名/字节/返回形态
  fsState.sources.set('content://media/pick/1', new Uint8Array([1, 2, 3, 4]));
  const uri1 = CastCapsuleStyleStore.saveImage('content://media/pick/1');
  const path1 = pathOf(uri1);
  const file1 = fsState.files.get(path1) ?? new Uint8Array(0);
  row('s1_saveImage', 'dirIsDir=' + fsState.dirs.has(IMAGE_DIR), 'dirIsDir=true');
  row('s1_saveImage', 'nameShape=' + NAME_SHAPE.test(path1.substring(IMAGE_DIR.length + 1)), 'nameShape=true');
  row('s1_saveImage', 'size=' + file1.length, 'size=4');
  row('s1_saveImage', 'uriIsFileScheme=' + uri1.startsWith('file:///'), 'uriIsFileScheme=true');
  row('s1_saveImage', 'uriMatchesPath=' + (uri1 === 'file://' + path1), 'uriMatchesPath=true');

  // S2 连拍两个
  await new Promise<void>((resolve) => setTimeout(resolve, 5));
  fsState.sources.set('content://media/pick/2', new Uint8Array([7, 8]));
  const uri2 = CastCapsuleStyleStore.saveImage('content://media/pick/2');
  const path2 = pathOf(uri2);
  row('s2_saveTwice', 'count=' + fsState.namesUnder(IMAGE_DIR).length, 'count=2');
  row('s2_saveTwice', 'namesDistinct=' + (uri1 !== uri2), 'namesDistinct=true');
  const second = fsState.files.get(path2) ?? new Uint8Array(0);
  row('s2_saveTwice', 'secondSize=' + second.length, 'secondSize=2');

  // S3 deleteImage：自己目录里的文件被删
  CastCapsuleStyleStore.deleteImage(uri2);
  row('s3_deleteOwn', 'removed=' + !fsState.files.has(path2), 'removed=true');
  row('s3_deleteOwn', 'count=' + fsState.namesUnder(IMAGE_DIR).length, 'count=1');

  // S4 deleteImage：目录外不删（含 .. 绕过）
  const otherDir = ROOT + '/other';
  fsState.dirs.add(otherDir);
  const outside = otherDir + '/x.img';
  fsState.files.set(outside, new Uint8Array([5, 6]));
  CastCapsuleStyleStore.deleteImage('file://' + outside);
  row('s4_deleteOutside', 'kept=' + fsState.files.has(outside), 'kept=true');
  CastCapsuleStyleStore.deleteImage('file://' + otherDir + '/../other/x.img');
  row('s4_deleteOutside', 'dotDotKept=' + fsState.files.has(outside), 'dotDotKept=true');

  // S5 空串
  CastCapsuleStyleStore.deleteImage('');
  row('s5_deleteBlank', 'count=' + fsState.namesUnder(IMAGE_DIR).length, 'count=1');

  // S6 非法串
  CastCapsuleStyleStore.deleteImage('garbage');
  row('s6_deleteMalformed', 'noThrow=true', 'noThrow=true');
  row('s6_deleteMalformed', 'count=' + fsState.namesUnder(IMAGE_DIR).length, 'count=1');

  // S7 cached：空/未命中/命中同一实例
  imageState.dims.set(path1, { width: 64, height: 64 });
  row('s7_cached', 'emptyNull=' + (CastCapsuleImageCache.cached('') === null), 'emptyNull=true');
  row('s7_cached', 'missNull=' + (CastCapsuleImageCache.cached(uri1) === null), 'missNull=true');
  const loaded1 = await CastCapsuleImageCache.load(uri1);
  const cached1 = CastCapsuleImageCache.cached(uri1);
  row('s7_cached', 'loadedNotNull=' + (loaded1 !== null), 'loadedNotNull=true');
  row('s7_cached', 'sameInstance=' + (loaded1 === cached1), 'sameInstance=true');

  // S8 load：解码失败→null 且不入缓存；命中后不再解码
  const badPath = ROOT + '/not-an-image.img';
  const badUri = 'file://' + badPath;
  imageState.dims.set(badPath, { width: 0, height: 0 });
  const bad = await CastCapsuleImageCache.load(badUri);
  row('s8_load', 'badNull=' + (bad === null), 'badNull=true');
  row('s8_load', 'badNotCached=' + (CastCapsuleImageCache.cached(badUri) === null), 'badNotCached=true');

  const goodPath = ROOT + '/s8-good.img';
  const goodUri = 'file://' + goodPath;
  imageState.dims.set(goodPath, { width: 800, height: 600 });
  const calls0 = imageState.decodeCalls;
  const good1 = await CastCapsuleImageCache.load(goodUri);
  const calls1 = imageState.decodeCalls;
  const good2 = await CastCapsuleImageCache.load(goodUri);
  const calls2 = imageState.decodeCalls;
  row('s8_load', 'goodNotNull=' + (good1 !== null), 'goodNotNull=true');
  row('s8_load', 'decodeDeltaFirst=' + (calls1 - calls0), 'decodeDeltaFirst=1');
  row('s8_load', 'sameOnSecond=' + (good1 === good2), 'sameOnSecond=true');
  row('s8_load', 'decodeDeltaSecond=' + (calls2 - calls1), 'decodeDeltaSecond=0');

  // S9 采样算术
  const dims: Array<[number, number, string]> = [
    [2048, 1024, '2048x1024=sample:2,null:false'],
    [1024, 1024, '1024x1024=sample:1,null:false'],
    [5000, 3000, '5000x3000=sample:4,null:false'],
    [500, 400, '500x400=sample:1,null:false'],
    [0, 0, '0x0=sample:none,null:true'],
  ];
  for (const entry of dims) {
    const width = entry[0];
    const height = entry[1];
    const path = ROOT + '/s9-' + width + 'x' + height + '.img';
    imageState.dims.set(path, { width, height });
    const decoded = await CastCapsuleImageCache.load('file://' + path);
    const sample = width > 0 && height > 0 && decoded !== null ? String(capsuleSampleSide(width, height)) : 'none';
    row('s9_sample', width + 'x' + height + '=sample:' + sample + ',null:' + (decoded === null), entry[2]);
  }

  // S10 coverRects：只用可精确表示的缩放比（0.5/1/2/4）
  const boxes: Array<[number, number, number, number, number, number, string]> = [
    [800, 400, 0, 0, 400, 400, '800x400@0.000,0.000,400.000,400.000=0,0,800,400|-200.000,0.000,600.000,400.000'],
    [400, 800, 0, 0, 400, 400, '400x800@0.000,0.000,400.000,400.000=0,0,400,800|0.000,-200.000,400.000,600.000'],
    [200, 100, 0, 0, 400, 400, '200x100@0.000,0.000,400.000,400.000=0,0,200,100|-200.000,0.000,600.000,400.000'],
    [800, 800, 0, 0, 400, 400, '800x800@0.000,0.000,400.000,400.000=0,0,800,800|0.000,0.000,400.000,400.000'],
    [800, 400, 10, 20, 410, 420, '800x400@10.000,20.000,410.000,420.000=0,0,800,400|-190.000,20.000,610.000,420.000'],
    [800, 400, 0, 0, 0, 400, '800x400@0.000,0.000,0.000,400.000=null'],
  ];
  for (const box of boxes) {
    const rects = CastCapsuleImageCache.coverRects(fakePixelMap(box[0], box[1]) as never, box[2], box[3], box[4], box[5]);
    const label = box[0] + 'x' + box[1] + '@' + fmt(box[2]) + ',' + fmt(box[3]) + ',' + fmt(box[4]) + ',' + fmt(box[5]);
    const value = rects === null ? 'null'
      : rects.src.left + ',' + rects.src.top + ',' + rects.src.right + ',' + rects.src.bottom + '|' +
        fmt(rects.dst.left) + ',' + fmt(rects.dst.top) + ',' + fmt(rects.dst.right) + ',' + fmt(rects.dst.bottom);
    row('s10_coverRects', label + '=' + value, box[6]);
  }

  // S11 preload：空 bgImage 不解码；非空解一次
  const emptyStyle = new CastCapsuleStyle();
  const callsA = imageState.decodeCalls;
  await CastCapsuleStyleStore.preload(emptyStyle);
  const callsB = imageState.decodeCalls;
  row('s11_preload', 'emptyDelta=' + (callsB - callsA), 'emptyDelta=0');

  const preloadPath = ROOT + '/s11-preload.img';
  const preloadUri = 'file://' + preloadPath;
  imageState.dims.set(preloadPath, { width: 300, height: 300 });
  const withImage = emptyStyle.clone();
  withImage.bgImage = preloadUri;
  const callsC = imageState.decodeCalls;
  await CastCapsuleStyleStore.preload(withImage);
  const callsD = imageState.decodeCalls;
  row('s11_preload', 'nonEmptyDelta=' + (callsD - callsC), 'nonEmptyDelta=1');

  return rows.slice();
}
