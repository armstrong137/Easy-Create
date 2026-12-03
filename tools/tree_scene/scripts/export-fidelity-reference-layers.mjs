import { PNG } from 'pngjs';

// 这是静态联审确认的母稿坐标。右前冠分区保留正在承托枝牌的固定枝肩。
const polygons = [
  [[208,103],[461,55],[610,105],[687,196],[697,279],[645,340],[585,347],[566,313],[530,299],[492,310],[457,349],[366,391],[257,396],[204,285]],
  [[38,539],[196,542],[224,578],[300,574],[381,605],[416,639],[396,678],[313,689],[257,670],[216,674],[189,702],[114,728],[43,705],[16,666]],
  [[774,541],[953,537],[1054,624],[1041,830],[941,870],[832,834],[818,810],[875,780],[939,779],[964,747],[888,715],[838,726],[802,752],[759,754],[732,713],[755,656]],
];
const fixedBough = [[704,774],[732,750],[756,748],[776,738],[799,729],[819,709],[843,702],[866,693],[896,683],[927,681],[954,697],[958,714],[935,721],[902,722],[873,734],[851,744],[819,762],[793,775],[769,804],[736,820],[713,818]];
const layerIds = ['rear-crown', 'left-middle-crown', 'right-front-crown', 'shared-wood-and-foliage'];

function inside(polygon, x, y) {
  let hit = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const [a,b] = polygon[i], [c,d] = polygon[j];
    if ((b > y) !== (d > y) && x < (c - a) * (y - b) / (d - b) + a) hit = !hit;
  }
  return hit;
}

export function splitMatureReference(image, anchors, page) {
  const {width, height, data} = image;
  const owner = new Uint8Array(width * height);
  const bounds = layerIds.map(() => [width, height, 0, 0]);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const index = y * width + x;
    if (data[index * 4 + 3] === 0) continue;
    const match = polygons.findIndex((polygon, i) => inside(polygon, x + .5, y + .5) &&
      (i !== 2 || !inside(fixedBough, x + .5, y + .5)));
    const layer = match < 0 ? 3 : match;
    owner[index] = layer + 1;
    const b = bounds[layer];
    b[0] = Math.min(b[0], x);
    b[1] = Math.min(b[1], y);
    b[2] = Math.max(b[2], x + 1);
    b[3] = Math.max(b[3], y + 1);
  }
  for (const [x, y] of anchors) {
    const i = y * width + x;
    if (owner[i] !== 4 || data[i * 4 + 3] < 248) throw Error('成熟母枝端口不在固定木体上');
  }
  const offsets = {};
  for (const [i, id] of layerIds.entries()) {
    const [l,t,r,b] = bounds[i];
    if (r <= l || b <= t) throw Error('成熟分区为空 ' + id);
    const region = new PNG({width: r - l, height: b - t});
    for (let y = t; y < b; y++) for (let x = l; x < r; x++) {
      const source = y * width + x;
      if (owner[source] !== i + 1) continue;
      data.copy(region.data, ((y - t) * region.width + x - l) * 4, source * 4, source * 4 + 4);
    }
    page(id, PNG.sync.write(region));
    offsets[id] = [l,t];
  }
  return {pageId: 'master', layers: [layerIds[0], layerIds[3], layerIds[1], layerIds[2]], offsets};
}

function sample(image, x, y, channel) {
  const l = Math.floor(x), t = Math.floor(y), fx = x - l, fy = y - t;
  const at = (i,j) => image.data[(Math.min(image.height - 1, Math.max(0, j)) * image.width +
    Math.min(image.width - 1, Math.max(0, i))) * 4 + channel];
  return (at(l,t) * (1 - fx) + at(l+1,t) * fx) * (1 - fy) +
    (at(l,t+1) * (1 - fx) + at(l+1,t+1) * fx) * fy;
}

export function matureRootDetail(base, donor, page) {
  const rect = [435, 1025, 210, 210], side = 1254, step = rect[2] / side;
  const tile = new PNG({width: side, height: side});
  const luma = (x,y) => sample(donor,x,y,0) * .2126 +
    sample(donor,x,y,1) * .7152 + sample(donor,x,y,2) * .0722;
  let covered = 0;
  for (let y = 10; y < side - 10; y++) for (let x = 10; x < side - 10; x++) {
    const sx = rect[0] + (x + .5) * step - .5, sy = rect[1] + (y + .5) * step - .5;
    const dy = (y - (side - 1) / 2) * 1.03 + (side - 1) / 2;
    if (dy < 10 || dy >= side - 10 || sample(base,sx,sy,3) < 248) continue;
    // 只渐入供体细纹；原位透明度由运行时的母稿决定。
    const edge = (Math.min(x,y,side-1-x,side-1-y) * step - 3) / 17;
    const v = Math.min(1, Math.max(0, edge)), weight = v * v * (3 - 2 * v);
    if (weight === 0) continue;
    let sum = 0, valid = true;
    for (const yy of [-9,0,9]) for (const xx of [-9,0,9]) {
      if (sample(donor,x+xx,dy+yy,3) < 248 || sample(base,sx+xx*step,sy+yy*step,3) < 248) valid = false;
      sum += luma(x+xx,dy+yy);
    }
    if (!valid) continue;
    const residual = Math.max(-16, Math.min(16, luma(x,dy) - sum / 9));
    const offset = (y * side + x) * 4;
    for (let c = 0; c < 3; c++) {
      tile.data[offset + c] = Math.round(Math.min(255, Math.max(0, sample(base,sx,sy,c) + residual)));
    }
    tile.data[offset + 3] = Math.round(weight * 255);
    covered += tile.data[offset + 3] > 0;
  }
  const id = 'root-neck-detail';
  page(id, PNG.sync.write(tile));
  return {id, rect, covered};
}

