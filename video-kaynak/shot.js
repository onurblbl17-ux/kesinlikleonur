const {chromium}=require('playwright');const http=require('http');const fs=require('fs');const path=require('path');
const root=process.argv[2],out=process.argv[3],times=process.argv[4];
const srv=http.createServer((q,r)=>{const f=path.join(root,decodeURIComponent(q.url.split('?')[0]));fs.readFile(f,(e,d)=>{if(e){r.writeHead(404);r.end();return;}
 r.writeHead(200,{'Content-Type':f.endsWith('.html')?'text/html':f.endsWith('.js')?'text/javascript':'application/octet-stream'});r.end(d);});}).listen(8765);
(async()=>{const b=await chromium.launch({args:['--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
 const p=await b.newPage({viewport:{width:1080,height:1920}});p.on('console',m=>console.log('C:',m.text()));p.on('pageerror',e=>console.log('ERR',e.message));
 await p.goto('http://localhost:8765/index.html');await p.waitForFunction('window.ready',null,{timeout:60000});
 let list;if(times.startsWith('all:')){const [n,fps]=times.slice(4).split(',').map(Number);list=[...Array(n).keys()].map(i=>i/fps);}else list=times.split(',').map(Number);
 fs.mkdirSync(out,{recursive:true});const t0=Date.now();
 for(let i=0;i<list.length;i++){await p.evaluate(t=>window.renderAt(t),list[i]);await p.screenshot({path:`${out}/f_${String(i).padStart(4,'0')}.jpg`,type:'jpeg',quality:92});
  if(i%60==0)console.log(i,((Date.now()-t0)/(i+1)).toFixed(0)+'ms/f');}
 await b.close();srv.close();})();
