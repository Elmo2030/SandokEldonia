import test from 'node:test';
import assert from 'node:assert/strict';
import {httpsURL,parseM3U,xcSource,xcAPI,xcMedia,xcCatalog,xcEpisodes,radioEntries,CAIRO} from '../src/catalog.js';
test('M3U accepts only HTTPS and preserves names/groups',()=>{
  const {entries,blocked}=parseM3U('#EXTM3U\n#EXTINF:-1 group-title="News, World",News, 24\nhttps://example.test/live.m3u8\n#EXTINF:-1,Bad\nhttp://example.test/bad\n#EXTINF:-1,Relative\nstream.m3u8','https://example.test/list/');
  assert.equal(entries.length,2);assert.equal(blocked,1);assert.equal(entries[0].name,'News, 24');assert.equal(entries[0].group,'News, World');assert.equal(entries[1].url,'https://example.test/list/stream.m3u8');
});
test('rejects unsafe schemes and URL userinfo',()=>{
  for(const u of ['http://x.test','javascript:alert(1)','https://admin:secret@x.test','file:///etc/passwd','data:text/html,hi'])assert.equal(httpsURL(u),null);
  assert.throws(()=>parseM3U('not M3U'));
});
test('Xtream API encodes secrets; video path cannot be injected',()=>{
  const s=xcSource('https://example.test:2096','a & b','p/#?');
  assert.equal(xcAPI(s,'get_live_streams').searchParams.get('password'),'p/#?');
  assert.equal(xcMedia(s,'movie','42','mp4'),'https://example.test:2096/movie/a%20%26%20b/p%2F%23%3F/42.mp4');
  assert.equal(xcMedia(s,'movie','../42','mp4'),null);
  assert.equal(xcMedia(s,'movie','42','../malicious'),null);
  assert.throws(()=>xcSource('http://example.test','u','p'));
});
test('catalog and episode mapping',()=>{
  const s=xcSource('https://example.test','u','p');
  assert.equal(xcCatalog(s,'series',[{series_id:1,name:'A'}])[0].url,null);
  assert.equal(xcCatalog(s,'movie',[{stream_id:2,name:'B',container_extension:'mp4'}])[0].url,'https://example.test/movie/u/p/2.mp4');
  assert.equal(xcEpisodes(s,{episodes:{1:[{id:7,season:1,episode_num:2,title:'Episode',container_extension:'mp4'}]}})[0].id,'episode-7');
});
test('radio uses HTTPS only and Cairo remains separate',()=>{
  assert.equal(radioEntries([{name:'A',url:'http://example.test'},{name:'B',url:'https://example.test'}]).length,1);
  assert.equal(CAIRO.id,'cairo');assert.ok(httpsURL(CAIRO.url));
});
