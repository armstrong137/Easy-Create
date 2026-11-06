import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { PNG } from 'pngjs';

// 轮廓定义为 alpha>=128 且四邻域含透明或画布外像素的像素中心。
function boundary(p) {
  const mask = new Uint8Array(p.width * p.height);
  const solid = (x, y) => x >= 0 && y >= 0 && x < p.width && y < p.height && p.data[(y * p.width + x) * 4 + 3] >= 128;
  for (let y = 0; y < p.height; y++) for (let x = 0; x < p.width; x++) {
    if (solid(x, y) && (!solid(x-1,y) || !solid(x+1,y) || !solid(x,y-1) || !solid(x,y+1))) mask[y*p.width+x] = 1;
  }
  return mask;
}
// 八邻域多源广度搜索，得到精确切比雪夫像素距离，时间和空间均为 O(像素数)。
function distances(mask, w, h) {
  const d = new Int32Array(mask.length).fill(-1), queue = new Int32Array(mask.length);
  let head = 0, tail = 0;
  for (let i=0;i<mask.length;i++) if (mask[i]) { d[i]=0; queue[tail++]=i; }
  while (head<tail) {
    const i=queue[head++], x=i%w, y=Math.floor(i/w);
    for (let dy=-1;dy<=1;dy++) for (let dx=-1;dx<=1;dx++) {
      const xx=x+dx, yy=y+dy, j=yy*w+xx;
      if (xx>=0 && yy>=0 && xx<w && yy<h && d[j]<0) { d[j]=d[i]+1; queue[tail++]=j; }
    }
  }
  return d;
}
try {
  const [expected, actual, ...args] = process.argv.slice(2);
  const options = { '--out': null, '--foreground-mask': null, '--interior-alpha': 254, '--max-error': 0, '--p99-error': 0, '--max-contour-error': 0 };
  for (let i=0;i<args.length;i+=2) {
    if (!(args[i] in options) || args[i+1] === undefined) throw Error('参数无效');
    options[args[i]]=['--out','--foreground-mask'].includes(args[i])?args[i+1]:Number(args[i+1]);
  }
  if (!expected || !actual || !options['--out'] || Object.entries(options).some(([k,v])=>!['--out','--foreground-mask'].includes(k) && (!Number.isFinite(v)||v<0))) throw Error('用法：node compare-fidelity-png.mjs expected.png actual.png --out directory [--max-error N --p99-error N --max-contour-error N]');
  if(!Number.isInteger(options['--interior-alpha'])||options['--interior-alpha']<1||options['--interior-alpha']>255) throw Error('interior-alpha必须为1至255整数');
  const a=PNG.sync.read(readFileSync(expected)), b=PNG.sync.read(readFileSync(actual));
  const mask=options['--foreground-mask'] ? PNG.sync.read(readFileSync(options['--foreground-mask'])) : null;
  const out=options['--out']; mkdirSync(out,{recursive:true});
  let result={ expected, actual, expectedSize:[a.width,a.height], actualSize:[b.width,b.height], thresholds:{maxError:options['--max-error'],p99Error:options['--p99-error'],contourError:options['--max-contour-error']} };
  if (a.width!==b.width || a.height!==b.height) result={...result,passed:false,reason:'size_mismatch'};
  else if(mask&&(mask.width!==a.width||mask.height!==a.height)) result={...result,passed:false,reason:'mask_size_mismatch'};
  else {
    const n=a.width*a.height, hist=new Uint32Array(256), heat=new PNG({width:a.width,height:a.height});
    let sum=0,maxError=0,changed=0;
    for(let i=0;i<n;i++) { let m=0; for(let c=0;c<4;c++){const e=Math.abs(a.data[i*4+c]-b.data[i*4+c]);sum+=e;m=Math.max(m,e);} hist[m]++;maxError=Math.max(maxError,m);if(m)changed++;heat.data.set([m,0,0,255],i*4); }
    let count=0,p99Error=0;for(;p99Error<255;p99Error++){count+=hist[p99Error];if(count>=Math.ceil(n*.99))break;}

    let internalPixelCount=0,internalMaxError=0,internalP99Error=0;
    if(mask){
      const ih=new Uint32Array(256),opaque=(x,y)=>mask.data[(y*a.width+x)*4+3]>=options['--interior-alpha'];
      for(let y=1;y<a.height-1;y++)for(let x=1;x<a.width-1;x++){
        if(!opaque(x,y)||!opaque(x-1,y)||!opaque(x+1,y)||!opaque(x,y-1)||!opaque(x,y+1))continue;
        let m=0;for(let c=0;c<4;c++)m=Math.max(m,Math.abs(a.data[(y*a.width+x)*4+c]-b.data[(y*a.width+x)*4+c]));
        internalPixelCount++;ih[m]++;internalMaxError=Math.max(internalMaxError,m);
      }
      let count=0;for(;internalP99Error<255;internalP99Error++){count+=ih[internalP99Error];if(count>=Math.ceil(internalPixelCount*.99))break;}
    }
    const transparent=p=>{for(let i=3;i<p.data.length;i+=4)if(p.data[i]<255)return true;return false;};
    const available=transparent(a)||transparent(b);let contourError=0,rawContourError=0;
    if(available&&changed){
      const ab=boundary(a),bb=boundary(b),ad=distances(ab,a.width,a.height),bd=distances(bb,a.width,a.height);
      for(let i=0;i<n;i++){if(ab[i])contourError=Math.max(contourError,bd[i]<0?Infinity:bd[i]);if(bb[i])contourError=Math.max(contourError,ad[i]<0?Infinity:ad[i]);}
      rawContourError=contourError;
      const aq=ab.slice(),bq=bb.slice();
      // 仅同位置127/128一档阈值跨越作为量化等价目标，原始距离另行保留。
      for(let i=0;i<n;i++){
        const aa=a.data[i*4+3],ba=b.data[i*4+3];
        if(Math.abs(aa-ba)===1 && Math.min(aa,ba)===127){aq[i]=1;bq[i]=1;}
      }
      const qad=distances(aq,a.width,a.height),qbd=distances(bq,a.width,a.height);contourError=0;
      for(let i=0;i<n;i++){if(ab[i])contourError=Math.max(contourError,qbd[i]<0?Infinity:qbd[i]);if(bb[i])contourError=Math.max(contourError,qad[i]<0?Infinity:qad[i]);}
    }
    result={...result,meanError:sum/(n*4),maxError,p99Error,changedPixelRatio:changed/n,
      ...(mask?{internalPixelCount,internalMaxError,internalP99Error,foregroundMask:options['--foreground-mask']}:{}),
      interiorAlpha:options['--interior-alpha'],quantizationTolerance:1,rawContourError:available&&Number.isFinite(rawContourError)?rawContourError:null,
      colorThresholdScope:mask?'mask_opaque_four_neighbor_interior':'whole_image',
      contourError:available&&Number.isFinite(contourError)?contourError:null,contourScope:available?'input_alpha_boundary':'unavailable_opaque_inputs',
      contourMetric:'alpha>=128 四邻域边界的双向最大最近切比雪夫像素距离；同位置127/128一档跨越视为量化等价目标，rawContourError保留原始距离；空对非空为无限距离，JSON记null；有底图不提供树轮廓测量',
      passed:(!mask||internalPixelCount>0)&&(mask?internalMaxError:maxError)<=options['--max-error']&&(mask?internalP99Error:p99Error)<=options['--p99-error']&&(!available||contourError<=options['--max-contour-error'])};
    if(mask&&!internalPixelCount)result.reason='empty_mask_interior';
    writeFileSync(join(out,'heatmap.png'),PNG.sync.write(heat));
  }
  writeFileSync(join(out,'result.json'),JSON.stringify(result,null,2)+'\n');console.log(JSON.stringify(result));process.exitCode=result.passed?0:1;
} catch(error) { console.error(error.message);process.exitCode=1; }
