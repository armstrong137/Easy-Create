import { PNG } from 'pngjs';

const layerIds = ['rear-crown', 'left-middle-crown', 'right-front-crown', 'shared-wood-and-foliage'];

function inside(polygon, x, y) {
  let hit = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    const [a,b] = polygon[i], [c,d] = polygon[j];
    if ((b > y) !== (d > y) && x < (c - a) * (y - b) / (d - b) + a) hit = !hit;
  }
  return hit;
}

export function splitReferenceLayers(image, anchors, layout, page) {
  const {width, height, data} = image;
  const polygons = layerIds.slice(0, 3).map(id => layout.visibleSource[id]);
  const fixedBough = layout.fixedRightShoulder;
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
    if (owner[i] !== 4 || data[i * 4 + 3] < 248) throw Error('母枝端口不在固定木体上');
  }
  const offsets = {};
  for (const [i, id] of layerIds.entries()) {
    const [l,t,r,b] = bounds[i];
    if (r <= l || b <= t) throw Error('参考分区为空 ' + id);
    const region = new PNG({width: r - l, height: b - t});
    for (let y = t; y < b; y++) for (let x = l; x < r; x++) {
      const source = y * width + x;
      if (owner[source] !== i + 1) continue;
      data.copy(region.data, ((y - t) * region.width + x - l) * 4, source * 4, source * 4 + 4);
    }
    page(id, PNG.sync.write(region));
    offsets[id] = [l,t];
  }
  return {pageId: 'master', layers: layout.layerOrder, offsets};
}

export function sample(image, x, y, channel) {
  const l = Math.floor(x), t = Math.floor(y), fx = x - l, fy = y - t;
  const at = (i,j) => image.data[(Math.min(image.height - 1, Math.max(0, j)) * image.width +
    Math.min(image.width - 1, Math.max(0, i))) * 4 + channel];
  return (at(l,t) * (1 - fx) + at(l+1,t) * fx) * (1 - fy) +
    (at(l,t+1) * (1 - fx) + at(l+1,t+1) * fx) * fy;
}

