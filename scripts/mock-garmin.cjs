// Local stand-in for Garmin's Personal API, for trying sync without a real key.
// Run with `npm run mock:garmin`, then start the dev server with the env vars in .claude/launch.json.
const http=require('node:http');
const port=Number(process.env.MOCK_GARMIN_PORT)||8799;
const day=n=>new Date(Date.now()-n*86400000).toISOString().slice(0,10);
const jwt=()=>`x.${Buffer.from(JSON.stringify({exp:Math.floor(Date.now()/1000)+86400})).toString('base64url')}.y`;
const run=(id,daysAgo,name,km,minutes,hr,typeKey='running')=>({activityId:id,activityName:name,activityType:{typeKey},startTimeLocal:`${day(daysAgo)} 07:00:00`,distance:km*1000,movingDuration:minutes*60,duration:minutes*60+40,averageHR:hr});
const activities=[
  run(101,1,'Easy 10k',10.02,47.5,142),
  run(102,3,'Threshold 3x12',14.1,58.2,161),
  run(103,5,'Morning Ride',30,60,128,'cycling'),
  run(104,6,'Long run',26.4,118,149),
  run(105,8,'Treadmill recovery',8,42,135,'treadmill_running')
];
http.createServer((req,res)=>{
  const url=new URL(req.url,'http://localhost');
  if(req.method==='POST'&&url.pathname.endsWith('/personal-api-key/token')){
    if(!String(req.headers.authorization||'').startsWith('ApiKey ')){res.writeHead(401);return res.end('missing key')}
    res.writeHead(200,{'Content-Type':'text/plain'});return res.end(jwt());
  }
  if(req.method==='GET'&&url.pathname==='/activitylist-service/activities/search/activities'){
    const start=Number(url.searchParams.get('start')||0);
    // Wrapped on purpose, to exercise the wrapper handling.
    res.writeHead(200,{'Content-Type':'application/json'});return res.end(JSON.stringify({activityList:start?[]:activities}));
  }
  res.writeHead(404);res.end('not found');
}).listen(port,'127.0.0.1',()=>console.log(`Mock Garmin on http://127.0.0.1:${port}`));
