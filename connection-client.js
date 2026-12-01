// Garmin sync through BUILD's server route. The personal API key never reaches the browser.
(()=>{
 const API='/api/garmin/activities',CODE_KEY='build.syncCode';
 let checked=false,healthFailed=false,ready=false,needsCode=false,busy=false,failed='',lastSync=Number(localStorage.getItem('build.lastSync')||0);
 const code=()=>{try{return localStorage.getItem(CODE_KEY)||''}catch{return ''}};
 // Sync from the plan start (or the last 120 days, whichever is earlier).
 const since=()=>{
  const fallback=new Date(Date.now()-120*86400000).toISOString().slice(0,10),today=new Date().toISOString().slice(0,10);
  const start=typeof plan!=='undefined'&&/^\d{4}-\d{2}-\d{2}$/.test(plan.startDate||'')?plan.startDate:'';
  return start&&start<fallback&&start<=today?start:fallback;
 };
 const messages={
  rate_limited:'Garmin is busy. Your existing training is safe; try again in a few minutes.',
  key_rejected:'Garmin rejected the personal API key. Create a new key in Garmin Connect and update BUILD’s server settings.',
  sync_timeout:'Garmin took too long to answer. Try again.',
  not_configured:'Garmin sync is not set up on this server yet.',
  token_failed:'Garmin would not issue an access token. Try again later.',
  garmin_request_failed:'Garmin refused the activity request. Your existing runs are safe.',
  invalid_response:'Garmin sent an unexpected reply. Your existing runs are safe.'
 };
 async function sync(showMessage=false){
  if(!ready||busy)return false;
  if(needsCode&&!code()){controls(true);return false}
  busy=true;controls(true);
  try{
   const response=await fetch(`${API}?since=${since()}`,{headers:needsCode?{Authorization:`Bearer ${code()}`}:{},cache:'no-store'});
   const data=await response.json().catch(()=>({}));
   if(response.status===401){try{localStorage.removeItem(CODE_KEY)}catch{}failed='';if(showMessage)notify('That sync code was not accepted.');return false}
   if(!response.ok)throw Error(messages[data.error]||'Sync could not finish. Your existing runs and reviews are safe.');
   const incoming=(data.activities||[]).map(BuildData.activity),old=activities,oldProfile=profile,byId=new Map(activities.map(a=>[a.id,a]));let added=0,updated=0;
   for(const run of incoming){
    const previous=byId.get(run.id);
    if(!previous){byId.set(run.id,run);added++;continue}
    // Same id keeps reviews and matches attached; refresh edited Garmin details only.
    if(previous.source==='garmin-api'&&JSON.stringify(previous)!==JSON.stringify(run)){byId.set(run.id,{...previous,...run});updated++}
   }
   activities=[...byId.values()];profile={...profile,source:'garmin-api'};
   try{save()}catch(error){activities=old;profile=oldProfile;throw error}
   failed='';lastSync=Date.now();try{localStorage.setItem('build.lastSync',String(lastSync))}catch{}
   if(!document.querySelector('.sheet'))render();
   if(showMessage)notify(`${added?added+' new run'+(added===1?'':'s')+' synced':updated?updated+' run'+(updated===1?'':'s')+' updated':'Runs are up to date'} · ${automaticMatches().size} automatically matched.${data.truncated?' Some older runs are outside this sync window.':''}`);
   return true;
  }catch(error){failed=error.message;if(showMessage)notify(error.message);return false}
  finally{busy=false;controls(true)}
 }
 function controls(replace=false){
  const mount=document.getElementById('garminConnection');if(!mount)return;
  if(mount.querySelector('#liveSync')&&!replace)return;
  let markup='';
  if(!checked)markup='<div><span class="eyebrow">Garmin</span><p>Checking your connection…</p></div>';
  else if(healthFailed)markup='<div><span class="eyebrow">Connection check unavailable</span><p>Could not reach BUILD’s server. Saved training is unchanged.</p></div><button class="secondary" id="retryConnection">Try again</button>';
  else if(!ready)markup='<div><span class="eyebrow">Garmin setup needed</span><p>Garmin sync is not configured for this address. You can still import a Garmin CSV.</p></div><button class="secondary" id="retryConnection">Recheck setup</button>';
  else if(needsCode&&!code())markup='<form id="syncCodeForm" class="sync-code"><span class="eyebrow">Garmin sync</span><p>Enter your BUILD sync code once on this device.</p><input id="syncCodeInput" type="password" autocomplete="current-password" aria-label="Sync code" required><button class="primary" type="submit">Save</button></form>';
  else markup=`<div><span class="sync-status"><i class="status-dot"></i>${failed?'Sync paused':'Garmin connected'}</span><p>${busy?'Syncing your runs…':failed?escapeHTML(failed):'Syncs on open and when you return.'}${lastSync&&!busy&&!failed?' Last synced '+new Date(lastSync).toLocaleTimeString('en-GB',{hour:'2-digit',minute:'2-digit'})+'.':''}</p>${state.screen==='settings'&&needsCode?'<button class="text-btn" id="forgetSyncCode">Forget sync code on this device</button>':''}</div><button id="syncGarmin" class="secondary" ${busy?'disabled':''}>${busy?'Syncing…':'Sync now'}</button>`;
  const box=document.createElement('section');box.id='liveSync';box.className='card live-sync';box.setAttribute('aria-busy',String(!checked||busy));box.innerHTML=markup;mount.replaceChildren(box);
  document.getElementById('retryConnection')?.addEventListener('click',initialise);
  document.getElementById('syncGarmin')?.addEventListener('click',()=>sync(true));
  document.getElementById('syncCodeForm')?.addEventListener('submit',e=>{e.preventDefault();const v=document.getElementById('syncCodeInput').value.trim();if(!v)return;try{localStorage.setItem(CODE_KEY,v)}catch{}failed='';sync(true)});
  document.getElementById('forgetSyncCode')?.addEventListener('click',()=>{try{localStorage.removeItem(CODE_KEY)}catch{}controls(true);notify('Sync code removed from this device. Your runs and reviews remain saved.')});
 }
 new MutationObserver(()=>controls()).observe(document.documentElement,{childList:true,subtree:true});
 async function initialise(){
  checked=false;healthFailed=false;controls(true);
  try{const r=await fetch('/api/health',{cache:'no-store'});if(!r.ok||!r.headers.get('content-type')?.includes('application/json'))throw Error('Connection check failed');const h=await r.json();if(h.app!=='BUILD')throw Error('Unexpected response');ready=h.garminConfigured===true;needsCode=h.syncCodeRequired===true}catch{healthFailed=true;ready=false}
  checked=true;controls(true);if(ready)await sync(false);
 }
 document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible'&&ready&&Date.now()-lastSync>300000)sync(false)});
 window.addEventListener('online',()=>{if(ready)sync(false)});initialise();
})();