export function matureRootDetail(base, donor, page, nativeColor = false, residualGain = 1) {
  const rect = [435, 1025, 210, 210], side = 1254, step = rect[2] / side;
  const tile = new PNG({width: side, height: side});
  const luma = (x,y) => sample(donor,x,y,0) * .2126 +
    sample(donor,x,y,1) * .7152 + sample(donor,x,y,2) * .0722;
  let covered = 0;
  for (let y = 10; y < side - 10; y++) for (let x = 10; x < side - 10; x++) {
    const sx = rect[0] + (x + .5) * step - .5, sy = rect[1] + (y + .5) * step - .5;
    const dy = (y - (side - 1) / 2) * 1.03 + (side - 1) / 2;
    if (dy < 10 || dy >= side - 10 || sample(base,sx,sy,3) < 248) continue;
    // 渐入局部供体材质；原位透明度由运行时的母稿决定。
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
      const baseColor = sample(base,sx,sy,c);
      const color = nativeColor
        ? baseColor * .33 + sample(donor,x,dy,c) * .67
        : baseColor + residual * residualGain;
      tile.data[offset + c] = Math.round(Math.min(255, Math.max(0, color)));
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

// 成熟主干供体与 200×220 母稿窗口按沟槽配准。保留原遮罩，透明邻域回退原纹理。
export function alignReadingTrunk(donor) {
  const {width, height} = donor;
  const data = Buffer.from(donor.data);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const u = x + (.625 * (x + .5) - .125 * width) / 200;
    const v = y + (.75 * (y + .5) + .25 * height) / 220;
    const i = (y * width + x) * 4;
    const l = Math.floor(u), t = Math.floor(v);
    if (data[i + 3] < 248 || l < 0 || t < 0 || l + 1 >= width || t + 1 >= height) continue;
    const a = (t * width + l) * 4 + 3, b = a + width * 4;
    if (Math.min(data[a], data[a + 4], data[b], data[b + 4]) < 248) continue;
    for (let c = 0; c < 3; c++) data[i + c] = Math.round(sample(donor, u, v, c));
  }
  return {width, height, data};
}

// 对齐 Flutter 桌面 high 的 Mitchell 核（B=C=1/3），预先计算每轴四个采样点。
function cubicAxis(count, start, span, limit) {
  return Array.from({length: count}, (_, i) => {
    const x = start + (i + .5) * span / count - .5;
    return [-1, 0, 1, 2].map(offset => {
      const j = Math.floor(x) + offset, d = Math.abs(j - x);
      const weight = d < 1 ? (16 + d * d * (21 * d - 36)) / 18
        : (32 + d * (-60 + d * (36 - 7 * d))) / 18;
      return {index: Math.min(limit - 1, Math.max(0, j)), weight, distance: d};
    });
  });
}

function cubicRGB(base, cols, rows) {
  // 只替换底色插值，覆盖率和供体残差独立。按透明度加权，避免孔洞隐藏色渗出。
  let r = 0, g = 0, b = 0, alpha = 0;
  for (const row of rows) for (const col of cols) {
    const k = (row.index * base.width + col.index) * 4;
    const w = row.weight * col.weight * base.data[k + 3];
    alpha += w;
    r += base.data[k] * w;
    g += base.data[k + 1] * w;
    b += base.data[k + 2] * w;
  }
  return [r / alpha, g / alpha, b / alpha];
}

// 按母稿预乘颜色重建底色。局部叶脉只贡献明暗，不从透明邻点引入底色。
export function transferCanopy(base, leaf, [left, top, w, h]) {
  const {width, height, data} = leaf;
  const xs = cubicAxis(width, left, w, base.width);
  const ys = cubicAxis(height, top, h, base.height);
  const green = Uint8Array.from({length: width * height}, (_, i) => data[4*i+1]);
  const corrected = new Uint8Array(data.length);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = y * width + x, k = 4 * i;
    if (!data[k+3]) continue;
    const rgb = cubicRGB(base, xs[x], ys[y]);
    if (!rgb.every(Number.isFinite)) continue;
    function mean(step) {
      let sum = 0, weight = 0;
      for (let dy=-step; dy<=step; dy+=step) for (let dx=-step; dx<=step; dx+=step) {
        if (x+dx < 0 || x+dx >= width || y+dy < 0 || y+dy >= height) continue;
        const j = i + dy * width + dx;
        const a = data[4*j+3];
        sum += green[j] * a;
        weight += a;
      }
      return sum / weight;
    }
    // 从母稿本身提取叶缘，避免强化供图中偏离原位的轮廓。
    let local = 0, coverage = 0;
    for (const row of ys[y]) for (const col of xs[x]) {
      const j = (row.index * base.width + col.index) * 4;
      const a = (2 - row.distance) * (2 - col.distance) * base.data[j+3];
      local += a * base.data[j+1];
      coverage += a;
    }
    const edge = Math.max(-14, Math.min(14, rgb[1] - local / coverage));
    // 叶面单独限幅，避免跨叶隙的强反差抹平细脉。
    const surface = mean(1);
    // 近邻仍在平坦叶面时，不把远处叶隙的反差带入底色。
    const fine = green[i] - surface;
    const relief = Math.min(1, (Math.abs(surface - mean(3)) + Math.abs(fine)) / 8);
    const broad = Math.max(-15, Math.min(15, surface - mean(6)));
    // 近邻和远邻底色不同且与细纹反向时，避免远处的明暗抵消成对叶脉。
    const conflict = fine * broad < 0 ? Math.max(0, Math.min(1, (Math.abs(fine)-16)/8)) : 0;
    function light(value) {
      const limit = 16 + 5 * Math.min(1, Math.abs(value) / 8);
      const vein = Math.max(-limit, Math.min(limit, fine + value * (1 - conflict)));
      return Math.max(-21, Math.min(21, edge + vein));
    }
    const original = light(broad), flat = light(broad * relief);
    for (let c = 0; c < 3; c++) {
      data[k+c] = Math.round(Math.max(0, Math.min(255, rgb[c] + original)));
      corrected[k+c] = Math.round(Math.max(0, Math.min(255, rgb[c] + flat)));
    }
    corrected[k+3] = data[k+3];
  }
  // 半幅预滤会合并相邻两行两列，按同一采样块的最大原始反差保护叶脉。
  const stride = Math.ceil(width / 2);
  const peaks = new Uint8Array(stride * Math.ceil(height / 2));
  const block = i => Math.floor(i / (2*width))*stride + Math.floor(i%width / 2);
  for (let i=0; i<green.length; i++) {
    const k = 4*i, x = i%width;
    if (!corrected[k+3]) continue;
    let contrast = 0;
    for (const j of [x ? i-1 : i, x+1<width ? i+1 : i, i-width, i+width]) {
      if (data[4*j+3]) contrast = Math.max(contrast, Math.abs(data[k+1]-data[4*j+1]));
    }
    const cell = block(i);
    peaks[cell] = Math.max(peaks[cell], contrast);
  }
  for (let i=0; i<green.length; i++) {
    const k = 4*i;
    if (!corrected[k+3]) continue;
    const weight = Math.max(0, 1 - peaks[block(i)] / 20);
    for (let c=0; c<3; c++) {
      data[k+c] += Math.round(weight * (corrected[k+c] - data[k+c]));
    }
  }
}

