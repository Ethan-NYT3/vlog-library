'use strict'
const $=id=>document.getElementById(id), esc=x=>String(x??'').replace(/[&<>"']/g,k=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[k]))
const icons={
search:'M20 20l-4.6-4.6 M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 0 1 15 0',
grid:'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
star:'M12 2l3.1 6.4 7 .95-5.06 4.96 1.22 7L12 18l-6.26 3.3 1.22-7L1.9 9.35l7-.95Z',
cut:'M5 3a3 3 0 1 0 0 6 3 3 0 0 0 0-6M5 15a3 3 0 1 0 0 6 3 3 0 1 0 0-6 M7.5 8L21 20 M7.5 16L21 4',
film:'M3 4h18v16H3z M7 4v16M17 4v16M3 9h4 M3 15h4 M17 9h4M17 15h4',
play:'M6 3 21 12 6 21Z',folder:'M2 6a2 2 0 0 1 2-2h6l3 3h7a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2Z',
refresh:'M21 5v6h-6M3 19v-6h6M4 8a9 9 0 0 1 16.4 2M20 16a9 9 0 0 1-16.4-2',
arrow:'M5 12h14m-6-6 6 6-6 6',up:'M5 15l7-7 7 7',down:'M5 9l7 7 7-7',
plus:'M12 4v16M4 12h16',close:'M5 5l14 14M19 5 5 19',check:'M4 12l5 5L20 6',
handoff:'M13 5h6v6M19 5 9 15M20 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h5',
photo:'M3 4h18v16H3zM3 15l6-6 6 7 3-3 3 3 M16 7a1 1 0 1 0 0 2 1 1 0 1 0 0-2',
clock:'M21 12a9 9 0 1 0-18 0 9 9 0 0 0 18 0 M12 6v6l4 2',
download:'M12 3v12 M7 10l5 5 5-5 M3 15v5h18v-5',
settings:'M4 7h7M15 7h5M4 17h3M11 17h9M15 7a2 2 0 1 1-4 0 2 2 0 0 1 4 0M11 17a2 2 0 1 1-4 0 2 2 0 0 1 4 0',
calendar:'M3 5h18v16H3zM3 10h18M7 3v4M17 3v4'
}
function icon(name,fill=false){return `<svg class="ic" aria-hidden="true" viewBox="0 0 24 24" fill="${fill?'currentColor':'none'}" stroke="currentColor" stroke-width="1.7"><path d="${icons[name]||''}"/></svg>`}
document.querySelectorAll('[data-ico]').forEach(el=>el.innerHTML=icon(el.dataset.ico))
function btn(a,label,cls='',v='',title='',disabled=false){
 return `<button data-a="${a}" data-v="${esc(v)}" class="${cls}" ${title?`title="${esc(title)}" aria-label="${esc(title)}"`:''} ${disabled?'disabled':''}>${label}</button>`
}
function options(list,value){return list.map(x=>`<option ${value===x?'selected':''}>${esc(x)}</option>`).join('')}
function selector(id,list,value,cls=''){return `<select class="${cls}" id="${id}">${options(list,value)}</select>`}
function input(id,label,value,placeholder='',type='text'){return `<label class="field">${esc(label)}<input id="${id}" value="${esc(value)}" type="${type}" placeholder="${esc(placeholder)}"></label>`}
function toggle(id,label,checked=false){return `<label class="toggle"><input type="checkbox" id="${id}" ${checked?'checked':''}>${esc(label)}</label>`}
function pic(file,cls=''){return `<img src="frame://thumb/${esc(file)}" class="${cls}" loading="lazy" alt="" draggable="false">`}
function time(s){if(s>0&&s<1)return s.toFixed(1)+' s';s=Math.max(0,Math.floor(s+.001));return [s>=3600?Math.floor(s/3600):null,Math.floor(s/60)%60,s%60].filter(x=>x!==null).map(x=>String(x).padStart(2,'0')).join(':')}
function size(n){let i=0;while(n>=1000&&i<4){n/=1000;i++}return n.toFixed(1)+' '+['B','KB','MB','GB','TB'][i]}
const sec=n=>Number(n.toFixed(3)), localDay=n=>{let d=new Date();d.setDate(d.getDate()+n);return [d.getFullYear(),d.getMonth()+1,d.getDate()].map(x=>String(x).padStart(2,"0")).join("-")}
let db={},items={},view='all',filter={},selected=new Set(),live=[],active=null,shot=0,searchNo=0,draft,timer,busy=false,kind='folder',folder='',autoDJI=false
let firstLoad=true,lastImport=[],editItem=null,selectionMode=false,sort='日期'
const api=(action,params={})=>window.webkit.messageHandlers.library.postMessage({action,...params})
function error(e){return (e?.message||String(e)).replace(/^Error: /,'')}
function toast(t,wait=3500){
 if($('dialog').open){let el=$('modalStatus');if(el){el.textContent=t;el.hidden=false;return}}
 $('toast').textContent=t;$('toast').hidden=false;clearTimeout(timer);timer=setTimeout(()=>$('toast').hidden=true,wait)
}
function modal(title,body){
 const d=$('dialog')
 d.classList.toggle('importer',title==='导入素材')
 d.innerHTML=btn('dismiss',icon('close'),'close quiet','','关闭')+`<h2>${esc(title)}</h2>${body}<p id="modalStatus" class="amber" style="margin-top:12px;white-space:pre-wrap" hidden></p>`
 if(!d.open)d.showModal()
}
function dismiss(){$('dialog').close()}
function empty(title,desc,buttons=''){return `<div class="empty">${icon('film')}<h2>${esc(title)}</h2><p>${esc(desc)}</p><div class="flow">${buttons}</div></div>`}
async function job(action,args,title){
 if(busy)throw Error('有任务正在运行')
 busy=true
 $('workTitle').textContent=title;$('meter').removeAttribute('value')
 $('working').hidden=false
 try{return await api(action,{...args,revision:db.revision})}
 finally{$('working').hidden=true;busy=false}
}
function fail(e){
 const msg=error(e)
 if(!db.items){$('page').innerHTML=empty('无法打开影像库',msg,btn('refresh','重新加载'))}
 else toast(msg,7500)
}
async function guarded(f){try{await f()}catch(e){fail(e)}}
function nav(){
 const stats=db.items
 let links=[['all','grid','全部影像',stats.length],['star','star','我的精选',stats.filter(a=>a.status==='精选').length],['recent','clock','最近导入',lastImport.length],['edit','cut','当前草稿',draft.cuts.length],['history','film','成片与版本',db.editions.length]]
 $('nav').innerHTML=links.filter(l=>l[0]!=='recent'||lastImport.length).map(([key,ic,name,num])=>btn('nav',icon(ic)+name+`<b>${num}</b>`,view===key&&!filter.event?'on':'',key)).join('')
 const events=new Map()
 stats.forEach(a=>{if(!events.has(a.event))events.set(a.event,[]);events.get(a.event).push(a)})
 $('events').innerHTML=Array.from(events,([key,list])=>btn('event',pic(list.find(a=>a.status==='精选')?.thumb||list[0].thumb)+`<span class="ell">${esc(key)}</span><b>${list.length}</b>`,filter.event===key?'on':'',key,key)).join('')
 $('foot').innerHTML=btn('openRoot',icon('folder')+'打开归档目录','quiet')+btn('settings',icon('settings')+'来源与校验','quiet')+`<small><span class="dot"></span>本机可用 ${size(db.free)}</small>`
 $('make').hidden=view==='edit'||view==='history'
}
// A finished cut can arrive while Codex is in front. Leave any selection or form alone.
function canRefresh(){return !firstLoad&&!busy&&!active&&!selected.size&&!selectionMode&&!$('dialog').open}
async function load(onReturn=false){
 if(onReturn&&!canRefresh())return
 const r=await api('load')
 if(onReturn&&!canRefresh())return
 const added=onReturn&&r.editions.length>db.editions.length
 db=r;items=Object.fromEntries(db.items.map(a=>[a.id,a]))
 draft=db.draft; lastImport=db.recent||[]
 selected=new Set([...selected].filter(id=>items[id]))
 if(active&&!items[active])hideDetail()
 nav()
 await display()
 if(firstLoad&&db.phoneDates){
   importDialog('phone');$('inFrom').value=db.phoneDates[0];$('inUntil').value=db.phoneDates[1]
 }
 firstLoad=false
 if(added)toast('新版本已归档，可在「成片与版本」查看')
}
async function go(route,event=''){
 view=route;filter=event?{event}:{};selected.clear();selectionMode=false
 $('q').value='';sort='日期';hideDetail()
 $('scroll').scrollTop=0
 if(route==='edit'||route==='history')return load()
 nav();await display()
}
function parameters(){return {q:$('q').value.trim(),...filter,...(view==='star'?{status:'精选'}:{})}}
function filters(total,summary){
 const q=$('q').value.trim()
 const name=filter.event||(view==='recent'?'最近导入':view==='star'?'我的精选':q?'搜索结果':'全部影像')
 const types=['全部','视频','照片'].map(x=>btn('kind',x,'chip '+((filter.kind||'全部')===x?'on':''),x)).join('')
 const tags=[['device',['全部来源',...new Set(db.items.map(a=>a.device))]],['status',['全部状态','精选','备选','待选','拒选']],['usage',['使用情况','未使用','已使用']],['aspect',['全部画幅','横屏','竖屏']]]
 const menu=tags.filter(([k])=>!(view==='star'&&k==='status')).map(([k,values])=>selector('f-'+k,values,filter[k],'chip')).join('')
 const controls=btn('selection',selectionMode?'完成多选':'多选','quiet small')+btn('filterDates',icon('calendar')+(filter.from||filter.until?'已选日期':'日期'),'chip '+(filter.from||filter.until?'on':''))
 const duration=live.reduce((n,a)=>n+(a.kind==='视频'?a.duration:0),0)
 $('filters').innerHTML=`<div class="between title"><h1 class="ell">${esc(name)}<small>${total} 项 · ${time(duration)} 视频</small></h1><div class="row tight">${controls}</div></div>
 <div class="flow">${types}<span class="sep"></span>${menu}<span class="grow"></span>${selector('sort',['日期','匹配度'],sort,'chip')}${q||Object.values(filter).some(Boolean)?btn('reset','清除筛选','quiet small'):''}</div>${q||filter.from||filter.until?`<div class="matches">${esc([...new Set([...summary,filter.from,filter.until].filter(Boolean))].join(' · ')||'文件名、事件与标注匹配')}</div>`:''}`
}
async function display(){
 let n=++searchNo
 if(view==='edit'||view==='history'){
    $('filters').innerHTML='';$('bulk').hidden=true;hideDetail()
    if(view==='edit')editor();else historyPage()
    return
 }
 const arg=parameters()
 let summary=[]
 let rows=db.items
 if(Object.values(arg).some(Boolean)){
    const response=await api('search',arg)
    if(n!==searchNo)return
    summary=response.summary
    rows=response.results.map(h=>({...items[h.id],...h}))
 }
 if(view==='recent'){let ids=new Set(lastImport);rows=rows.filter(a=>ids.has(a.id))}
 if(sort==='日期')rows=[...rows].sort((a,b)=>b.date.localeCompare(a.date))
 live=rows
 selected=new Set([...selected].filter(id=>live.some(a=>a.id===id)))
 if(active&&!live.some(a=>a.id===active))hideDetail()
 filters(rows.length,summary)
 if(!rows.length){
   $('page').innerHTML=!db.items.length?empty('从第一段影像开始','连接相机、按日期从 iPhone 取片，或选择已有素材目录。',btn('import','导入素材','primary')):empty('没有匹配的影像','试试简短的场景词，或降低筛选条件。',btn('reset','清除筛选')+btn('import','导入素材','primary'))
   bulk();return
 }
 const groups=new Map()
 rows.forEach(a=>{const k=sort==='日期'?a.date.slice(0,10):'按'+sort+'排序';if(!groups.has(k))groups.set(k,[]);groups.get(k).push(a)})
 $('page').innerHTML=Array.from(groups,([day,assets])=>{
    const d=sort==='日期'?`${day.slice(0,4)} 年 ${Number(day.slice(5,7))} 月 ${Number(day.slice(8))} 日`:day
    return `<div class="group"><h3>${d}</h3><small>${assets.length} 项</small><div class="line"></div>${btn('selectDay','选择这组','quiet',day)}</div><div class="grid">${assets.map(card).join('')}</div>`
 }).join('')
 bulk()
}
function card(a){
 const flag=!a.available?'离线':a.status==='精选'?icon('star',true)+'精选':a.status==='拒选'?'已拒选':''
 const title=[...new Set([...a.labels,...a.tags])].filter(t=>!['户外','远景','照片'].includes(t)).slice(0,3).join(' · ') || a.kind
 return `<article class="card ${active===a.id?'active':''} ${!a.available?'off':''} ${a.status==='拒选'?'rejected':''}" data-a="detail" data-v="${a.id}" id="c-${a.id}" tabindex="0" aria-label="${esc(a.name)}">
 <div class="thumb">${pic(a.thumb)}${flag?`<span class="flag">${flag}</span>`:''}<span class="shade">${a.kind==='照片'?icon('photo'):time(a.duration)}</span>
 ${btn('select','','check',a.id,'多选')+btn('handoffOne',icon('handoff'),'add',a.id,'只交接这一项',!a.available||a.status==='拒选')}</div>
 <div class="caption ell">${esc(title)}</div><div class="meta"><span>${esc(a.device)}</span>·<span>${a.date.slice(11,16)}</span>${a.used?'· 已用':''}<span>${a.status==='备选'?'备选':a.manualPick?'已选片段':''}</span></div></article>`
}
function bulk(){
 $('page').classList.toggle('picking',selectionMode||selected.size>0)
 live.forEach(a=>{
   const el=$('c-'+a.id);if(!el)return
   const on=selected.has(a.id);el.classList.toggle('checked',on)
   const box=el.querySelector('.check');box.classList.toggle('on',on);box.innerHTML=on?icon('check'):''
 })
 $('bulk').hidden=!selected.size&&!selectionMode
 $('bulk').innerHTML=`已选 ${selected.size} 项${btn('selectAll','全选','quiet small')}<span class="grow"></span>${[['mark','精选'],['mark','备选'],['mark','拒选'],['organize','归入事件'],['editDevice','更正设备'],['handoff','交给粗剪']].map(([k,v])=>btn(k,v,(k==='handoff'?'primary ':'')+'small',k==='mark'?v:'','',!selected.size)).join('')}${btn('unselect',icon('close'),'quiet','','取消多选')}`
}
function hideDetail(){
 if(active)$('c-'+active)?.classList.remove('active')
 $('detail').hidden=true;active=null;editItem=null
}
async function detail(id,idx=null){
 if(active)$('c-'+active)?.classList.remove('active')
 active=id
 $('c-'+id)?.classList.add('active')
 let a=await api('detail',{id})
 if(active!==id)return
 editItem=a
 const idx2=idx??live.find(x=>x.id===id)?.shot??a.pick
 shot=a.shots[idx2]?idx2:a.pick
 renderDetail(true)
}
function renderDetail(reset=false){
 const a=editItem,s=a.shots[shot],id=a.id,info=items[id],before=$('detail').scrollTop
 const labels=reset?a.labels.join('，'):$('labels')?.value||'',note=reset?a.notes:$('notes')?.value||''
 const steps=live.findIndex(x=>x.id===id)
 $('detail').hidden=false
 $('detail').innerHTML=`<div class="between"><h3 class="ell" title="${esc(a.name)}">${esc(a.name)}</h3>${btn('hide',icon('close'),'quiet','','收起')}</div>
 <div class="between"><small>${a.date} · ${esc(a.device)}</small><div class="row tight">${btn('step','‹','small','-1','上一个',steps<=0)}${btn('step','›','small','1','下一个',steps===live.length-1)}</div></div>
 <div class="between deviceLine"><small>${esc(a.deviceSource||'历史记录')}</small>${btn('editDevice','更正设备','small quiet',id)}</div>
 <button class="hero" data-a="preview" data-v="${id}">${pic(s.thumb)}<span class="play">${icon(a.kind==='照片'?'photo':'play',true)}</span></button>
 <div class="between"><h3>${a.kind==='照片'?'照片':time(s.start)+' – '+time(s.end)}</h3>${btn('full','看原片','small quiet',id)}</div>
 <p class="sub" style="margin:5px 0 12px">${esc(a.analysis)} · ${a.width} × ${a.height} · ${size(a.bytes)}</p>
 ${a.shots.length>1?`<div class="strip">${a.shots.map((x,i)=>btn('shot',pic(x.thumb)+`<span class="shade">${time(x.time)}</span>`,shot===i?'active':'',i,esc(x.reason))).join('')}</div>`:''}
 <div class="flow" style="margin:10px 0">${s.tags.map(t=>btn('tag',esc(t),'badge',t)).join('')}</div>
 <div class="stack tight">${btn('handoffDetail',icon('handoff')+'交给粗剪','primary wide',id,'',a.status==='拒选'||!info.available)}
 <div class="row">${btn('choose',a.pick===shot?'已设为首选':'设为首选片段','small grow',shot,'',a.pick===shot)}${a.kind==='视频'?btn('scan','精扫此片','small grow',id):''}</div></div><hr>
 <div class="between" style="margin-bottom:8px"><h3>全库标记</h3><small>${info.manual?'手动选择':info.legacySuggestion?'旧版建议 · '+esc(info.legacySuggestion):'未标记'}</small></div>
 <small>拒选会影响所有新作品。只想从这条片中排除，请在对话里说。</small><div class="pickbar">${['精选','备选','待选','拒选'].map(x=>btn('markOne',x,x===a.status?'selected':'',x)).join('')}</div>
 <div class="stack tight" style="margin:16px 0">
 ${input('labels','自定义标签',labels,'用逗号分隔，如海岛、出发')}<textarea id="notes" rows="2" placeholder="这段画面想怎么用？">${esc(note)}</textarea>
 ${btn('saveMeta','保存标签与备注','small')}</div>
 <div class="between"><small class="ell">${esc(a.event)}</small>${btn('eventOne','调整事件','quiet small')}</div>
 ${a.kind==='视频'?btn('rotate',a.usePixels?'恢复设备方向':'方向不对？忽略设备旋转标记','quiet small',id):''}
 <details><summary>文件信息与选片历史</summary><div class="stack tight"><small>${a.managed?'已校验归档副本':'原位引用 · 未备份'} · ${esc(a.dateSource)}</small><div class="path">${esc(a.file)}</div><div class="path">SHA-256 · ${a.id}</div>${a.history.slice().reverse().map(x=>`<small>${esc(x)}</small>`).join('')}</div></details>
 ${btn('reveal',icon('folder')+'在访达中显示原片','quiet small',id)}`
 const strip=$('detail').querySelector('.strip')
 if(strip)strip.scrollLeft=Math.max(0,(shot+.5)*94-strip.clientWidth/2)
 $('detail').scrollTop=reset?0:before
}

function settings(){
 const copied=db.items.filter(a=>a.managed).length
 modal('来源与校验',`<div class="stack">
 <div class="box stack"><h3>归档位置</h3><div class="path">${esc(db.root)}</div>
 <p>已归档 ${copied} 项，原位引用 ${db.items.length-copied} 项。移动引用文件会使素材离线。片段和选片保留时间点，不额外复制完整原片。</p>
 ${btn('openRoot','打开归档目录','small')}</div>
 <div class="box stack"><h3>导入来源</h3><p>相机与存储卡　${db.devices.length?'已连接 '+db.devices.length+' 个存储卷':'未检测到'}<br>系统照片　${esc(db.photos)}</p>
 ${toggle('auto','本次打开期间，接入一台 DJI 存储设备后自动归档',autoDJI)}
 <small>仅在单个可识别的存储卷接入时，读取其 DCIM 下 DJI 或 OSMO 命名的照片和视频，包含所有日期。退出即停止。</small></div>
 <p>影像识别在本机完成。按本机时区（${esc(db.timeZone)}）归组，场景标签来自采样画格。影像库不替代独立备份。</p>
 <div class="flow">${btn('verify','检查离线文件')+btn('hash','完整校验原片')}</div></div>`)
}
function importDialog(k='dji',keep=false){
 let event=keep?$('inEvent')?.value:'',from=keep?$('inFrom')?.value:'',until=keep?$('inUntil')?.value:''
 const phone=k==='phone',dji=k==='dji'
 const previous=keep&&kind===k?{source:$('source')?.value,model:$('inDevice')?.value,custom:$('customModel')?.value,other:$('includeOther')?.checked,pics:$('pictures')?.checked}:null
 kind=k
 const panes=[['dji','DJI 相机'],['phone','iPhone 照片'],['folder','本地文件夹']]
 let disabled=dji&&!db.devices.length||k==='folder'&&!folder
 let source=''
 if(phone){
   source=`<div class="box stack"><div class="between"><h3>iCloud 照片</h3><small>${esc(db.photos)}</small></div>
   <p>按指定日期从 Mac「照片」取原片。只读，不修改相册。首次使用请在系统提示中允许访问，云端原片可能需要下载。</p>
   ${db.photos==='未允许'?btn('privacy','打开照片权限设置','small'):''}</div>`
 }else if(dji){
   source=cameraFields(keep)
 }else{
   source=`<div class="box stack">${btn('pickFolder',icon('folder')+(folder?'更改文件夹':'选择素材文件夹'),'wide')}
   <div id="folderPath" class="path">${esc(folder)}</div>${deviceOptions('inDevice')}
   ${toggle('reference','只建立索引，原片留在当前位置',!!folder&&!folder.startsWith('/Volumes/'))}
   <small>硬盘已有原片时建议勾选。从读卡器或临时目录导入请取消勾选，校验并保存本地副本。</small></div>`
 }
 modal('导入素材',`<div class="stack"><div class="tabs">${panes.map(([key,name])=>btn('tab',name,k===key?'on':'',key)).join('')}</div>
 ${source}${input('inEvent','归入事件（选填）',event,'留空按拍摄日归组，例如 周末出游')}
 <div class="flow">${btn('period','今天','small','today')+btn('period','本周','small','week')+btn('period','近 7 天','small','seven')}</div>
 <div class="row">${input('inFrom',phone?'开始日期':'开始日期（可选）',from||(phone?localDay(-6):''),'','date')}${input('inUntil',phone?'结束日期':'结束日期（可选）',until||(phone?localDay(0):''),'','date')}</div>
 ${toggle('pictures','同时导入照片',!phone)}
 ${phone?toggle('camera','仅取 IMG_ 开头的相机文件',true)+'<small>自动跳过隐藏项目、截屏和录屏。文件名筛选可能漏掉改名的原片，取消后可纳入其他来源。</small>':''}
 <small>按原片内容去重，保留已有的标记和事件。</small></div>
 <div class="buttons">${phone?btn('count','先查数量'):dji?btn('cameraCount','先查数量','','','',disabled):btn('dismiss','取消')}${btn('runImport','开始导入','primary','','',disabled)}</div>`)
 if(previous && !phone && (!dji||previous.source===$('source')?.value)){
   $('inDevice').value=previous.model||''
   $('customModel').value=previous.custom||''
   $('customField').hidden=previous.model!=='__custom__'
   if(dji)$('includeOther').checked=!!previous.other
   if(previous.pics!=null)$('pictures').checked=previous.pics
 }
 if(dji)selectVolume()
}
function intakeOptions(){
 return {event:$('inEvent').value.trim(),from:$('inFrom').value,until:$('inUntil').value,pictures:$('pictures').checked,
 device:chosenDevice(),includeOther:$('includeOther')?.checked??false,onlyCamera:$('camera')?.checked??true,source:kind==='dji'?$('source')?.value:folder,managed:!$('reference')?.checked,dji:kind==='dji'}
}
async function ingest(count=false,auto=false){
 let args=auto?{dji:true,automatic:true,managed:true,source:db.devices[0],pictures:true}:intakeOptions()
 const phone=kind==='phone'&&!auto
 if(phone&&(!args.from||!args.until))return toast('请选择手机素材的起止日期')
 if(args.from&&args.until&&args.from>args.until)return toast('开始日期不能晚于结束日期')
 dismiss()
 try{
   const r=await job(count?'count':phone?'photos':'import',args,count?'正在读取照片索引':'准备导入原片')
   if(count){
     const info=await api('devices');db.photos=info.photos
     importDialog('phone',true)
     $('pictures').checked=args.pictures;$('camera').checked=args.onlyCamera
     return toast(`范围内预计新增 ${r.added} 项，已有 ${r.skipped} 项，自动排除 ${r.filtered} 项，异常 ${r.failed.length} 项。实际入库时还会按内容去重。`)
   }
   await load()
   lastImport=[...new Set(r.matching)]
   if(lastImport.length)await go('recent')
   modal(r.failed.length?'导入完成，部分文件需要检查':'导入完成',`<div class="stack">
      <h3>新增 ${r.added} 项 · 已有 ${r.skipped} 项 · 更新位置 ${r.linked} 项</h3>
      <p>已写入原片 ${size(r.bytes)} · 范围外或排除 ${r.filtered} 项 · 失败 ${r.failed.length} 项</p>
      ${r.failed.map(s=>`<p class="red">${esc(s)}</p>`).join('')}
      <small>仅完成索引的文件仍依赖原位置。请勿在只有一份副本时清空拍摄设备。</small>
      </div><div class="buttons">${btn('dismiss',lastImport.length?'查看本次素材':'完成')+(lastImport.length&&!r.failed.length?btn('handoff','交给粗剪','primary'):'')}</div>`)
 }catch(e){await load();throw e}
}
function dateDialog(){
 modal('按拍摄日期筛选',`<div class="row">${input('from','开始',filter.from,'','date')+input('until','结束',filter.until,'','date')}</div><div class="buttons">${btn('datesClear','清除日期')+btn('datesApply','应用','primary')}</div>`)
}
let pending=[]
function organize(ids){
 pending=ids
 if(!ids.length)return toast('请先选择素材')
 modal('归入同一事件',`<div class="stack"><p>将 ${ids.length} 项影像归为一次出行或同一主题。原片位置不变，选片清单按新事件更新。</p>
 <label class="field">事件名称<input id="eventName" list="known" value="${esc(filter.event||'')}" placeholder="例如 假日旅行"></label>
 <datalist id="known">${options([...new Set(db.items.map(a=>a.event))])}</datalist></div><div class="buttons">${btn('dismiss','取消')+btn('organizeApply','保存事件','primary')}</div>`)
}
async function update(ids,changes,keepShot=false){
 if(!ids.length)return
 const old=active,idx=shot
 await job('edit',{ids,...changes},'保存选片记录')
 selected.clear();selectionMode=false
 if(changes.event){filter.event=changes.event;view='all';$('q').value=''}
 await load()
 if(old&&active===old)await detail(old,keepShot?idx:null)
 toast('已更新 '+ids.length+' 项')
}
function historyPage(){
 const editions=db.editions
 $('page').innerHTML=`<div class="between" style="margin-bottom:24px"><h1>成片与版本<small>${editions.length} 版</small></h1>${btn('openRoot',icon('folder')+'归档目录','quiet')}</div>`
 if(!editions.length){$('page').innerHTML+=empty('你的第一版成片会出现在这里','粗剪交付后可查看成片、原片入出点与历史版本。',btn('nav','查看当前草稿','primary','edit'));return}
 $('page').innerHTML+=`<div class="history">${editions.map(e=>{
   const clips=e.plan.cuts,cover=clips.length>3?[clips[0],clips[Math.floor(clips.length/2)],clips.at(-1)]:clips
   return `<div class="version">${btn('playExport',cover.map(c=>pic(c.thumb||items[c.id].thumb)).join('')+`<span class="play">${icon('play',true)}</span>`,'cover',e.version)}
   <div class="between"><h2 class="ell">${esc(e.plan.name)}</h2><span class="badge">${e.length.toFixed(1)} 秒</span></div>
   <small>${esc(e.date)} · ${clips.length} 段 · ${e.custom?'定制 · '+e.custom.resolution.join(' × '):esc(e.plan.aspect)}</small>
   <div class="row">${btn('showExport',icon('folder')+'查看文件','small',e.version)+btn('handoffVersion','交给粗剪继续改','small soft',e.version)}</div></div>`
 }).join('')}</div>`
}


async function action(a,v){
 const i=Number(v)
 if(busy&&a!=='stop')return
 switch(a){
 case 'dismiss':return dismiss()
 case 'stop':await api('stop');return toast('已请求停止')
 case 'refresh':await load();if(active)await detail(active);return toast('影像库已刷新')
 case 'openRoot':return api('openRoot')
 case 'settings':return settings()
 case 'import':{
   const info=await api('devices')
   db.photos=info.photos;mountList(info.cameras)
   return importDialog('dji')
 }
 case 'tab':return importDialog(v,true)
 case 'privacy':return api('settings')
 case 'pickFolder':{
   let path=await api('pickFolder')
   if(path){folder=path;$('folderPath').textContent=path;$('reference').checked=!path.startsWith('/Volumes/');$('dialog').querySelector('[data-a=runImport]').disabled=false}
   return
 }
 case 'devices':{const info=await api('devices');mountList(info.cameras);return importDialog('dji',true)}
 case 'cameraCount':return countCamera()
 case 'count':return ingest(true)
 case 'period':$('modalStatus').hidden=true;$('inUntil').value=localDay(0);$('inFrom').value=localDay(v==='week'?-((new Date().getDay()+6)%7):v==='seven'?-6:0);return
 case 'runImport':return ingest()
 case 'verify':case 'hash':{
   dismiss()
   const r=await job('verify',{hash:a==='hash'},'正在检查索引与原片')
   return modal('检查结果',`<div class="stack"><p>已检查 ${r.count} 项素材和 ${r.frames} 张画格。${r.fullHash?'已按 SHA-256 逐条核对可用原片。':'按位置、文件大小与修改时间快速检查。'}</p><p>离线或已变更 ${r.offline.length} 项 · 指纹不匹配 ${r.changed.length} 项 · 缺失画格 ${r.missingImages.length} 张</p><div class="path">${esc([...r.offline,...r.changed,...r.missingImages].join(' / '))}</div></div><div class="buttons">${btn('dismiss','完成','primary')}</div>`)
 }
 case 'nav':return go(v)
 case 'event':return go('all',v)
 case 'reset':return go('all')
 case 'filterDates':return dateDialog()
 case 'datesClear':delete filter.from;delete filter.until;dismiss();return display()
 case 'datesApply':{
   let f=$('from').value,t=$('until').value
   if(f&&t&&f>t)return toast('结束日期不能早于开始日期')
   filter.from=f;filter.until=t;dismiss();return display()
 }
 case 'kind':filter.kind=v==='全部'?'':v;return display()
 case 'detail':
    if(selectionMode||selected.size)return action('select',v)
    return detail(v)
 case 'hide':return hideDetail()
 case 'step':{const next=live[live.findIndex(x=>x.id===active)+i];if(next){await detail(next.id);$('c-'+next.id).scrollIntoView({block:'nearest'})}return}
 case 'shot':shot=i;return renderDetail()
 case 'tag':$('q').value=v;return search()
 case 'preview':{let s=editItem.shots[shot];return api('preview',{id:v,start:s.start,end:s.end})}
 case 'full':return api('preview',{id:v})
 case 'reveal':case 'playExport':case 'showExport':return api(a,{id:v})
 case 'selection':selectionMode=!selectionMode;selected.clear();bulk();return filters(live.length,[])
 case 'select':if(selected.has(v))selected.delete(v);else selected.add(v);return bulk()
 case 'selectDay':{
   let list=live.filter(x=>sort!=='日期'||x.date.startsWith(v))
   let clear=list.every(x=>selected.has(x.id))
   list.forEach(x=>clear?selected.delete(x.id):selected.add(x.id));return bulk()
 }
 case 'selectAll':selected=new Set(live.map(x=>x.id));return bulk()
 case 'unselect':selected.clear();selectionMode=false;bulk();return filters(live.length,[])
 case 'markOne':return update([active],{status:v,pick:shot},true)
 case 'mark':return update([...selected],{status:v})
 case 'editDevice':return correctDevice(v?[v]:[...selected])
 case 'applyDevice':{
    const device=chosenDevice('correctModel')
    if(!device)return toast('请选择设备')
    dismiss();return update(deviceTargets,{device},true)
 }
 case 'choose':return update([active],{pick:shot},true)
 case 'saveMeta':return update([active],{labels:$('labels').value.split(/[,，、\s]+/).filter(Boolean),notes:$('notes').value},true)
 case 'organize':
   if(!selected.size&&live.length===db.items.length)return toast('先按日期筛选或多选素材，再归入同一事件')
   return organize(selected.size?[...selected]:live.map(x=>x.id))
 case 'eventOne':return organize([active])
 case 'organizeApply':{
   let event=$('eventName').value.trim()
   if(!event||/[\/\\:\n]/.test(event)||[...event].length>52)return toast('请填写 1 至 52 字的事件名，避免斜杠和冒号')
   dismiss();return update(pending,{event})
 }
 case 'rotate':case 'scan':{
    const options={id:v}
    if(a==='rotate')options.pixels=!editItem.usePixels
    await job('scan',options,'正在重建画格')
    await load()
    if(live.some(x=>x.id===v))await detail(v)
    return toast(a==='rotate'?'已调整预览和导出方向，原片未变':'精扫完成')
 }
 case 'navRecent':dismiss();return go('recent')
 case 'startSelection':dismiss();selectionMode=true;bulk();return filters(live.length,[])
 case 'handoff':{
    if(view==='edit')return openHandoff('draft')
    if(view==='history')return toast('请选择要继续修改的版本')
    clearTimeout(debounce)
    await display()
    return openHandoff()
 }
 case 'handoffOne':return openHandoff('selection',v)
 case 'handoffDetail':return openHandoff('selection',v,shot)
 case 'handoffDraft':return openHandoff('draft')
 case 'handoffVersion':return openHandoff('version',v)
 case 'makeHandoff':return makeHandoff()
 case 'copyHandoff':{
   if(await api('copyHandoff',{id:v}))return toast('已复制，回到 Codex 粘贴即可。')
   return toast('复制失败，请选中上面的文字复制。')
 }
 case 'jump':$('cut-'+i).scrollIntoView({behavior:'smooth',block:'center'});return
 case 'playCut':return api('preview',draft.cuts[i])
 }
}
async function search(){
 if(view==='edit'||view==='history'){view='all';filter={};nav()}
 sort=$('q').value?'匹配度':'日期'
 $('scroll').scrollTop=0
 hideDetail()
 await display()
}
let debounce
$('q').addEventListener('input',e=>{if(e.isComposing)return;clearTimeout(debounce);debounce=setTimeout(()=>guarded(search),180)})
$('q').addEventListener('compositionend',()=>{clearTimeout(debounce);debounce=setTimeout(()=>guarded(search),180)})
document.addEventListener('click',e=>{
 let el=e.target.closest('[data-a]')
 if(!el||el.disabled)return
 guarded(()=>action(el.dataset.a,el.dataset.v??''))
})
document.addEventListener('dblclick',e=>{
 const card=e.target.closest('article')
 if(!card||e.target.closest('button')||selectionMode||selected.size)return
 guarded(()=>action('full',card.dataset.v))
})
document.addEventListener('change',e=>guarded(async()=>{
 let t=e.target
 if(!busy&&kind==='dji'&&$('inEvent')&&$('modalStatus'))$('modalStatus').hidden=true
 if(t.id==='source')return selectVolume(true)
 if(t.id==='includeOther')return selectVolume()
 if(t.id==='inDevice'||t.id==='correctModel'){
    $('customField').hidden=t.value!=='__custom__'
    if(!$('customField').hidden)$('customModel').focus()
    return
 }
 if(t.id==='auto'){autoDJI=t.checked;return}
 if(t.id==='sort'){sort=t.value;return display()}
 if(t.id.startsWith('f-')){filter[t.id.slice(2)]=t.selectedIndex?t.value:'';return display()}
}))
document.addEventListener('keydown',e=>{
 if(e.isComposing||busy||$('dialog').open)return
 if(e.target.id==='q'&&e.key==='Enter'){clearTimeout(debounce);guarded(search);return}
 if(['INPUT','TEXTAREA','SELECT'].includes(e.target.tagName))return
 if(e.key==='Escape'){if(selected.size||selectionMode)action('unselect');else hideDetail()}
 if(e.key==='Enter'&&e.target.tagName==='ARTICLE')e.target.click()
 if(active){
   if(e.key==='ArrowRight'||e.key==='ArrowLeft'){e.preventDefault();guarded(()=>action('step',e.key==='ArrowRight'?'1':'-1'))}
   if(e.code==='Space'&&e.target.tagName!=='BUTTON'){e.preventDefault();guarded(()=>action('preview',active))}
   if(['1','2','3','4'].includes(e.key))guarded(()=>action('markOne',['精选','备选','待选','拒选'][Number(e.key)-1]))
 }
})
window.receive=(name,value)=>guarded(async()=>{
 if(name==='foreground')return load(true)
 if(name==='progress'){if(busy){$('workTitle').textContent=value.text;$('meter').max=value.total||1;$('meter').value=value.index}return}
 if(name==='message')return toast(value)
 if(name==='shortcut'&&!busy){
    if(value==='dismiss'){if($('dialog').open)dismiss();else hideDetail();return}
    if(value==='count'&&$('dialog').open&&$('inFrom')&&kind!=='folder')return action(kind==='phone'?'count':'cameraCount')
    if(value==='submit'){
        const el=$('dialog').querySelector('.buttons .primary:not(:disabled)')
        if($('dialog').open&&el)el.click()
        return
    }
    if($('dialog').open)dismiss()
    if(['all','star','edit','history'].includes(value))return go(value)
    if(['phone','folder'].includes(value))return importDialog(value)
    if(value==='first'){
        if(view==='edit'&&draft.cuts.length)return action('playCut','0')
        if(view==='history'&&db.editions.length)return action('playExport',db.editions[0].version)
        if(live.length){await detail(live[0].id);return action('preview',live[0].id)}
        return
    }
    if(value==='handoff')return action(value)
 }
 if(name==='devices'){
    const prev=db.devices||[]
    mountList(value)
    if($('dialog').open&&$('inEvent')&&kind==='dji')importDialog('dji',true)
    if(value.length===1&&value[0].recognized&&!prev.includes(value[0].path)){
        if(autoDJI&&!busy&&!$('dialog').open)return ingest(false,true)
        toast('发现 DJI 存储设备，点「导入素材」可读取新文件')
    }
 }
 if(busy)return
 if(name==='find'){$('q').focus();$('q').select()}
 if(name==='import'||name==='refresh')await action(name)
})
window.addEventListener('error',e=>fail(e.message))
window.addEventListener('unhandledrejection',e=>fail(e.reason))
guarded(()=>load())