// 沿新成熟母稿实际根趾布置接触影，漫影限制在地线周围。
export function matureGroundContact({width, data}) {
  const top = 1278;
  const shadow = new PNG({width, height: 98});
  const contacts = [];
  for (let x = 82; x < 1019; x += 12) {
    for (let y = 1325; y >= 1288; y--) {
      if (data[(y * width + x) * 4 + 3] >= 224) {
        contacts.push([x, y]);
        break;
      }
    }
  }
  let bottom = top;
  const falloff = (x, y, rx, ry) => Math.max(0, 1 - (x / rx) ** 2 - (y / ry) ** 2) ** 2;
  for (let y = 0; y < shadow.height; y++) {
    const sourceY = y + top;
    for (let x = 0; x < width; x++) {
      let contact = 0;
      for (const [rootX, rootY] of contacts) {
        if (sourceY >= rootY) {
          contact = Math.max(contact, .19 * falloff(x - rootX - 3, sourceY - rootY - 3, 29, 12));
        }
      }
      const diffuse = sourceY >= 1310
        ? .12 * falloff(x - 563, sourceY - 1321, 522, 27) * Math.min((sourceY - 1310) / 8, 1)
        : 0;
      const alpha = Math.round(255 * Math.max(contact, diffuse));
      shadow.data.set([63, 53, 39, alpha], (width * y + x) * 4);
      if (alpha > 0) bottom = sourceY + 1;
    }
  }
  return {top, bottom, bytes: PNG.sync.write(shadow)};
}

// 只把两份源图共有实体上的原生细纹加入阅读页。
export function readingTrunkDetail(base, donor, rect, minimumSize, page, id = 'reading-trunk-detail') {
  const [x0, y0, sourceWidth, sourceHeight] = rect;
  const {width, height} = donor;
  if (width < minimumSize[0] || height < minimumSize[1]) {
    throw Error('主干高清供体原生尺寸低于阅读预算');
  }
  const tile = new PNG({width, height});
  const luma = k => donor.data[k] * .2126 + donor.data[k + 1] * .7152 + donor.data[k + 2] * .0722;
  const baseSample = (x, y, ch) => sample(base,
    x0 + (x + .5) * sourceWidth / width - .5,
    y0 + (y + .5) * sourceHeight / height - .5, ch);
  let covered = 0, left = width, top = height, right = 0, bottom = 0;
  for (let y = 10; y < height - 10; y++) {
    for (let x = 10; x < width - 10; x++) {
      if (baseSample(x, y, 3) < 248) continue;
      const edge = Math.min(x * sourceWidth / width, y * sourceHeight / height,
        (width - 1 - x) * sourceWidth / width, (height - 1 - y) * sourceHeight / height);
      const q = Math.max(0, Math.min(1, (edge - 2) / 16));
      if (q === 0) continue;
      const i = (y * width + x) * 4;
      let low = 0;
      let valid = true;
      for (const dy of [-9, 0, 9]) {
        for (const dx of [-9, 0, 9]) {
          const k = ((y + dy) * width + x + dx) * 4;
          if (donor.data[k + 3] < 248 || baseSample(x + dx, y + dy, 3) < 248) valid = false;
          low += luma(k);
        }
      }
      if (!valid) continue;
      const residual = Math.max(-16, Math.min(16, luma(i) - low / 9));
      for (let ch = 0; ch < 3; ch++) {
        tile.data[i + ch] = Math.round(Math.min(255, Math.max(0, baseSample(x, y, ch) + residual)));
      }
      tile.data[i + 3] = Math.round(255 * q * q * (3 - 2 * q));
      if (tile.data[i + 3] === 0) continue;
      covered++;
      left = Math.min(left, x);
      top = Math.min(top, y);
      right = Math.max(right, x + 1);
      bottom = Math.max(bottom, y + 1);
    }
  }
  page(id, PNG.sync.write(tile));
  const contentRect = [
    x0 + left * sourceWidth / width, y0 + top * sourceHeight / height,
    (right - left) * sourceWidth / width, (bottom - top) * sourceHeight / height,
  ];
  return {id, rect, covered, contentRect};
}
