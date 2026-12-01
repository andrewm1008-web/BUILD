const {test,beforeEach}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const garmin=require('../lib/garmin.cjs');
const route=require('../api/garmin/activities.js');
const health=require('../api/health.js');

const jwt=exp=>`x.${Buffer.from(JSON.stringify({exp})).toString('base64url')}.y`;
const garminRun=(id,extra={})=>({activityId:id,activityName:`Run ${id}`,activityType:{typeKey:'running'},startTimeLocal:'2027-02-01 07:10:00',distance:10012.4,movingDuration:2901.6,duration:2950,averageHR:151.4,...extra});
function respond(status,body,type='application/json'){return {ok:status>=200&&status<300,status,text:async()=>typeof body==='string'?body:JSON.stringify(body),headers:{get:()=>type}}}
function mockFetch(handler){const calls=[];global.fetch=async(url,init={})=>{calls.push({url:String(url),init});return handler(String(url),init,calls.length)};return calls}
function call(handler,{query={},headers={}}={}){
  return new Promise(resolve=>{const res={statusCode:200,headers:{},setHeader(k,v){this.headers[k.toLowerCase()]=v},end(body){resolve({status:this.statusCode,headers:this.headers,body:body?JSON.parse(body):null})}};handler({method:'GET',query,headers},res)});
}
beforeEach(()=>{garmin.resetCache();process.env.GARMIN_PERSONAL_API_KEY='personal-key';delete process.env.BUILD_SYNC_CODE});

test('exchanges the personal key with the ApiKey scheme and reuses the bearer token',async()=>{
  const calls=mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(200,jwt(Math.floor(Date.now()/1000)+86400),'text/plain'):respond(200,[garminRun(1)]));
  await garmin.runs('2027-01-01','2027-02-02');await garmin.runs('2027-01-01','2027-02-02');
  const tokenCalls=calls.filter(c=>c.url.endsWith(garmin.TOKEN_PATH));
  assert.equal(tokenCalls.length,1);
  assert.equal(tokenCalls[0].init.method,'POST');
  assert.equal(tokenCalls[0].init.headers.Authorization,'ApiKey personal-key');
  const search=new URL(calls[1].url);
  assert.equal(search.pathname,garmin.SEARCH_PATH);
  assert.equal(search.searchParams.get('startDate'),'2027-01-01');
  assert.match(calls[1].init.headers.Authorization,/^Bearer x\./);
});

test('normalises running types and skips other sports',()=>{
  assert.deepEqual(garmin.normalise(garminRun(42)),{id:'garmin-42',name:'Run 42',distanceKm:10.012,movingSeconds:2902,date:'2027-02-01',source:'garmin-api',averageHeartrate:151});
  assert.equal(garmin.normalise(garminRun(43,{activityType:{typeKey:'trail_running'}})).id,'garmin-43');
  assert.equal(garmin.normalise(garminRun(44,{activityType:{typeKey:'treadmill_running'}})).id,'garmin-44');
  assert.equal(garmin.normalise(garminRun(45,{activityType:{typeKey:'cycling'}})),null);
  assert.equal(garmin.normalise(garminRun(46,{activityType:{typeKey:'strength_training'}})),null);
});

test('pages through activity search until a short page',async()=>{
  const full=Array.from({length:100},(_,i)=>garminRun(i+1));
  const calls=mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(200,jwt(Math.floor(Date.now()/1000)+86400)):respond(200,new URL(url).searchParams.get('start')==='0'?full:[garminRun(500)]));
  const result=await garmin.runs('2027-01-01','2027-02-02');
  assert.equal(result.activities.length,101);assert.equal(result.truncated,false);
  assert.deepEqual(calls.slice(1).map(c=>new URL(c.url).searchParams.get('start')),['0','100']);
});

test('refreshes an expired bearer token once, then reports a rejected key',async()=>{
  let searches=0;
  mockFetch(url=>{if(url.endsWith(garmin.TOKEN_PATH))return respond(200,jwt(Math.floor(Date.now()/1000)+86400));searches++;return searches===1?respond(401,{}):respond(200,[garminRun(1)])});
  assert.equal((await garmin.runs('2027-01-01','2027-02-02')).activities.length,1);
  garmin.resetCache();
  mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(401,'bad'):respond(200,[]));
  assert.equal((await call(route)).body.error,'key_rejected');
});