function ridge(values, index, offset) {
  const a = values[index] - values[index - offset], b = values[index] - values[index + offset];
  return a * b > 0 ? Math.sign(a) * Math.min(Math.abs(a), Math.abs(b)) : 0;
}

// 合并各方向的补纹后，保护母稿最清楚的脊线，避免交叉纹理切断木纹。
function ridgeGain(peak, delta) {
  return peak * delta < 0 ? Math.max(0, Math.min(1, (25 - Math.abs(peak)) / 17)) : 1;
}

// 把有符号增量编码为直通 RGBA，选能容纳三通道增量的最小覆盖率。
export function encodeGrain(data, i, rgb, delta, coverage) {
  let opacity = 0;
  for (let c = 0; c < 3; c++) {
    const base = Math.max(0, Math.min(255, rgb[c]));
    const room = delta[c] > 0 ? 255 - base : base;
    if (room > 0) opacity = Math.max(opacity, Math.min(1, Math.abs(delta[c]) / room));
  }
  const alpha = Math.ceil(opacity * coverage);
  data[i + 3] = alpha;
  if (!alpha) return;
  for (let c = 0; c < 3; c++) {
    const base = Math.max(0, Math.min(255, rgb[c]));
    const change = Math.max(-base, Math.min(255 - base, delta[c]));
    data[i + c] = Math.round(base + change * coverage / alpha);
  }
}

export function rebaseRootDetail(base, tile, [x0, y0, w, h], probe = null) {
  const {width, height, data} = tile;
  const xs = cubicAxis(width, x0, w, base.width);
  const ys = cubicAxis(height, y0, h, base.height);
  // 在母稿约 1.5 像素的跨度上找双侧明暗脊，只衰减反向补纹。
  const dx = Math.max(1, Math.round(1.5 * width / w));
  const dy = Math.max(1, Math.round(1.5 * height / h));
  const steps = [dx, dy * width, dy * width - dx, dy * width + dx];
  const luma = new Float32Array(width * height);
  const colors = new Uint8ClampedArray(data.length);
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const p = y * width + x;
    if (!data[4 * p + 3]) continue;
    const rgb = cubicRGB(base, xs[x], ys[y]);
    for (let c = 0; c < 3; c++) colors[4 * p + c] = Math.round(rgb[c]);
    luma[p] = rgb[0] * .2126 + rgb[1] * .7152 + rgb[2] * .0722;
  }
  for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
    const i = (y * width + x) * 4;
    if (!data[i + 3]) continue;
    const sx = x0 + (x + .5) * w / width - .5;
    const sy = y0 + (y + .5) * h / height - .5;

    let peak = 0;
    if (x >= dx && x < width - dx && y >= dy && y < height - dy) {
      for (const step of steps) {
        if (!data[i - step * 4 + 3] || !data[i + step * 4 + 3]) continue;
        const value = ridge(luma, i / 4, step);
        if (Math.abs(value) > Math.abs(peak)) peak = value;
      }
    }
    const residual = [0, 1, 2].map(c => data[i + c] - Math.round(sample(base, sx, sy, c)));
    const delta = residual[0] * .2126 + residual[1] * .7152 + residual[2] * .0722;
    const gain = ridgeGain(peak, delta);
    if (probe) encodeGrain(probe.data, i, colors.subarray(i, i + 3),
      residual.map(v => gain * v), data[i + 3]);
    for (let c = 0; c < 3; c++) {
      data[i + c] = Math.min(255, Math.max(0, colors[i + c] + Math.round(gain * residual[c])));
    }
  }
}

