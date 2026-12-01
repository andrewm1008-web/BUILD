// Garmin sync through BUILD's server route. The personal API key never reaches the browser.
(()=>{
  const API='/api/garmin/activities',CODE_KEY='build.syncCode';
  let ready=false,needsCode=false,busy=false,lastSync=0,lastError='';
  const code=()=>{try{return localStorage.getItem(CODE_KEY)||''}catch{return ''}};
  const since=()=>{
    const fallback=new Date(Date.now()-120*86400000).toISOString().slice(0,10),today=new Date().toISOString().slice(0,10);
    const start=typeof plan!=='undefined'&&/^\d{4}-\d{2}-\d{2}$/.test(plan.startDate||'')?plan.startDate:'';
    return start&&start<fallback&&start<=today?start:fallback;
  };
  const messages={rate_limited:'Garmin is busy. Try again in a few minutes.',key_rejected:'Garmin rejected the personal API key. Create a new key in Garmin Connect and update BUILD’s server settings.',sync_timeout:'Garmin took too long to answer. Try again.',not_configured:'Garmin sync is not set up on this server yet.'};

  async function sync(showMessage=false){
    if(!ready||busy)return false;
    if(needsCode&&!code()){lastError='code';refresh();return false}
    busy=true;refresh();
    try{
      const headers=needsCode?{Authorization:`Bearer ${code()}`}:{};
      const response=await fetch(`${API}?since=${since()}`,{headers,cache:'no-store'});
      const data=await response.json().catch(()=>({}));
      if(response.status===401){try{localStorage.removeItem(CODE_KEY)}catch{}lastError='code';if(showMessage)notify('That sync code was not accepted.');return false}
      if(!response.ok)throw Error(messages[data.error]||'Could not sync Garmin. Your existing runs are safe.');
      const incoming=(data.activities||[]).map(BuildData.activity);
      const old=activities,oldProfile=profile,byId=new Map(activities.map(a=>[a.id,a]));let added=0,updated=0;
      for(const run of incoming){
        const existing=byId.get(run.id);
        if(!existing){byId.set(run.id,run);added++;continue}
        // Same id keeps reviews and matches attached; refresh edited Garmin details only.
        if(existing.source==='garmin-api'&&JSON.stringify(existing)!==JSON.stringify(run)){byId.set(run.id,{...existing,...run});updated++}
      }
      activities=[...byId.values()];profile={...profile,source:'garmin-api'};
      try{save()}catch(error){activities=old;profile=oldProfile;throw error}
      lastSync=Date.now();lastError='';
      // Do not discard an in-progress review or import dialog during a background sync.
      if(!document.querySelector('.sheet'))render();
      if(showMessage){const matched=automaticMatches().size;notify(`${added} new run${added===1?'':'s'}${updated?` · ${updated} updated`:''} · ${matched} matched to your plan${data.truncated?' · import older runs by CSV':''}.`)}
      return true;
    }catch(error){lastError='sync';if(showMessage)notify(error.message);return false}
    finally{busy=false;refresh()}
  }

  function refresh(){document.getElementById('liveSync')?.remove();addControls()}
  function addControls(){
    const mount=document.getElementById('garminConnection');if(!mount||mount.querySelector('#liveSync'))return;
    if(!ready){if(!mount.textContent)mount.innerHTML='<p class="muted-copy">Garmin sync runs on the hosted BUILD app. Import a Garmin CSV here instead.</p>';return}
    const box=document.createElement('section');box.id='liveSync';box.className='card live-sync';
    if(needsCode&&!code()){
      box.innerHTML='<form id="syncCodeForm" class="sync-code"><span class="eyebrow">Garmin sync</span><p>Enter your BUILD sync code once on this device.</p><input id="syncCodeInput" type="password" autocomplete="current-password" aria-label="Sync code" required><button class="primary" type="submit">Save</button></form>';
      mount.replaceChildren(box);
      box.querySelector('form').onsubmit=e=>{e.preventDefault();const v=document.getElementById('syncCodeInput').value.trim();if(!v)return;try{localStorage.setItem(CODE_KEY,v)}catch{}lastError='';refresh();sync(true)};
      return;
    }
    const when=lastSync?`Last synced ${new Date(lastSync).toLocaleTimeString([],{hour:'2-digit',minute:'2-digit'})}.`:'Runs sync when you open BUILD.';
    box.innerHTML=`<div><span class="eyebrow">Garmin</span><p>${lastError==='sync'?'Last sync failed. Your runs are safe.':when}</p></div><button id="syncGarmin" class="primary">${busy?'Syncing…':'Sync now'}</button>`;
    mount.replaceChildren(box);
    const button=document.getElementById('syncGarmin');button.disabled=busy;button.onclick=()=>sync(true);
  }

  new MutationObserver(addControls).observe(document.documentElement,{childList:true,subtree:true});
  async function initialise(){
    if(location.hostname.endsWith('github.io')||location.protocol==='file:')return;
    try{
      const response=await fetch('/api/health',{cache:'no-store'});
      if(!response.ok||!response.headers.get('content-type')?.includes('application/json'))return;
      const health=await response.json();ready=health.app==='BUILD'&&health.garminConfigured===true;needsCode=health.syncCodeRequired===true;
      if(!ready)return;refresh();await sync(false);
    }catch{}
  }
  document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible'&&ready&&Date.now()-lastSync>300000)sync(false)});
  window.addEventListener('online',()=>{if(ready)sync(false)});
  initialise();
})();
