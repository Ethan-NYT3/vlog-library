'use strict'
// The app shares an explicit scope. All creative instructions stay in the conversation.
let handoffArgs=null
const usable=a=>a?.available&&a.status!=='拒选'
function openHandoff(mode='selection',value='',at=null){
 const edition=mode==='version'?db.editions.find(e=>e.version===value):null
 const plan=mode==='draft'?draft:edition?.plan
 let scope='',ids=[],hits={}
 if(plan){
   ids=[...new Set(plan.cuts.map(c=>c.id))]
   scope=(mode==='draft'?'当前草稿':'历史版本')+' · '+plan.name
 }else if(value){
   ids=[value];scope='这条素材'
   hits[value]=at??live.find(a=>a.id===value)?.shot??items[value].pick
 }else{
   const filtered=view==='star'||view==='recent'||Object.values(parameters()).some(Boolean)
   if(!selected.size&&!filtered){
      return modal('选择要剪的素材',`<p>先选一个拍摄事件、搜索日期，或勾选几条素材。要剪全库时，可以在「多选」里点「全选」。</p>
        <div class="buttons">${lastImport.length?btn('navRecent','最近导入'):''}${btn('startSelection','开始多选','primary')}</div>`)
   }
   ids=live.filter(a=>!selected.size||selected.has(a.id)).map(a=>a.id)
   scope=selected.size?'已勾选素材':filter.event||(view==='recent'?'最近导入':view==='star'?'我的精选':'当前搜索结果')
   hits=Object.fromEntries(live.filter(a=>a.shot!=null).map(a=>[a.id,a.shot]))
 }
 const chosen=ids.map(id=>items[id]).filter(usable)
 const skipped=ids.length-chosen.length
 const blocked=!chosen.length||(plan&&skipped)
 const pictures=chosen.filter(a=>a.kind==='照片').length
 const source=[...new Set(chosen.map(a=>a.device))].join('、')
 const thumbs=chosen.slice(0,5).map(a=>pic(live.find(h=>h.id===a.id)?.thumb||a.thumb)).join('')
 const review=mode==='draft'?db.draftReview:edition?.review
 const custom=mode==='draft'?db.draftCustom:edition?.custom
 const locked=review?.locks?.length||0,excluded=review?.exclude?.length||0
 handoffArgs={mode,ids,version:edition?.version||'',hits:Object.fromEntries(ids.filter(id=>hits[id]!=null).map(id=>[id,hits[id]]))}
 modal('交给粗剪',`<div class="stack">
    <div class="box stack">
      <div class="between"><h3 class="ell">${esc(scope)}</h3><span class="badge">${plan?plan.cuts.length+' 段':chosen.length+' 项'}</span></div>
      ${thumbs?`<div class="filmstrip">${thumbs}</div>`:''}
      <small>${esc(source)} · ${chosen.length-pictures} 条视频 · ${pictures} 张照片</small>
      ${plan?`<small>保留镜头顺序和时间点 · 锁定 ${locked} 段 · 排除 ${excluded} 项${review?.soundtrack?' · 配乐已关联':''}</small>`:''}
      ${custom?`<small>定制版 · ${custom.resolution.join(' × ')} · ${custom.length.toFixed(1)} 秒</small>`:''}
      ${skipped?`<p class="amber">${skipped} 项已拒选、离线或发生变化。${plan?'请先检查这些原片。':'交接时会跳过。'}</p>`:''}
    </div>
    <p>影像库只在本机保存这份清单。回到 Codex 说想怎么剪，Vlog 粗剪会按这份范围找原片、挑镜头和安排节奏。</p>
    <small>原片留在本机，当前草稿和选片标记不变。</small>
   </div><div class="buttons">${btn('dismiss','取消')}${btn('makeHandoff','生成交接单','primary','','',!!blocked)}</div>`)
}
async function makeHandoff(){
 const args=handoffArgs
 if(!args)return
 dismiss()
 const r=await job('handoff',args,'正在保存本机交接单')
 handoffArgs=null
 modal('交接单已保存',`<div class="stack">
  <div class="between"><h3 class="green">${r.count} 项原片${r.skipped?' · 跳过 '+r.skipped+' 项':''}</h3><small>仅保存在此 Mac</small></div>
  <p>把这句话粘贴到 Codex，再补充你的想法。</p>
  <div class="box prompt">${esc(r.prompt)}</div>
  <small>也可以直接说「用最近一次交接的素材」。这里不会向任何对话发送消息。</small>
  </div><div class="buttons">${btn('dismiss','完成')}${btn('copyHandoff','复制剪辑请求','primary',r.id)}</div>`)
}
function editor(){
 const cuts=draft.cuts
 if(!cuts.length){
   $('page').innerHTML=empty('还没有草稿','选好范围交给粗剪，或者直接在 Codex 里说明拍摄时间和剪辑想法。',btn('nav','选择素材','primary','all'))
   return
 }
 const delivery=db.draftCustom
 const seconds=delivery?.length??cuts.reduce((t,c)=>t+c.end-c.start,0)
 const review=db.draftReview||{}
 $('page').innerHTML=`<div class="editor">
  <div class="between head"><h1 class="ell">${esc(draft.name)}</h1>
   ${btn('handoffDraft',icon('handoff')+'交给粗剪继续改','primary')}</div>
  <div class="between overview"><small>${delivery?'定制 · '+delivery.resolution.join(' × '):esc(draft.aspect)} · ${cuts.length} 段 · ${seconds.toFixed(1)} 秒　${esc(draft.style)}</small>
  <small>锁定 ${review.locks?.length||0} 段 · 排除 ${review.exclude?.length||0} 项${review.soundtrack?' · 配乐已关联':''}</small></div>
  ${delivery?`<p class="sub overview">定制成片按实际规格归档。下方列出原片区间，播放最终效果请打开「成片与版本」。${esc(delivery.notes)}</p>`:''}
  <div class="track">${cuts.map((c,i)=>btn('jump',pic(c.thumb||items[c.id]?.thumb)+`<span class="shade">${i+1}</span>`,'',i)).join('')}</div>
  <div class="between overview"><small>点画面预览原片片段</small><small>原片入点与出点 · 秒</small></div>
  ${cuts.map((c,i)=>{
    const a=items[c.id]
    const pin=review.locks?.some(([id,s,e])=>id===c.id&&s===c.start&&e===c.end)
    return `<div id="cut-${i}" class="cut"><small>${String(i+1).padStart(2,'0')}</small>
    ${btn('playCut',pic(c.thumb||a?.thumb)+icon('play',true),'preview',i,'预览片段',!usable(a))}
    <div class="grow"><h3 class="ell">${esc(a?.name||'找不到原片')} ${pin?'<span class="badge green">已锁定</span>':''}</h3><p class="sub ell">${esc(c.reason)}</p></div>
    <span class="range">${sec(c.start)} – ${sec(c.end)}</span>
    ${btn('reveal',icon('folder'),'quiet',c.id,'显示原片',!a?.available)}</div>`
  }).join('')}</div>`
}
