'use strict'
// Keep the active volume explicit. Never reapply a model choice to a different card.
const deviceNames=['DJI Pocket','DJI Action','DJI Nano','DJI','iPhone','GoPro','Insta360','其他']
const deviceOptions=(id,current='',auto=true)=>{
 const labels=[...new Set([...deviceNames,...(db.items||[]).map(a=>a.device)])]
 return `<label class="field">设备名称<select id="${id}"><option value="">${auto?'自动识别':'选择设备'}</option>
   ${labels.map(x=>`<option value="${esc(x)}" ${x===current?'selected':''}>${esc(x==='DJI'?'DJI（型号未确认）':x)}</option>`).join('')}
   <option value="__custom__">自定义名称…</option></select></label>
   <label class="field" id="customField" hidden>自定义名称<input id="customModel" maxlength="52" placeholder="例如 DJI Avata"></label>`
}
function chosenDevice(id='inDevice'){
 const value=$(id)?.value||''
 if(value!=='__custom__')return value
 const name=$('customModel').value.trim()
 if(!name||/[\/\\:\n]/.test(name)||['auto','自动识别','__custom__'].includes(name.toLowerCase()))throw Error('请填写设备名称，避免斜杠和冒号')
 return name
}
let deviceTargets=[]
function correctDevice(ids){
 if(!ids.length)return
 deviceTargets=ids.slice()
 const labels=[...new Set(ids.map(k=>items[k].device))]
 modal('更正拍摄设备',`<div class="stack">
   <p>已选 ${ids.length} 项 · ${esc(labels.join('、'))}</p>
   ${deviceOptions('correctModel',labels.length===1?labels[0]:'',false)}
   <small>更新设备标签和检索结果。原片留在现有位置，已归档的版本保持不变。</small>
  </div><div class="buttons">${btn('dismiss','取消')}${btn('applyDevice','保存设备','primary')}</div>`)
}
function mountList(list){
 db.cameras=list||[]
 db.devices=db.cameras.map(c=>c.path)
}
function cameraFields(keep){
 const volumes=db.cameras||[],old=keep?$('source')?.value:''
 const chosen=volumes.find(c=>c.path===old)||(!old&&volumes.length===1?volumes[0]:null)
 const pick=volumes.length?`<label class="field">存储卷<select id="source">
  <option value="">请选择一个存储卷</option>
  ${volumes.map(c=>`<option value="${esc(c.path)}" ${c===chosen?'selected':''}>${esc(c.name)}</option>`).join('')}
  </select></label>`:''
 return `<div class="box stack camera">
  <div class="between"><h3>${volumes.length?'已检测到 '+volumes.length+' 个存储卷':'连接 DJI 相机或存储卡'}</h3>${btn('devices','重新检测','small')}</div>
  <p>连接 Pocket、Action 或 Nano 并选择「文件传输」。也可插入读卡器，或从「本地文件夹」选原片。</p>
  <div class="row">${pick}${deviceOptions('inDevice')}</div>
  <small id="deviceHint"></small>
  ${toggle('includeOther','包含其他文件名，包括自定义命名的原片')}
 </div>`
}
function selectVolume(reset=false){
 const source=$('source')?.value||''
 const mounted=(db.cameras||[]).find(c=>c.path===source)
 const hint=$('deviceHint')
 if(!hint)return
 if(reset){
   $('inDevice').value='';$('customField').hidden=true;$('includeOther').checked=false
   $('customModel').value=''
 }
 const all=$('includeOther').checked
 hint.textContent=mounted
   ? (mounted.hint?'识别为 '+mounted.hint+' · ':'')+(all?'将读取此 DCIM 下全部兼容原片，请核对范围。':'默认读取 DJI / OSMO 命名的原片，可手动指定设备。')
   : '内置存储和存储卡分别导入。可读取 MP4、MOV、JPG 等，跳过 LRF 预览。'
 hint.classList.toggle('amber',all)
 $('dialog').querySelectorAll('[data-a=runImport],[data-a=cameraCount]').forEach(b=>b.disabled=!mounted)
}
async function countCamera(){
 const args=intakeOptions()
 if(!args.source)throw Error('请先选择一个存储卷')
 if(args.from&&args.until&&args.from>args.until)throw Error('结束日期不能早于开始日期')
 const button=$('dialog').querySelector('[data-a=cameraCount]')
 button.dataset.a='stop';button.textContent='停止检查'
 toast('正在检查相机文件…')
 let result
 try{result=await job('cameraCount',args,'正在检查相机文件')}
 finally{button.dataset.a='cameraCount';button.textContent='先查数量'}
 if(!$('dialog').open||!$('source')||JSON.stringify(args)!==JSON.stringify(intakeOptions()))return
 toast(`范围内有 ${result.videos} 条视频、${result.photos} 张照片，共 ${size(result.bytes)}。${result.failed.length?'有 '+result.failed.length+' 项无法读取。':''}导入时再按内容去重。`)
}
