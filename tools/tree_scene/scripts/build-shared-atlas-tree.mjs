import { readFile, writeFile, mkdir } from 'node:fs/promises';

// 完整样件增加左主枝和承托木牌，沿用已归档木体的实际边界。
const roundTwo=process.argv.includes('--round-two');
const input='docs/Reports/Codex/共享图集根颈接合验证',output=roundTwo ? 'build/qa/shared-atlas-tree-round2-proof' : 'build/qa/shared-atlas-tree-proof';
await mkdir(output,{recursive:true});
const meta=JSON.parse(await readFile(`${input}/mesh.json`)),binary=await readFile(`${input}/mesh.bin`);
const values=name=>{const s=meta.sections[name];return Array.from({length:s.length},(_,i)=>binary.readFloatLE(s.offset+i*4));};
const poses=meta.vertexPoseSections.map(values),normals=values('normals'),corners=values('corners');
const splits=[],left=[];
for(let row=36;row<40;row++) {
  const a=row*9,b=(row+1)*9,index=poses[0].length/3;
  for(const pose of poses) for(let axis=0;axis<3;axis++) pose.push((pose[a*3+axis]+pose[b*3+axis])/2);
  for(let axis=0;axis<3;axis++) normals.push((normals[a*3+axis]+normals[b*3+axis])/2);
  splits.push({a,b,index});left.push(a,index);
}
left.push(40*9);
const faces=[],domains=meta.materialDomains.map(d=>({...d,faceCount:0}));
for(let f=0;f<meta.triangleCount;f++) {
  const face=[0,3,6].map(k=>corners[f*9+k]),split=splits.find(s=>face.includes(s.a)&&face.includes(s.b));
  const domain=meta.materialDomains.findIndex(d=>f>=d.faceStart&&f<d.faceStart+d.faceCount);
  if(split) {
    const other=face.find(i=>i!==split.a&&i!==split.b),ai=face.indexOf(split.a);
    const chain=face[(ai+1)%3]===split.b ? [split.a,split.index,split.b] : [split.b,split.index,split.a];
    faces.push([other,chain[0],chain[1]],[other,chain[1],chain[2]]);domains[domain].faceCount+=2;
  }else{faces.push(face);domains[domain].faceCount++;}
}
let offset=0;for(const d of domains){d.faceStart=offset;offset+=d.faceCount;}
const first=poses[0].length/3,lengths=[.14,.18,.82,2.05];
domains.push({name:'左主枝',faceStart:faces.length,faceCount:384,parent:0,boundary:left});
for(const [frame,pose] of poses.entries()) {
  const base=left.map(i=>pose.slice(i*3,i*3+3)),center=[0,1,2].map(axis=>base.reduce((s,p)=>s+p[axis],0)/9);
  const dx=base[8][0]-base[0][0],dz=base[8][2]-base[0][2],span=Math.hypot(dx,dz),tx=dx/span,tz=dz/span,nx=-tz,nz=tx;
  for(let row=1;row<=24;row++) {
    const t=row/24,reach=.12*t+.88*t*t,bend=.5*t*t*t;
    const x=center[0]+lengths[frame]*(nx*reach+tx*bend),z=center[2]+lengths[frame]*(nz*reach+tz*bend);
    const vx=nx*(.12+1.76*t)+tx*1.5*t*t,vz=nz*(.12+1.76*t)+tz*1.5*t*t,n=Math.hypot(vx,vz);
    const cx=vz/n,cz=-vx/n,half=span*.5*(1-.96*t),b=Math.min(1,t*5),blend=b*b*(3-2*b);
    for(let col=0;col<9;col++) {
      const u=col/4-1;
      pose.push(x+cx*half*u+(base[col][0]-center[0]-tx*span*.5*u)*(1-blend),
        center[1]-half*Math.sqrt(Math.max(0,1-u*u))*blend,
        z+cz*half*u+(base[col][2]-center[2]-tz*span*.5*u)*(1-blend));
      if(frame===poses.length-1) normals.push(cx*u,-Math.sqrt(Math.max(0,1-u*u)),cz*u);
    }
  }
}
for(let row=0;row<24;row++) {
  const previous=row===0 ? left : Array.from({length:9},(_,i)=>first+(row-1)*9+i),current=Array.from({length:9},(_,i)=>first+row*9+i);
  for(let c=0;c<8;c++) faces.push([previous[c],current[c+1],current[c]],[previous[c],previous[c+1],current[c+1]]);
}
const plaqueBase=[746,755,764,773,782],top=Array.from({length:5},(_,i)=>poses[0].length/3+i),heights=[.012,.018,.42,1.1];
domains.push({name:'承托木牌',faceStart:faces.length,faceCount:8,parent:1,boundary:plaqueBase});
for(const [frame,pose] of poses.entries()) {
  const z=Math.max(...plaqueBase.map(i=>pose[i*3+2]));
  for(const [col,index] of plaqueBase.entries()) {
    const u=col/2-1;pose.push(pose[index*3],pose[index*3+1]-.015,z+heights[frame]*(1-.1*u*u));
    if(frame===poses.length-1) normals.push(0,-1,0);
  }
}
for(let col=0;col<4;col++) faces.push([plaqueBase[col],top[col+1],top[col]],[plaqueBase[col],plaqueBase[col+1],top[col+1]]);
const rest=poses.at(-1),newCorners=faces.flatMap(face=>face.flatMap(i=>[
  i,((rest[i*3]<0 ? rest[i*3]*.93 : rest[i*3])*95+210)/700,((6.9-rest[i*3+2])*95+20)/720,
]));
const arrays={normals,corners:newCorners,...Object.fromEntries(poses.map((p,i)=>[`positions${i}`,p]))},sections={},payload=[];
for(const [name,data] of Object.entries(arrays)) {sections[name]={offset:payload.length*4,length:data.length};payload.push(...data);}
const bytes=Buffer.alloc(payload.length*4);payload.forEach((v,i)=>bytes.writeFloatLE(v,i*4));
const metadata={...meta,format:roundTwo ? '共享图集整树样件第二轮' : '共享图集整树样件首轮',vertexCount:poses[0].length/3,triangleCount:faces.length,
  sections,byteLength:bytes.length,materialDomains:domains,plaque:{base:plaqueBase,top,title:'第一节'},
  canopyAttachments:[
    {vertex:580,component:0,width:2.0,front:true},{vertex:508,component:1,width:1.8,front:false},
    {vertex:roundTwo ? 454 : 450,component:2,width:1.75,mirror:true,front:true},
    {vertex:roundTwo ? 769 : 796,component:3,width:1.9,front:false},{vertex:742,component:4,width:1.7,front:false},
    {vertex:697,component:5,width:1.65,front:false},{vertex:roundTwo ? 982 : 1018,component:6,width:1.7,front:true},
    {vertex:955,component:7,width:1.55,front:false},{vertex:first+(roundTwo ? 19 : 23)*9+4,component:8,width:2.0,mirror:true,front:false},
    {vertex:first+17*9+4,component:0,width:1.75,front:true},{vertex:first+10*9+4,component:5,width:1.5,mirror:true,front:false},
  ],scope:`完整样件${roundTwo ? '第二轮' : '首轮'}：共享木体、冠层及承托枝牌，视觉待审查`,
  samples:poses.map((p,frame)=>({age:meta.poseFrames[frame].age,vertices:Array.from({length:p.length/3},(_,i)=>({index:i,position:p.slice(i*3,i*3+3)}))}))};
await writeFile(`${output}/mesh.bin`,bytes);await writeFile(`${output}/mesh.json`,JSON.stringify(metadata));
console.log(JSON.stringify({vertices:metadata.vertexCount,triangles:metadata.triangleCount,leftBoundary:left,plaqueBase}));