test('route reports configuration, sync-code, rate-limit and date errors',async()=>{
  delete process.env.GARMIN_PERSONAL_API_KEY;
  assert.equal((await call(route)).status,503);
  process.env.GARMIN_PERSONAL_API_KEY='personal-key';process.env.BUILD_SYNC_CODE='secret code';
  assert.equal((await call(route)).status,401);
  mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(200,jwt(Math.floor(Date.now()/1000)+86400)):respond(429,{}));
  const limited=await call(route,{headers:{authorization:'Bearer secret code'}});
  assert.equal(limited.status,429);assert.equal(limited.headers['cache-control'],'no-store');
  assert.equal((await call(route,{query:{since:'2027-13-40'},headers:{authorization:'Bearer secret code'}})).status,400);
});

test('route returns normalised runs and never leaks the key',async()=>{
  mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(200,jwt(Math.floor(Date.now()/1000)+86400)):respond(200,[garminRun(7),garminRun(8,{activityType:{typeKey:'cycling'}})]));
  const result=await call(route,{query:{since:'2026-01-01'}});
  assert.equal(result.status,200);
  assert.deepEqual(result.body.activities.map(a=>a.id),['garmin-7']);
  assert.ok(!JSON.stringify(result).includes('personal-key'));
  const h=await call(health);
  assert.equal(h.body.garminConfigured,true);assert.equal(h.body.syncCodeRequired,false);
  assert.ok(!JSON.stringify(h).includes('personal-key'));
});

test('Garmin activity CSV exports import with titles, running subtypes and fractional times',()=>{
  const ctx=vm.createContext({});vm.runInContext(fs.readFileSync('calendar.js','utf8')+fs.readFileSync('data.js','utf8')+';this.BuildData=BuildData',ctx);
  const csv='Activity Type,Date,Favorite,Title,Distance,Calories,Time,Avg HR\nRunning,2027-02-01 07:10:00,false,Easy 10k,10.01,650,00:49:30.4,145\nTreadmill Running,2027-02-02 18:00:00,false,Treadmill,8.00,500,00:40:00,140\nCycling,2027-02-03 09:00:00,false,Ride,30,800,01:00:00,130\n';
  const result=ctx.BuildData.activitiesCSV(csv,'km');
  assert.equal(result.activities.length,2);assert.equal(result.skipped,1);
  assert.equal(result.activities[0].name,'Easy 10k');assert.equal(result.activities[0].movingSeconds,2970);
  assert.equal(result.activities[0].date,'2027-02-01');assert.equal(result.activities[0].source,'activity-csv');
});

test('accepts wrapped activity lists and explains unexpected replies',async()=>{
  assert.equal(garmin.listOf([1]).length,1);
  assert.equal(garmin.listOf({activityList:[1,2]}).length,2);
  assert.equal(garmin.listOf({activities:[1]}).length,1);
  assert.throws(()=>garmin.listOf({foo:1}),e=>e.code==='invalid_response'&&/foo/.test(e.detail));
  mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(200,jwt(Math.floor(Date.now()/1000)+86400)):respond(200,{activityList:[garminRun(9)]}));
  assert.deepEqual((await call(route)).body.activities.map(a=>a.id),['garmin-9']);
});

test('reports the failing Garmin step and logs detail without the key',async()=>{
  const logged=[],original=console.error;console.error=(...a)=>logged.push(a.join(' '));
  try{
    mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(200,jwt(Math.floor(Date.now()/1000)+86400)):respond(400,'bad startDate'));
    assert.equal((await call(route)).body.error,'garmin_request_failed');
    garmin.resetCache();
    mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(500,'down'):respond(200,[]));
    assert.equal((await call(route)).body.error,'token_failed');
    garmin.resetCache();
    mockFetch(url=>url.endsWith(garmin.TOKEN_PATH)?respond(200,JSON.stringify({access_token:jwt(Math.floor(Date.now()/1000)+86400)})):respond(200,[garminRun(3)]));
    assert.equal((await call(route)).status,200);
  }finally{console.error=original}
  assert.match(logged[0],/HTTP 400: bad startDate/);
  assert.ok(!logged.join('\n').includes('personal-key'));
});
