const {configured,authorised,runs}=require('../../lib/garmin.cjs');
const isDate=s=>{if(!/^\d{4}-\d{2}-\d{2}$/.test(s))return false;const d=new Date(`${s}T00:00:00Z`);return Number.isFinite(+d)&&d.toISOString().slice(0,10)===s};
module.exports=async(req,res)=>{
  res.setHeader('Cache-Control','no-store');res.setHeader('Content-Type','application/json');
  const reply=(status,data)=>{res.statusCode=status;res.end(JSON.stringify(data))};
  if(req.method!=='GET'){res.setHeader('Allow','GET');return reply(405,{error:'method_not_allowed'})}
  if(!configured())return reply(503,{error:'not_configured'});
  if(!authorised(req))return reply(401,{error:'sync_code_required'});
  const today=new Date().toISOString().slice(0,10);
  const since=req.query?.since||new Date(Date.now()-120*86400000).toISOString().slice(0,10);
  if(!isDate(since)||since>today)return reply(400,{error:'invalid_date'});
  try{
    const {activities,truncated}=await runs(since,today);
    return reply(200,{activities,truncated,since});
  }catch(error){
    // One line per failure in Vercel logs so the cause is visible. Detail never includes the key or token.
    console.error('[garmin] sync failed:',error.code||error.name,error.detail||error.message);
    if(error.code==='key_rejected')return reply(502,{error:'key_rejected'});
    if(error.status===429)return reply(429,{error:'rate_limited'});
    if(error.name==='TimeoutError'||error.name==='AbortError')return reply(504,{error:'sync_timeout'});
    if(['token_failed','garmin_request_failed','invalid_response'].includes(error.code))return reply(502,{error:error.code});
    return reply(502,{error:'sync_failed'});
  }
};
