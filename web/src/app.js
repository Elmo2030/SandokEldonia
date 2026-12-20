import {parseM3U,httpsURL,xcSource,xcAPI,xcCatalog,xcEpisodes,radioEntries,CAIRO} from './catalog.js';
const $=id=>document.getElementById(id);
let entries=[], stations=[], episodes=null, source=null, favorites=new Set(), tab='home', hls=null, current=null, page=1;
let generation=0, playbackGeneration=0, radioGeneration=0, episodeGeneration=0;
const labels={home:'مكتبتك',live:'البث المباشر',movie:'الأفلام',series:'المسلسلات',radio:'راديو الإنترنت',favorites:'المفضلة'};
const setStatus=(text)=>{$('status').textContent=text};
const sourceStatus=(text)=>{$('sourceStatus').textContent=text};
function make(tag,text,cls){const el=document.createElement(tag);if(text)el.textContent=text;if(cls)el.className=cls;return el}
function stop(){
  playbackGeneration++; if(hls){hls.destroy();hls=null}
  $('video').pause();$('video').removeAttribute('src');$('video').load();
  $('player').hidden=true;$('playerStatus').textContent='';current=null;
  $('quran').textContent='◉ إذاعة القرآن الكريم';
}
function play(item){
  if(!item.url || !httpsURL(item.url)){setStatus('الرابط غير متوافق مع نسخة الويب.');return}
  if(/\.(mkv|avi|wmv)(\?|$)/i.test(item.url)){setStatus('هذه الصيغة تحتاج مشغلًا أصليًا؛ استخدم نسخة الماك.');return}
  stop();current=item;const n=playbackGeneration;
  $('nowTitle').textContent=item.name;$('player').hidden=false;
  const v=$('video');
  const isHLS=/\.m3u8(?:\?|$)/i.test(item.url);
  if(isHLS && !v.canPlayType('application/vnd.apple.mpegurl') && globalThis.Hls?.isSupported()){
    hls=new globalThis.Hls({maxBufferLength:30,enableWorker:true});
    hls.on(globalThis.Hls.Events.ERROR,(_event,data)=>{
      if(n===playbackGeneration && data.fatal){$('playerStatus').textContent='تعذر فتح البث. تحقق من HTTPS وCORS وصلاحية المصدر.';hls?.destroy();hls=null}
    });
    hls.loadSource(item.url);hls.attachMedia(v);
    hls.on(globalThis.Hls.Events.MANIFEST_PARSED,()=>{if(n===playbackGeneration) v.play().catch(()=>{})});
  } else {v.src=item.url;v.play().catch(()=>{})}
  $('player').scrollIntoView({behavior:'smooth',block:'nearest'});
  if(item.id==='cairo') $('quran').textContent='■ إيقاف إذاعة القرآن الكريم';
}
$('video').addEventListener('error',()=>{if(current)$('playerStatus').textContent='تعذر التشغيل في المتصفح. قد تكون الصيغة أو صلاحية البث أو CORS السبب.'});
$('stop').onclick=stop;
$('quran').onclick=()=>current?.id==='cairo'?stop():play(CAIRO);
function visible(){
  if(episodes)return episodes;
  if(tab==='radio')return stations;
  if(tab==='favorites')return [...entries,...stations].filter(e=>favorites.has(e.id));
  return tab==='home'?entries:entries.filter(e=>e.type===tab);
}
function render(resetGroups=false){
  let list=visible();
  if(resetGroups){
    $('group').replaceChildren(new Option('كل الفئات',''));
    for(const group of [...new Set(list.map(i=>i.group))].sort().slice(0,500))$('group').add(new Option(group,group));
  }
  const q=$('filter').value.toLowerCase().trim(),group=$('group').value;
  list=list.filter(e=>(!q||e.name.toLowerCase().includes(q))&&(!group||e.group===group));
  const box=$('cards');box.replaceChildren();
  for(const item of list.slice(0,page*80)){
    const card=make('article',null,'entry');card.append(make('strong',item.name),make('span',item.group,'tag'));
    const actions=make('div',null,'actions'),p=make('button',item.type==='series'?'الحلقات':'▶ تشغيل'),f=make('button',favorites.has(item.id)?'★':'☆');
    f.setAttribute('aria-label','المفضلة');p.onclick=()=>item.type==='series'?openEpisodes(item):play(item);f.onclick=()=>{favorites.has(item.id)?favorites.delete(item.id):favorites.add(item.id);render()};
    actions.append(p,f);card.append(actions);box.append(card);
  }
  $('more').hidden=list.length<=page*80;
  if(!list.length)setStatus(tab==='radio'?'ابحث عن محطات الراديو أو اضغط إذاعة القرآن الكريم.':'أضف قائمة أو مصدرًا، أو غيّر البحث.');
  else setStatus(list.length+' نتيجة');
}
function activate(next){
  episodeGeneration++;if(next!=='radio')radioGeneration++;
  tab=next;episodes=null;page=1;$('filter').value='';$('sectionTitle').textContent=labels[next];$('back').hidden=true;
  $('radioSearch').hidden=next!=='radio';$('hero').hidden=next!=='home';$('categories').hidden=next!=='home';
  document.querySelectorAll('nav [data-tab]').forEach(b=>b.classList.toggle('active',b.dataset.tab===tab));
  render(true);
}
for(const b of document.querySelectorAll('[data-tab]')) b.onclick=()=>activate(b.dataset.tab);
$('filter').oninput=()=>{page=1;render()};$('group').onchange=()=>{page=1;render()};$('more').onclick=()=>{page++;render()};$('back').onclick=()=>activate(tab);
const dialogs=$('sourceDialog');
$('sourceOpen').onclick=$('heroSource').onclick=()=>dialogs.showModal();
$('closeDialog').onclick=()=>{generation++;dialogs.close()};
$('sourceForm').onsubmit=e=>e.preventDefault();
async function download(u,max=8_000_000){
  const r=await fetch(u,{credentials:'omit',redirect:'error',referrerPolicy:'no-referrer',cache:'no-store',signal:AbortSignal.timeout(25000)});
  if(!r.ok)throw new Error('HTTP '+r.status);
  const reader=r.body?.getReader();if(!reader)throw new Error('لا توجد استجابة');
  const decoder=new TextDecoder();let total=0,text='';
  try{while(true){const {done,value}=await reader.read();if(done)break;total+=value.byteLength;if(total>max)throw new Error('استجابة كبيرة جدًا');text+=decoder.decode(value,{stream:true})}}
  finally{await reader.cancel().catch(()=>{})}
  return text+decoder.decode();
}
async function json(u){return JSON.parse(await download(u))}
function safeFailure(){return 'تعذر الاتصال. تأكد من صحة المصدر ودعم HTTPS وCORS. لا تضع بيانات اشتراكك في أي رسالة خطأ.'}
$('loadM3U').onclick=async()=>{
  const n=++generation;sourceStatus('جاري الاستيراد…');const file=$('playlistFile').files[0];const url=httpsURL($('playlistURL').value);
  try{
    if(!file&&!url)throw Error();if(file?.size>8_000_000)throw Error();
    const result=parseM3U(file?await file.text():await download(url),file?undefined:url.href);
    if(n!==generation)return;
    if(!result.entries.length){sourceStatus('لا توجد قنوات HTTPS صالحة.');return}
    stop();entries=result.entries;source=null;favorites.clear();activate('home');dialogs.close();
    setStatus('تم استيراد '+entries.length+' · روابط غير مدعومة: '+result.blocked);
  }catch{if(n===generation)sourceStatus(safeFailure())}
};
$('loadXC').onclick=async()=>{
  const n=++generation;sourceStatus('جاري الاتصال…');
  try{
    const src=xcSource($('server').value,$('username').value,$('password').value);
    const auth=await json(xcAPI(src,''));if(String(auth?.user_info?.auth)!=='1')throw Error();
    const types=[['live','get_live_streams'],['movie','get_vod_streams'],['series','get_series']];
    const catalog=[];
    for(const [type,action] of types){catalog.push(...xcCatalog(src,type,await json(xcAPI(src,action))));if(n!==generation)return}
    stop();source=src;entries=catalog;favorites.clear();$('username').value='';$('password').value='';$('server').value='';
    activate('home');dialogs.close();
  } catch{if(n===generation)sourceStatus(safeFailure())}
};
$('forget').onclick=()=>{generation++;episodeGeneration++;radioGeneration++;stop();source=null;entries=[];episodes=null;favorites.clear();['username','password','server','playlistURL','playlistFile'].forEach(id=>$(id).value='');activate('home');sourceStatus('تم نسيان المصدر.')};
dialogs.addEventListener('cancel',()=>{generation++});
async function openEpisodes(item){
  if(!source)return;const n=++episodeGeneration;setStatus('جاري تحميل الحلقات…');
  try{
    const data=await json(xcAPI(source,'get_series_info',{series_id:item.remoteID}));
    if(n!==episodeGeneration)return;episodes=xcEpisodes(source,data);$('sectionTitle').textContent=item.name;$('back').hidden=false;$('filter').value='';page=1;render(true)
  }catch{if(n===episodeGeneration)setStatus(safeFailure())}
}
$('radioSearch').onclick=async()=>{
  const n=++radioGeneration, query=$('filter').value.trim();setStatus('جاري البحث عن محطات HTTPS…');
  for(const host of ['de1.api.radio-browser.info','nl1.api.radio-browser.info']){
    try{const u=new URL('https://'+host+'/json/stations/search');u.search=new URLSearchParams({name:query,hidebroken:'true',limit:'80',order:'clickcount',reverse:'true'});const result=radioEntries(await json(u));if(n!==radioGeneration||tab!=='radio')return;stations=result;$('filter').value='';render(true);return}catch{}
  }
  if(n===radioGeneration)setStatus('تعذر الوصول إلى دليل المحطات.');
};
activate('home');
