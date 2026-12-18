import http from 'node:http';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
const root=path.join(path.dirname(fileURLToPath(import.meta.url)),'dist');
const allowed=new Set(['/','/index.html','/style.css','/app.js','/catalog.js','/manifest.webmanifest','/vendor/hls.min.js','/vendor/HLS-LICENSE.txt',...['hero','movie','series','live','radio','kids'].map(k=>'/art/wonder-'+k+'.jpg')]);
const mime={'.html':'text/html; charset=utf-8','.js':'application/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.jpg':'image/jpeg','.webmanifest':'application/manifest+json','.txt':'text/plain; charset=utf-8'};
http.createServer(async(req,res)=>{
  let url;try{url=new URL(req.url,'http://localhost')}catch{res.writeHead(400);res.end();return}
  const p=url.pathname;
  const headers={'Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff','X-Frame-Options':'DENY','Cache-Control':'no-store',
    'Content-Security-Policy':"default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; media-src https: blob:; connect-src https:; worker-src 'self' blob:; manifest-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'"};
  if(req.method!=='GET'||!allowed.has(p)||url.search){res.writeHead(404,headers);res.end();return}
  try{const file=p==='/'?'index.html':p.slice(1);const body=await readFile(path.join(root,file));res.writeHead(200,{...headers,'Content-Type':mime[path.extname(file)]||'application/octet-stream'});res.end(body)}
  catch{res.writeHead(404,headers);res.end('Build web first.')}
}).listen(Number(process.env.PORT||4173),process.env.HOST||'127.0.0.1',()=>console.log('SandokEldonia web preview ready'));
