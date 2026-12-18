import {mkdir,cp,rm} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
const here=path.dirname(fileURLToPath(import.meta.url));
const dist=path.join(here,'dist');
await rm(dist,{recursive:true,force:true});
await cp(path.join(here,'src'),dist,{recursive:true});
await mkdir(path.join(dist,'vendor'),{recursive:true});
await cp(path.join(here,'node_modules/hls.js/dist/hls.min.js'),path.join(dist,'vendor/hls.min.js'));
await cp(path.join(here,'node_modules/hls.js/LICENSE'),path.join(dist,'vendor/HLS-LICENSE.txt'));
await mkdir(path.join(dist,'art'),{recursive:true});
for(const key of ['hero','movie','series','live','radio','kids']){
  const name='wonder-'+key+'.jpg';
  await cp(path.join(here,'../Sources/IPTVMac/Resources',name),path.join(dist,'art',name));
}
console.log('Built web/dist');