// 复用双三次采样的邻域，在母稿一像素内保护光脉，至两像素恢复木纹。
function woodProtection(base, cols, rows) {
  let nearest = 4, dark = 255, light = 0;
  for (const row of rows) for (const col of cols) {
    const k = (row.index * base.width + col.index) * 4;
    const p = base.data;
    if (p[k + 3] < 248) continue;
    // 预滤会混合亮脊与暗邻色。强反差处让母稿直接透出，外圈渐退。
    const y = .2126 * p[k] + .7152 * p[k + 1] + .0722 * p[k + 2];
    const edge = Math.max(0, Math.abs(row.distance) - 1, Math.abs(col.distance) - 1) * 100;
    dark = Math.min(dark, y + edge);
    light = Math.max(light, y - edge);
    if (p[k] < 180 || p[k + 1] < 105 ||
        p[k] - p[k + 2] < 85 || p[k + 1] - p[k + 2] < 40) continue;
    nearest = Math.min(nearest, row.distance ** 2 + col.distance ** 2);
  }
  return {
    glow: Math.max(0, Math.sqrt(nearest) - 1),
    coverage: Math.max(0, Math.min(1, (165 - (light - dark)) / 60)),
  };
}

// 本版母稿的橄榄色叶片、金色光脉和深阴影不承接供体木纹。边界渐变只作用于新增亮度。
function barkWeight([r, g, b]) {
  const ramp = v => Math.max(0, Math.min(1, v));
  const leaf = ramp((g - b - 28) / 12) * ramp((20 - (r - g)) / 8);
  // 金纹核心沿用下段主干 glowMask 的颜色判定。
  const glow = ramp(Math.min(r - 180, g - 105, r - b - 85, g - b - 40) / 12 + 1);
  const light = ramp((Math.max(r, g, b) - 16) / 16);
  return light * (1 - Math.max(leaf, glow));
}

