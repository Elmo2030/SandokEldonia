// IPTVnator-inspired local playlist workflow, independently implemented.
export function httpsURL(input, base) {
  try {
    const u = new URL(input, base);
    if (u.protocol !== 'https:' || u.username || u.password || !u.hostname) return null;
    return u;
  } catch { return null; }
}

export function parseM3U(text, base) {
  if (typeof text !== 'string' || text.length > 8_000_000) throw new Error('الملف كبير جدًا');
  if (!/^\s*#EXTM3U(?:\s|$)/i.test(text.replace(/^\uFEFF/, ''))) throw new Error('ملف M3U غير صالح');
  const entries = [];
  let meta = null, blocked = 0;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (/^#EXTINF:/i.test(line)) {
      const groups = [...line.matchAll(/([\w-]+)="([^"]*)"/g)];
      const attrs = Object.fromEntries(groups.map(m => [m[1], m[2]]));
      // A comma in a quoted attribute is not the title delimiter.
      const name = line.replace(/"[^"]*"/g, '').split(',').slice(1).join(',').trim();
      meta = { name: name || attrs['tvg-name'] || 'قناة', group: attrs['group-title'] || 'أخرى' };
    } else if (line && !line.startsWith('#') && meta) {
      const u = httpsURL(line, base);
      if (u) entries.push({ id: 'm3u-' + entries.length, ...meta, url: u.href, type: 'live' });
      else blocked++;
      meta = null;
      if (entries.length >= 30000) break;
    }
  }
  return {entries, blocked};
}
export function xcSource(server, username, password) {
  const base = httpsURL(server);
  if (!base || base.search || base.hash || !username || !password) throw new Error('أدخل عنوان HTTPS وبيانات الاشتراك');
  return {base: base.href.replace(/\/$/, ''), username, password};
}

export function xcAPI(source, action, extra = {}) {
  const u = new URL(source.base + '/player_api.php');
  u.search = new URLSearchParams({username: source.username, password: source.password,
    ...(action ? {action} : {}), ...extra}).toString();
  return u;
}

export function xcMedia(source, type, id, extension) {
  if (!['live','movie','series'].includes(type) || !/^\d+$/.test(String(id))) return null;
  // Avoid path traversal through user-controlled extension or stream id.
  const ext = String(extension || (type === 'live' ? 'm3u8' : 'mp4')).toLowerCase();
  if (!/^[a-z0-9]{1,8}$/.test(ext)) return null;
  return source.base + '/' + [type, source.username, source.password, String(id) + '.' + ext].map(encodeURIComponent).join('/');
}
export function xcCatalog(source, type, input) {
  return (Array.isArray(input) ? input : []).slice(0,30000).flatMap(raw => {
    const id = String(type === 'series' ? raw.series_id : raw.stream_id);
    if (!/^\d+$/.test(id) || !raw.name) return [];
    const url = type === 'series' ? null : xcMedia(source,type,id,raw.container_extension);
    if (type !== 'series' && !url) return [];
    return [{id:type+'-'+id,remoteID:id,name:String(raw.name),group:String(raw.category_id || 'أخرى'),type,url}];
  });
}
export function xcEpisodes(source, info) {
  return Object.values(info?.episodes || {}).flatMap(season => Array.isArray(season) ? season : []).slice(0,10000).flatMap(ep => {
    const id = String(ep.id);
    const url = xcMedia(source, 'series', id, ep.container_extension);
    return url ? [{id:'episode-'+id,name:'S'+(ep.season ?? '?')+' E'+(ep.episode_num ?? '?')+' · '+(ep.title || ''),type:'episode',group:'حلقات',url}] : [];
  });
}
export function radioEntries(input) {
  return (Array.isArray(input) ? input : []).slice(0,80).flatMap((r,i) => {
    const u = httpsURL(r.url_resolved) || httpsURL(r.url);
    return u && r.name && r.lastcheckok !== 0 ? [{id:'radio-'+String(r.stationuuid || i),name:String(r.name),group:String(r.country||'راديو'),url:u.href,type:'radio'}] : [];
  });
}
export const CAIRO = {id:'cairo',name:'إذاعة القرآن الكريم من القاهرة',type:'radio',group:'مصر',
  url:'https://service.webvideocore.net/CL1olYogIrDWvwqiIKK7eCxOS4PStqG9DuEjAr2ZjZQtvS3d4y9r0cvRhvS17SGN/a_7a4vuubc6mo8.m3u8'};
