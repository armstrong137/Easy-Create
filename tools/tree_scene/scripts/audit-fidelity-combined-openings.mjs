import fs from 'node:fs';
import assert from 'node:assert/strict';
import { PNG } from 'pngjs';
const q='build/qa/fidelity-execution-baseline/';
const read=file=>PNG.sync.read(fs.readFileSync(file));
const master=read('assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png');
const ids=['crown-front-right-drooping-tip','crown-middle-left-drooping-tip','crown-rear-right-tip','root-right-outer-toe'];
const {width,height}=master, size=width*height;
const results=[];
for(const pose of [0,1,2]){
 const image=read(q+'三梢一根整树-'+pose+'.png');
 const outside=new Uint8Array(size), queue=new Int32Array(size);
 let head=0, tail=0;
 function add(i){if(!outside[i]&&image.data[i*4+3]<8){outside[i]=1;queue[tail++]=i;}}
 for(let x=0;x<width;x++){add(x);add((height-1)*width+x);}
 for(let y=0;y<height;y++){add(y*width);add(y*width+width-1);}
 while(head<tail){
  const i=queue[head++],x=i%width,y=(i/width)|0;
  if(x)add(i-1); if(x+1<width)add(i+1); if(y)add(i-width); if(y+1<height)add(i+width);
 }
 const marked=new PNG({width,height});
 image.data.copy(marked.data);
 const regions=ids.map(id=>{
  const {crop:[x0,y0,w,h]}=JSON.parse(fs.readFileSync(q+id+'-poses.json'));
  let lost=0,newClosed=0,filled=0,largestInterior=0;
  const interior=[];
  for(let y=y0;y<y0+h;y++)for(let x=x0;x<x0+w;x++){
   const p=y*width+x, i=p*4, a=master.data[i+3], b=image.data[i+3];
   if(a<8&&b>=128)filled++;
   if(a<128||b>=8)continue;
   lost++;
   if(!outside[p]){newClosed++;interior.push([x,y]);}
   marked.data.set(outside[p]?[250,193,0,255]:[237,32,69,255],i);
  }
  const keys=new Set(interior.map(([x,y])=>y*width+x));
  for(const start of keys){
   keys.delete(start);
   const pending=[start];
   for(let i=0;i<pending.length;i++)for(const n of [pending[i]-1,pending[i]+1,pending[i]-width,pending[i]+width]){
    if(keys.delete(n))pending.push(n);
   }
   largestInterior=Math.max(largestInterior,pending.length);
  }
  return {id,lost,openToOutside:lost-newClosed,newClosed,filled,largestInterior,interior};
 });
 if(pose===1)assert(image.data.equals(master.data));
 fs.writeFileSync(q+'G1成熟冠根-透空归属-'+pose+'.png',PNG.sync.write(marked));
 results.push({pose,regions});
}
fs.writeFileSync(q+'G1成熟冠根-透空归属.json',JSON.stringify(results,null,2));
console.log(JSON.stringify(results.map(r=>({pose:r.pose,regions:r.regions.map(({interior,...m})=>m)}))));