// 只把两份源图共有实体上的原生细纹加入阅读页。
export function readingTrunkDetail(base, donor, rect, minimumSize, page, id = 'reading-trunk-detail', woodBand = null, coherent = false, probe = null) {
  const [x0, y0, sourceWidth, sourceHeight] = rect;
  const {width, height} = donor;
  if (width < minimumSize[0] || height < minimumSize[1]) {
    throw Error('主干高清供体原生尺寸低于阅读预算');
  }
  const tile = new PNG({width, height});
  const rawLuma = k => donor.data[k] * .2126 + donor.data[k + 1] * .7152 + donor.data[k + 2] * .0722;
  // 仅对高清主干供体的亮度做两次二项滤波，九点残差不再放大隔像素颗粒。
  // 透明邻域不参与，母稿采样、木缘和覆盖率保持原样。
  let grain;
  if (coherent) {
    grain = Float32Array.from({length: width * height}, (_, i) => rawLuma(i * 4));
    const temp = new Float32Array(grain.length);
    for (let pass = 0; pass < 2; pass++) {
      for (const step of [1, width]) {
        const src = step === 1 ? grain : temp, dst = step === 1 ? temp : grain;
        dst.set(src);
        for (let y = 1; y < height - 1; y++) for (let x = 1; x < width - 1; x++) {
          const i = y * width + x;
          if (donor.data[(i - step) * 4 + 3] >= 248 && donor.data[(i + step) * 4 + 3] >= 248) {
            dst[i] = (src[i - step] + 2 * src[i] + src[i + step]) / 4;
          }
        }
      }
    }
  }
  const baseSample = (x, y, ch) => sample(base,
    x0 + (x + .5) * sourceWidth / width - .5,
    y0 + (y + .5) * sourceHeight / height - .5, ch);
  const xs = coherent && cubicAxis(width, x0, sourceWidth, base.width);
  const ys = coherent && cubicAxis(height, y0, sourceHeight, base.height);
  // 在同一投影尺度上比较母稿与供体，沿用覆盖判定，透明孔不参加明暗估计。
  const baseLuma = coherent && new Float32Array(width * height);
  if (coherent) {
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      if (baseSample(x, y, 3) < 248) continue;
      const [r, g, b] = cubicRGB(base, xs[x], ys[y]);
      baseLuma[y * width + x] = r * .2126 + g * .7152 + b * .0722;
    }
  }
  let covered = 0, left = width, top = height, right = 0, bottom = 0;
  for (let y = 10; y < height - 10; y++) {
    for (let x = 10; x < width - 10; x++) {
      if (baseSample(x, y, 3) < 248) continue;
      const edge = Math.min(x * sourceWidth / width, y * sourceHeight / height,
        (width - 1 - x) * sourceWidth / width, (height - 1 - y) * sourceHeight / height);
      let q = Math.max(0, Math.min(1, (edge - 2) / 16));
      if (woodBand) {
        // 在母稿上下木缘内渐入，排除供体背景、叶片和偏离原轴的细枝。
        const u = (x + .5) * sourceWidth / width, v = (y + .5) * sourceHeight / height;
        const i = woodBand.findIndex(p => p[0] >= u);
        if (i <= 0) continue;
        const [a, top, bottom] = woodBand[i - 1], [b, nextTop, nextBottom] = woodBand[i];
        const t = (u - a) / (b - a);
        q = Math.min(q, (v - top - t * (nextTop - top)) / 9, (bottom + t * (nextBottom - bottom) - v) / 9);
        if (q <= 0) continue;
      }
      if (q === 0) continue;
      const i = (y * width + x) * 4;
      let low = 0;
      let valid = true;
      for (const dy of [-9, 0, 9]) {
        for (const dx of [-9, 0, 9]) {
          const k = ((y + dy) * width + x + dx) * 4;
          if (donor.data[k + 3] < 248 || baseSample(x + dx, y + dy, 3) < 248) valid = false;
          if (!coherent) low += rawLuma(k);
        }
      }
      if (!valid) continue;
      let detail;
      if (coherent) {
        // 只转移两侧都能确认的沟槽或脊线，单向台阶的明暗分界由母稿保留。
        let relief = 0, peak = 0;
        for (const step of [1, width, width - 1, width + 1]) {
          const extra = ridge(grain, i / 4, 9 * step);
          const existing = ridge(baseLuma, i / 4, 9 * step);
          if (Math.abs(existing) > Math.abs(peak)) peak = existing;
          // 母稿已有的起伏不重复叠加，方向冲突时保留原稿。
          if (extra * existing >= 0) {
            // 宽亮带内可能另有暗沟。近处两侧都确认反向时，逐渐撤掉远处的补纹。
            const near = 4 * step;
            const inner = donor.data[i-near*4+3] >= 248 && donor.data[i+near*4+3] >= 248
              ? ridge(grain, i / 4, near) : 0;
            // 母稿有明确坡向时保留原来的起伏，避免局部撤纹形成反向台阶。
            const p = i / 4;
            const slope = Math.max(Math.abs(baseLuma[p]-baseLuma[p-step]),
              Math.abs(baseLuma[p]-baseLuma[p+step]));
            const gain = inner * extra < 0
              ? 1 - Math.min(1, Math.abs(inner) / 16) * Math.max(0, 1 - slope / 4) : 1;
            relief += gain * Math.sign(extra) * Math.max(0, Math.abs(extra) - Math.abs(existing));
          }
        }
        detail = 2 * relief / 9 * ridgeGain(peak, relief);
      } else {
        detail = rawLuma(i) - low / 9;
      }
      const residual = Math.max(-16, Math.min(16, detail));
      if (coherent) {
        const rgb = cubicRGB(base, xs[x], ys[y]);
        const protection = woodProtection(base, xs[x], ys[y]);
        // 窄高光集中于配准主干；两侧枝肩仍需完整木纹，避免缩小后变软。
        if (id === 'reading-trunk-detail') q *= protection.coverage;
        const grainDelta = residual * barkWeight(rgb) * protection.glow;
        if (probe) encodeGrain(probe.data, i, rgb, [grainDelta, grainDelta, grainDelta],
          Math.round(255 * q * q * (3 - 2 * q)));
        for (let ch = 0; ch < 3; ch++) {
          tile.data[i + ch] = Math.round(Math.min(255, Math.max(0, rgb[ch] + grainDelta)));
        }
      } else {
        for (let ch = 0; ch < 3; ch++) {
          tile.data[i + ch] = Math.round(Math.min(255, Math.max(0, baseSample(x, y, ch) + residual)));
        }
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

// 前页改为增量后透过更多底纹。按原覆盖率与新透过率之比恢复下层的可见份额。
export function maskGrainOverlaps(layers) {
  for (let j = layers.length - 1; j > 0; j--) {
    const {rect: [l,t,w,h], original, grain} = layers[j];
    for (let i = 0; i < j; i++) {
      const {rect: [x,y,u,v], grain: back} = layers[i];
      if (x >= l+w || y >= t+h || x+u <= l || y+v <= t) continue;
      for (let row = 0; row < back.height; row++) {
        const dy = y + (row + .5) * v / back.height - t;
        if (dy < 0 || dy >= h) continue;
        const sy = dy * grain.height / h - .5;
        for (let col = 0; col < back.width; col++) {
          const k = (row * back.width + col) * 4 + 3;
          if (!back.data[k]) continue;
          const dx = x + (col + .5) * u / back.width - l;
          if (dx < 0 || dx >= w) continue;
          const sx = dx * grain.width / w - .5;
          const cover = sample(original, sx, sy, 3);
          const alpha = sample(grain, sx, sy, 3);
          if (cover > alpha) back.data[k] = Math.round(back.data[k] * (255-cover) / (255-alpha));
        }
      }
    }
  }
}

export function canopyCubic(a,b,c,d,t) {
  return b + .5*t*(c-a + t*(2*a-5*b+4*c-d + t*(3*(b-c)+d-a)));
}

// 用母稿尺度的叶隙与明暗匹配局部位置，低纹理区优先保持原位。
export function alignCanopy(base, leaf, [left, top, w, h]) {
  const {data, width, height} = leaf;
  const sx = width / w, sy = height / h;
  const step = 14, cols = Math.ceil(w / step) + 1, rows = Math.ceil(h / step) + 1;
  const grid = new Float64Array(cols * rows * 2);
  const sample = (x,y) => 4 * (Math.floor((y+.5)*sy)*width + Math.floor((x+.5)*sx));
  for (let gy=0; gy<rows; gy++) for (let gx=0; gx<cols; gx++) {
    let best = Infinity;
    const k = 2*(gy*cols+gx);
    for (let dy=-3; dy<=3; dy++) for (let dx=-3; dx<=3; dx++) {
      let cost = 0, count = 0;
      for (let y=Math.max(3,gy*step-7); y<=Math.min(h-4,gy*step+7); y++) {
        for (let x=Math.max(3,gx*step-7); x<=Math.min(w-4,gx*step+7); x++) {
          const i = 4*((top+y)*base.width+left+x), j = sample(x+dx,y+dy);
          const a = base.data[i+3], b = data[j+3];
          cost += Math.abs(a-b)*.4 + Math.abs(base.data[i+1]-data[j+1])*Math.min(a,b)/255;
          count++;
        }
      }
      const score = cost / count + .65*(dx*dx+dy*dy);
      if (score < best) {
        best = score;
        grid[k] = dx;
        grid[k+1] = dy;
      }
    }
  }
  const source = Buffer.from(data);
  for (let y=0; y<height; y++) for (let x=0; x<width; x++) {
    const u = Math.max(0,(x+.5)/sx-.5)/step, v = Math.max(0,(y+.5)/sy-.5)/step;
    const i = 2*(Math.floor(v)*cols+Math.floor(u));
    const a = u%1, b = v%1;
    const shift = k => (1-b)*((1-a)*grid[k]+a*grid[k+2]) +
      b*((1-a)*grid[k+2*cols]+a*grid[k+2*cols+2]);
    const px = Math.max(0,Math.min(width-1,x+sx*shift(i)));
    const py = Math.max(0,Math.min(height-1,y+sy*shift(i+1)));
    const k = 4*(y*width+x);
    // 仅对连续实体使用三次插值，半透明叶缘仍按预乘颜色采样。
    const stride = 4*width, origin = Math.floor(py)*stride + 4*Math.floor(px);
    let solid = px>=1 && py>=1 && px<width-2 && py<height-2;
    for (let row=-1; solid && row<=2; row++) {
      const j = origin + row*stride;
      solid = source[j-1]>=248 && source[j+3]>=248 && source[j+7]>=248 && source[j+11]>=248;
    }
    if (solid) {
      const line = j => canopyCubic(source[j-4],source[j],source[j+4],source[j+8],px%1);
      for (let c=0; c<3; c++) {
        const j = origin+c;
        const value = canopyCubic(line(j-stride),line(j),line(j+stride),line(j+2*stride),py%1);
        data[k+c] = Math.max(0,Math.min(255,Math.round(value)));
      }
    }
    let r=0,g=0,blue=0,alpha=0;
    for (let dy=0;dy<=1;dy++) for (let dx=0;dx<=1;dx++) {
      const weight = (dx ? px%1 : 1-px%1)*(dy ? py%1 : 1-py%1);
      if (!weight) continue;
      const j = 4*((Math.floor(py)+dy)*width+Math.floor(px)+dx);
      const opacity = weight*source[j+3];
      alpha += opacity;
      r += source[j]*opacity;
      g += source[j+1]*opacity;
      blue += source[j+2]*opacity;
    }
    data[k+3] = Math.round(alpha);
    if (alpha && !solid) {
      data[k] = Math.round(r/alpha);
      data[k+1] = Math.round(g/alpha);
      data[k+2] = Math.round(blue/alpha);
    }
  }
}

// 跨页供图每个母稿像素约九个采样点。只取一像素邻域内的明暗变化，保留底色与遮罩。
export function transferBridgeEdges(tile, donor, base, [left, top, w, h]) {
  const {width, height, data} = donor;
  if (tile.width !== width || tile.height !== height) throw Error('跨页供图尺寸不一致');
  const cols = cubicAxis(width,left,w,base.width), rows = cubicAxis(height,top,h,base.height);
  const green = Float32Array.from({length: width*height}, (_,i) =>
    cubicRGB(base,cols[i%width],rows[Math.floor(i/width)])[1]);
  const luma = i => data[i]*.2126 + data[i+1]*.7152 + data[i+2]*.0722;
  for (let y=4; y<height-4; y++) for (let x=4; x<width-4; x++) {
    const i = 4*(y*width+x);
    if (!tile.data[i+3] || data[i+3]<248) continue;
    let sum = 0, n = 0;
    for (let dy=-4; dy<=4; dy+=2) for (let dx=-4; dx<=4; dx+=2) {
      const j = i+4*(dy*width+dx);
      if (data[j+3]<248) continue;
      sum += luma(j);
      n++;
    }
    // 在原稿有坡度的区域约束增量，防止供图细纹把原来的亮边翻成暗沟。
    const p = i/4;
    let slope = 0;
    for (const d of [2, 2*width, 4, 4*width]) {
      slope = Math.max(slope, Math.abs(green[p+d]-green[p-d]));
    }
    if (!Number.isFinite(slope) || !Number.isFinite(green[p])) continue;
    const detail = tile.data[i+1]-green[p] + 14*Math.tanh((luma(i)-sum/n)/18);
    const limit = 20/(1+slope*slope/100);
    const edge = limit*Math.tanh(detail/limit) - (tile.data[i+1]-green[p]);
    for (let c=0; c<3; c++) {
      tile.data[i+c] = Math.max(0,Math.min(255,Math.round(tile.data[i+c]+edge)));
    }
  }
}

// 每个母稿像素用邻近 5×5 格拟合供图绿值到母稿的线性关系。
// 在高清页插值回归参数，不移动木节。反向、低相关或穿过透明孔时沿用原页。
export function guideBridge(base, donor, tile, [left,top,w,h]) {
  const {width,height,data} = donor;
  if (tile.width!==width || tile.height!==height) throw Error('跨页尺寸不符');
  const sx=width/w, sy=height/h;
  const low = new Float32Array(w*h);
  for (let y=0;y<h;y++) for (let x=0;x<w;x++) {
    let sum=0, n=0;
    for (let j=Math.round(y*sy);j<Math.round((y+1)*sy);j++) {
      for (let i=Math.round(x*sx);i<Math.round((x+1)*sx);i++) {
        const k=4*(j*width+i);
        sum += data[k+3]>=248 ? data[k+1] : NaN;
        n++;
      }
    }
    low[y*w+x]=sum/n;
  }
  const fit={width:w,height:h,data:new Float32Array(4*w*h)};
  for (let y=2;y<h-2;y++) for (let x=2;x<w-2;x++) {
    let a=0,b=0,aa=0,bb=0,ab=0;
    for (let j=y-2;j<=y+2;j++) for (let i=x-2;i<=x+2;i++) {
      const p=4*((top+j)*base.width+left+i);
      const u=low[j*w+i], v=base.data[p+3]>=248 ? base.data[p+1] : NaN;
      a+=u; b+=v; aa+=u*u; bb+=v*v; ab+=u*v;
    }
    const cov=ab-a*b/25, src=aa-a*a/25, dst=bb-b*b/25;
    if (!(cov>0)) continue;
    const gain=Math.min(1,cov/(src+25*16));
    const trust=Math.max(0,2*gain*cov/(dst+25*16)-1);
    fit.data.set([gain*trust,(b-gain*a)*trust/25,trust],4*(y*w+x));
  }
  for (let y=0;y<height;y++) for (let x=0;x<width;x++) {
    const p=4*(y*width+x);
    if (!tile.data[p+3]) continue;
    const u=(x+.5)/sx-.5, v=(y+.5)/sy-.5;
    // 小片苔藓和木节可能落在拟合范围外，结果不得越过供图和现用页的亮度区间。
    const estimate=sample(fit,u,v,0)*data[p+1]+sample(fit,u,v,1)-sample(fit,u,v,2)*tile.data[p+1];
    const span=data[p+1]-tile.data[p+1];
    const delta=Math.max(Math.min(0,span),Math.min(Math.max(0,span),estimate));
    for (let c=0;c<3;c++) tile.data[p+c]=Math.max(0,Math.min(255,Math.round(tile.data[p+c]+delta)));
  }
}

// 三者逐通道取中值。两张供图不一致时不引入单稿独有的亮斑或深沟。
export function sharedBridge(tile, first, second) {
  for (let i=0; i<tile.data.length; i+=4) {
    if (!tile.data[i+3]) continue;
    for (let j=i; j<i+3; j++) {
      const a=first.data[j], b=second.data[j];
      tile.data[j]=Math.max(Math.min(a,b),Math.min(Math.max(a,b),tile.data[j]));
    }
  }
}
