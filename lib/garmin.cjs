// Garmin Connect Personal API: the runner's own key lives only in server env vars.
// Endpoints follow Garmin's reference client (github.com/garmin/connect-personal-api-python).
const BASE=()=>(process.env.GARMIN_PERSONAL_API_BASE_URL||'https://personal.connectapi.garmin.com').replace(/\/$/,'');
const TOKEN_PATH='/personalapitoken-service/personal-api/personal-api-key/token';
const SEARCH_PATH='/activitylist-service/activities/search/activities';
const PAGE=100,MAX_PAGES=10,REFRESH_WINDOW=3600;
let cache=null;

class GarminError extends Error{constructor(status,code,detail=''){super(code);this.status=status;this.code=code;this.detail=detail}}
// Diagnostics for Vercel logs: status, path and a short body excerpt only. Never the key or token.
const excerpt=async r=>{try{return (await r.text()).replace(/\s+/g,' ').slice(0,200)}catch{return ''}};
const TIMEOUT=30000;
const configured=()=>Boolean(process.env.GARMIN_PERSONAL_API_KEY);
const now=()=>Math.floor(Date.now()/1000);
function jwtExpiry(token){try{const exp=JSON.parse(Buffer.from(token.split('.')[1],'base64url').toString('utf8')).exp;return Number.isFinite(exp)?exp:null}catch{return null}}

// Exchange the personal key for a bearer token (valid 24 hours) and reuse it while the function is warm.
async function bearer(force=false){
  const key=process.env.GARMIN_PERSONAL_API_KEY;if(!key)throw new GarminError(503,'not_configured');
  if(!force&&cache&&cache.key===key&&cache.expiresAt-now()>REFRESH_WINDOW)return cache.token;
  const r=await fetch(BASE()+TOKEN_PATH,{method:'POST',headers:{Accept:'*/*',Authorization:`ApiKey ${key}`},signal:AbortSignal.timeout(TIMEOUT)});
  if(r.status===401||r.status===403)throw new GarminError(401,'key_rejected');
  if(r.status===429)throw new GarminError(429,'rate_limited');
  if(!r.ok)throw new GarminError(502,'token_failed',`token HTTP ${r.status}: ${await excerpt(r)}`);
  let token=(await r.text()).trim();
  // The reference client returns raw JWT text; accept a JSON wrapper too in case Garmin sends one.
  if(token.startsWith('{')){try{const j=JSON.parse(token);token=String(j.access_token||j.accessToken||j.token||'')}catch{token=''}}
  if(!token||token.split('.').length!==3)throw new GarminError(502,'token_failed','token reply was not a JWT');
  cache={key,token,expiresAt:jwtExpiry(token)||now()+82800};
  return token;
}

async function get(path,params,retried=false){
  const url=new URL(BASE()+path);for(const [k,v]of Object.entries(params||{}))url.searchParams.set(k,String(v));
  const r=await fetch(url,{headers:{Accept:'application/json',Authorization:`Bearer ${await bearer(retried)}`},signal:AbortSignal.timeout(TIMEOUT)});
  if(r.status===401&&!retried)return get(path,params,true);
  if(r.status===401||r.status===403)throw new GarminError(401,'key_rejected');
  if(r.status===429)throw new GarminError(429,'rate_limited');
  if(!r.ok)throw new GarminError(502,'garmin_request_failed',`${path} HTTP ${r.status}: ${await excerpt(r)}`);
  const text=await r.text();
  try{return text?JSON.parse(text):null}catch{throw new GarminError(502,'invalid_response',`${path} returned non-JSON: ${text.replace(/\s+/g,' ').slice(0,200)}`)}
}

// Running, trail, treadmill, track and virtual runs all carry "running" in their Garmin type key.
const RUNNING=/running/i;
function normalise(a){
  const type=String(a?.activityType?.typeKey||a?.activityType||'');
  if(!RUNNING.test(type)||a.activityId==null)return null;
  const date=String(a.startTimeLocal||a.startTimeGMT||'').slice(0,10);
  const distance=Number(a.distance),moving=Number(a.movingDuration??a.duration??a.elapsedDuration),hr=Number(a.averageHR);
  return {
    id:`garmin-${a.activityId}`,name:String(a.activityName||'Run').slice(0,200),
    distanceKm:Number.isFinite(distance)&&distance>0?Math.round(distance)/1000:0,
    movingSeconds:Number.isFinite(moving)&&moving>0?Math.round(moving):0,
    date:/^\d{4}-\d{2}-\d{2}$/.test(date)?date:'',source:'garmin-api',
    averageHeartrate:Number.isFinite(hr)&&hr>0?Math.round(hr):null
  };
}

// Garmin may send a bare list or wrap it in an object; accept the common wrappers.
function listOf(body){
  if(Array.isArray(body))return body;
  for(const key of ['activityList','activities','items','results','data'])if(Array.isArray(body?.[key]))return body[key];
  if(Array.isArray(body?.ActivitiesForDay?.payload))return body.ActivitiesForDay.payload;
  throw new GarminError(502,'invalid_response',`activity search returned ${body===null?'nothing':typeof body==='object'?'object with keys '+Object.keys(body).slice(0,12).join(','):typeof body}`);
}
async function runs(startDate,endDate){
  const out=[];let truncated=false;
  for(let page=0;page<MAX_PAGES;page++){
    const rows=listOf(await get(SEARCH_PATH,{start:page*PAGE,limit:PAGE,startDate,endDate}));
    for(const row of rows){const run=normalise(row);if(run)out.push(run)}
    if(rows.length<PAGE)break;
    if(page===MAX_PAGES-1)truncated=true;
  }
  return {activities:out,truncated};
}

// Optional shared code so a public deployment does not expose the runner's activities.
function authorised(req){
  const code=process.env.BUILD_SYNC_CODE;if(!code)return true;
  return String(req.headers.authorization||'')===`Bearer ${code}`;
}
const resetCache=()=>{cache=null};
module.exports={listOf,configured,authorised,runs,normalise,bearer,GarminError,resetCache,TOKEN_PATH,SEARCH_PATH};
