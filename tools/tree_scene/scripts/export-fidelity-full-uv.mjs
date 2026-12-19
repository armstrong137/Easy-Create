import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { auditFidelityArt } from './audit-fidelity-art.mjs';
import { PNG } from 'pngjs';
import { transferBridgeEdges, alignCanopy, transferCanopy, maskGrainOverlaps, rebaseRootDetail, alignReadingTrunk, readingTrunkDetail } from './export-fidelity-reference-layers.mjs';

const probeGrain = process.argv[3] === '--direct-grain';
const canopyStudy = process.argv[3] === '--canopy-study';
const bridgeStudy = process.argv[3] === '--bridge-study';
const wide = bridgeStudy || probeGrain || canopyStudy || process.argv[3] === '--wide-chapters';
const paired = wide || process.argv[3] === '--paired-support';
if (process.argv.length !== (paired ? 4 : 3)) throw Error('请指定三龄复验工程目录');
const output = resolve(process.argv[2]);
const work = mkdtempSync(join(tmpdir(), 'tree-rebuild-'));
function run(name, ...args) {
  const file = fileURLToPath(new URL('export-fidelity-' + name + '.mjs', import.meta.url));
  execFileSync(process.execPath, [file, ...args], {stdio: 'inherit'});
}

try {
  run('reference-candidate', work, '--layered', '--ground-contact', '--upper-join-fade',
    '--trunk-detail', '--left-shoulder-detail', '--right-shoulder-detail', '--middle-crown-detail',
    '--middle-left-detail', '--reading-root-framing', '--middle-layers', '--root-native-color');
  // 各导出器只写新增页和更新后的清单，按冻结顺序叠加到同一份底稿。
  const middle = join(work, 'tree_fidelity_middle');
  const mature = join(work, 'tree_fidelity_candidate');
  cpSync(join(work, 'middle'), middle, {recursive: true});
  cpSync(join(work, 'mature'), mature, {recursive: true});
  run('middle-v3', middle, join(work, 'join'), '--lower-trunk-detail');
  run('mature-side-roots', mature, join(work, 'roots'));
  cpSync(join(work, 'join'), middle, {recursive: true});
  cpSync(join(work, 'roots'), mature, {recursive: true});
  run('lower-wood-detail', work, join(work, 'wood'));
  for (const age of ['middle', 'candidate']) {
    const name = 'tree_fidelity_' + age;
    cpSync(join(work, 'wood', name), join(work, name), {recursive: true});
  }
  run('root-neck-residual', mature, join(work, 'neck'));
  cpSync(join(work, 'neck'), mature, {recursive: true});
  if (paired) {
    // 只继承同母稿的高清树体细节，旧中龄框专用的接头补绘不随新框加载。
    const pair = join(work, 'pair');
    run('reference-candidate', join(work, 'phone'), '--phone-support');
    run('reference-candidate', join(work, 'branches'), '--branch-view', ...(wide ? ['--wide-chapters'] : []));
    run('reference-candidate', pair, '--layered', '--ground-contact', '--middle-layers',
      '--reading-root-framing', '--paired-support');
    for (const [age, source] of [['middle', middle], ['mature', mature]]) {
      const dir = join(pair, age);
      const file = join(dir, 'tree_art.json');
      const art = JSON.parse(readFileSync(file));
      const full = JSON.parse(readFileSync(join(source, 'tree_art.json')));
      if (art.masterSha256 !== full.masterSha256) throw Error('补绘与母稿不一致');
      // 手机使用同母稿的短托枝，保持完整开孔网格、原生纸窗和框宽。
      const base = join(work, 'phone', age);
      const compact = JSON.parse(readFileSync(join(base, 'tree_art.json')));
      const anchors = age === 'middle'
        ? [[485, 425], [464, 900], [548, 420], [526, 800]]
        : [[460, 535], [445, 1000], [530, 555], [530, 975]];
      const body = PNG.sync.read(readFileSync(join(dir, 'master.png')));
      const page = compact.pages.find(p => p.id === 'left');
      cpSync(join(base, page.path), join(dir, 'compact-left.png'));
      art.pages.push({...page, id: 'compact-left', path: 'compact-left.png'});
      const oak = compact.pages.find(p => p.id === 'oak-left');
      cpSync(join(base, oak.path), join(dir, oak.path));
      art.pages.push(oak);
      const patches = compact.patches.filter(p => p.id.startsWith('chapter-') || p.id.startsWith('section-'));
      for (const patch of patches) {
        if (patch.pageId === 'paper') continue;
        const left = patch.id.startsWith('chapter-');
        if (patch.pageId === 'left') patch.pageId = 'compact-left';
        const [x, y] = compact.plaques.find(p => p.id === patch.id).framePort;
        const direction = left ? 1 : -1;
        patch.supportFade = [[x - direction * 9, y], [x + direction * 6, y]];
      }
      function attach(plaque, [x, y]) {
        for (let dy = -4; dy <= 4; dy++) for (let dx = -4; dx <= 4; dx++) {
          if (body.data[((y + dy) * body.width + x + dx) * 4 + 3] < 230) {
            throw Error(age + plaque.id + ' 阅读挂点不在实体内');
          }
        }
        return {...plaque, readingPort: [x, y]};
      }
      const plaques = compact.plaques.map((p, i) => attach(p, anchors[i]));
      art.compactReading = {patches, plaques};
      art.readingDetail = full.readingDetail.filter(tile => tile.id !== 'join-native-detail');
      for (const tile of art.readingDetail) {
        const page = full.pages.find(p => p.id === tile.id);
        art.pages = art.pages.filter(p => p.id !== tile.id);
        art.pages.push(page);
        cpSync(join(source, page.path), join(dir, page.path));
      }
      writeFileSync(file, JSON.stringify(art));
      // 承托构图与标准阅读分开，复用同一份树体、纸面与高清补绘。
      const study = join(work, 'branches', age);
      const variant = JSON.parse(readFileSync(join(study, 'tree_art.json')));
      const {compactReading, ...scene} = art;
      if (wide) {
        // 标准清单保留原左框，独立阅读清单另存高清下章，避免同名页覆盖。
        const left = variant.pages.find(p => p.id === 'left');
        cpSync(join(study, left.path), join(dir, 'wide-left.png'));
        scene.pages = scene.pages.map(p => p.id === 'left' ? {...left, path: 'wide-left.png'} : p);
      }
      scene.pages = scene.pages.filter(p => !['compact-left', 'oak-left', 'lower-left', 'right'].includes(p.id));
      for (const id of ['slender-left', 'bud-right', 'flat-right']) {
        const extra = variant.pages.find(p => p.id === id);
        cpSync(join(study, extra.path), join(dir, extra.path));
        scene.pages.push(extra);
      }
      scene.patches = scene.patches.map(p => variant.patches.find(q => q.id === p.id) ?? p);
      const studyPorts = age === 'middle'
        ? [[462, 400], [446, 920], [548, 402], [530, 794]]
        : anchors;
      // 母干纹路以母稿像素标注，起点复用实体挂点，不随牌面单独缩放。
      const grain = age === 'middle' ? [
        [[477,414],[486,422],[479,440],[471,454],[467,473],[472,496]],
        [[454,903],[455,882],[463,866],[467,849],[463,831]],
        [[525,415],[513,418],[506,422]],
        [[517,809],[508,827],[505,833]],
      ] : [
        [[465,583],[461,596],[473,615],[480,636]],
        [[453,977],[455,955],[466,935],[474,908],[481,889]],
        [[523,576],[521,605],[511,620],[506,635]],
        [[520,950],[516,928],[509,911],[505,887],[496,868]],
      ];
      scene.plaques = variant.plaques.map((p, i) => {
        const trunkVein = [studyPorts[i], ...grain[i]];
        for (let j = 1; j < trunkVein.length; j++) {
          const [x, y] = trunkVein[j - 1], [u, v] = trunkVein[j];
          const steps = Math.ceil(Math.hypot(u - x, v - y));
          for (let k = 1; k <= steps; k++) {
            const a = Math.round(x + (u - x) * k / steps), b = Math.round(y + (v - y) * k / steps);
            if (body.data[(b * body.width + a) * 4 + 3] < 230) throw Error(age + p.id + ' 光路离开实体 ' + [a, b]);
          }
        }
        return {...attach(p, studyPorts[i]), branchStudy: true, trunkVein};
      });
      if (wide && age === 'mature') {
        const source = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
        const records = JSON.parse(readFileSync(new URL('manifest.json', source))).sources;
        function readGrain(id) {
          const record = records.find(p => p.id === 'mature-' + id + '-v1');
          const bytes = readFileSync(new URL(record.path, source));
          if (createHash('sha256').update(bytes).digest('hex') !== record.sha256) throw Error(id + ' 木纹哈希不符');
          return PNG.sync.read(bytes);
        }
        const probes = new Map();
        function probe(id, {width, height}) {
          if (!probeGrain) return null;
          const image = new PNG({width, height});
          probes.set(id, image);
          return image;
        }
        // 标准清单保持原页。高清阅读的主干与两肩统一提取双侧沟槽，配准参数只适用于主干。
        for (const part of ['trunk', 'left-shoulder', 'right-shoulder']) {
          const trunk = part === 'trunk';
          const tile = scene.readingDetail.find(t => t.id === (trunk ? 'reading-trunk' : part) + '-detail');
          const page = scene.pages.find(p => p.id === tile.id);
          const donor = readGrain(trunk ? 'reading-trunk-donor' : part + '-reading-donor');
          readingTrunkDetail(body, trunk ? alignReadingTrunk(donor) : donor, tile.rect,
            [page.width, page.height], (_, data) => {
              page.path = 'wide-' + part + '.png';
              page.sha256 = createHash('sha256').update(data).digest('hex');
              writeFileSync(join(dir, page.path), data);
            }, tile.id, null, true, probe(tile.id, page));
        }
        // 只在独立高清清单中引用新页，冻结产物继续由标准清单核验。
        for (const id of ['root-neck-detail', 'mature-left-root-current-detail',
          'mature-right-root-current-detail', 'mature-lower-trunk-detail']) {
          const page = scene.pages.find(p => p.id === id);
          const tile = PNG.sync.read(readFileSync(join(dir, page.path)));
          rebaseRootDetail(body, tile, scene.readingDetail.find(t => t.id === id).rect, probe(id, tile));
          const data = PNG.sync.write(tile);
          page.path = 'wide-' + page.path;
          page.sha256 = createHash('sha256').update(data).digest('hex');
          writeFileSync(join(dir, page.path), data);
        }
        function addGrain(id, rect, minimum, band) {
          const donor = readGrain(id);
          const bridge = bridgeStudy && id === 'trunk-bridge';
          if (bridge) alignCanopy(body, donor, rect);
          scene.readingDetail.push(readingTrunkDetail(body, donor, rect, minimum, (id, data) => {
            if (bridge) {
              const tile = PNG.sync.read(data);
              transferBridgeEdges(tile, donor, body, rect);
              data = PNG.sync.write(tile);
            }
            const path = id + '.png';
            writeFileSync(join(dir, path), data);
            scene.pages.push({id, path, width: donor.width, height: donor.height,
              sha256: createHash('sha256').update(data).digest('hex')});
          }, id, band, true, probe(id, donor)));
        }
        // 正视母稿中央分叉下部，沿两干木缘排除左侧叶丛和右侧开孔。
        addGrain('central-fork', [448,392,192,192], [955,955],
          [[62,138,138],[76,131,187],[89,128,192],[100,121,192],
          [112,122,192],[123,125,192],[130,130,130]]);
        // 跨过母稿 y=790 至 818 的缺口，右侧交给原低右枝覆盖。
        addGrain('trunk-bridge', [420,750,160,110], [796,547]);
        // 母稿局部截面依次为横坐标、木体上缘、木体下缘。按最高 4.97 倍投影留足采样。
        addGrain('low-right-grain', [545,720,270,180], [1342,895],
          [[0,107,180],[38,78,180],[76,64,158],[109,50,131],[150,29,105],
          [174,20,74],[203,13,56],[231,20,40],[270,0,24]]);
        if (probeGrain) {
          maskGrainOverlaps(scene.readingDetail.map(({id, rect}) => ({
            rect, grain: probes.get(id),
            original: PNG.sync.read(readFileSync(join(dir, scene.pages.find(p => p.id === id).path))),
          })));
        }
        for (const [id, image] of probes) {
          writeFileSync(join(dir, id + '.grain.png'), PNG.sync.write(image));
        }
        // 按母稿孔洞与叶群配准，中冠左移 1，冠顶下移 14。srcATop 保留母稿透空。
        for (const [id, left, top] of [
          ['east-canopy', 632, 224], ['west-canopy', 212, 224],
          ['mid-canopy', 421, 224], ['top-canopy', 422, 28],
        ]) {
          const path = id + '.png';
          const leaf = readGrain(id);
          const {width, height} = leaf;
          const span = 246;
          if (width !== height || width < span * 4.97) throw Error('冠层原生尺寸不足 ' + id);
          if (canopyStudy) {
            const rect = [left, top, span, span];
            alignCanopy(body, leaf, rect);
            transferCanopy(body, leaf, rect);
          }
          let covered = 0;
          for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
            const edge = Math.min(x, y, width - 1 - x, height - 1 - y) * span / width;
            const t = Math.max(0, Math.min(1, (edge - 2) / 18));
            const k = 4 * (y * width + x) + 3;
            leaf.data[k] = Math.round(leaf.data[k] * t * t * (3 - 2 * t));
            if (leaf.data[k]) covered++;
          }
          const data = PNG.sync.write(leaf);
          writeFileSync(join(dir, path), data);
          scene.pages.push({id, path, width, height, sha256: createHash('sha256').update(data).digest('hex')});
          scene.readingDetail.push({id, rect: [left,top,span,span], covered});
        }
      }
      const studyFile = join(dir, 'tree_branches.json');
      writeFileSync(studyFile, JSON.stringify(scene));
      auditFidelityArt(studyFile);
      if (age === 'mature') {
        // 只在独立疏冠清单中定义两侧冠层遮挡，原位和承托基线不改动。
        const source = new URL('../../../assets/source/magic_tree/fidelity_v1/', import.meta.url);
        const records = JSON.parse(readFileSync(new URL('manifest.json', source))).sources;
        function addReadingPage(id) {
          const record = records.find(p => p.id === id);
          const bytes = readFileSync(new URL(record.path, source));
          if (createHash('sha256').update(bytes).digest('hex') !== record.sha256) throw Error('阅读源稿哈希不符');
          const {width, height} = PNG.sync.read(bytes);
          const path = id + '.png';
          writeFileSync(join(dir, path), bytes);
          scene.pages.push({id, path, width, height, sha256: record.sha256});
          return {width, height, record};
        }
        function addCrown(id, x, y, span, crownCut) {
          const {width, height, record} = addReadingPage(id);
          scene.readingDetail.push({id, rect: [x, y, span, span * height / width],
            covered: record.alpha.total - record.alpha.zeroPixels, crownCut});
        }
        addCrown('mature-left-airy-v1', 3, 511, 425, [[165,560],[188,587],[183,603],[190,618],[178,639],[191,655],[207,672],[226,679],[253,683],[278,696],[301,691],[322,687],[355,692],[416,677],[424,653],[415,615],[376,579],[345,570],[317,580],[305,588],[301,598],[298,600],[294,598],[294,591],[288,593],[285,591],[288,586],[294,582],[285,581],[277,584],[272,582],[269,575],[262,577],[258,575],[261,566],[252,556],[240,550],[224,549],[191,551]]);
        addCrown('mature-right-airy-v1', 633, 335, 266, [
          [601,515],[610,496],[627,472],[637,454],[663,433],[681,417],
          [697,408],[712,403],[726,411],[734,408],[730,397],[743,402],
          [753,400],[756,391],[751,382],[780,381],[803,369],[891,397],
          [897,533],[849,532],[837,509],[823,508],[812,513],[804,509],[799,513],[792,511],[783,515],[777,511],[773,518],[768,518],[754,530],[743,538],[730,542],
          [718,542],[712,545],[708,544],[703,543],[699,544],[695,543],[691,545],[686,545],[683,547],[679,548],[675,549],[673,550],[670,553],[655,570],
          [642,575],[635,577],[629,573],[624,578],[617,579],[612,584],[603,586],[593,596],[587,556],
        ]);
        const airyFile = join(dir, 'tree_airy.json');
        writeFileSync(airyFile, JSON.stringify(scene));
        auditFidelityArt(airyFile);
        if (wide) {
          const id = 'mature-right-fringe-v1';
          const {width, height, record} = addReadingPage(id);
          const edge = {id, rect: [561, 337, 206, 206 * height / width],
            rearFoliage: true, covered: record.alpha.total - record.alpha.zeroPixels};
          const file = join(dir, 'tree_fringe.json');
          writeFileSync(file, JSON.stringify({...scene, readingDetail: [...scene.readingDetail, edge]}));
          scene.pages.pop();
          auditFidelityArt(file);
        }
        // 只取地表周围的有效带，等比投影到地线内，保留疏冠原清单。
        const soil = 'mature-ground-soil-v1';
        const {width, record} = addReadingPage(soil);
        scene.readingDetail.push({id: soil, rect: [178, 1280, 580, 208 * 580 / width],
          soilSource: [0, 264, width, 208], covered: record.alpha.solidAtLeast240Pixels});
        const soilFile = join(dir, 'tree_soil.json');
        writeFileSync(soilFile, JSON.stringify(scene));
        auditFidelityArt(soilFile);
      }
    }
  }
  for (const age of ['seedling', 'middle', 'candidate']) {
    const name = 'tree_fidelity_' + age;
    const dir = paired ? join(work, 'pair', age === 'candidate' ? 'mature' : age)
      : join(work, age === 'seedling' ? age : name);
    auditFidelityArt(join(dir, 'tree_art.json'));
    cpSync(dir, join(output, name), {recursive: true});
  }
} finally {
  rmSync(work, {recursive: true, force: true});
}
