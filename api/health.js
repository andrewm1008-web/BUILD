const crypto=require('node:crypto');
// keyCheck lets the owner confirm which key the server holds without exposing it:
// length plus the first 8 hex characters of its SHA-256 hash.
const keyCheck=key=>key?{length:key.length,sha256:crypto.createHash('sha256').update(key).digest('hex').slice(0,8),trimmed:key===key.trim()}:null;
module.exports=async(req,res)=>{res.statusCode=200;res.setHeader('Cache-Control','no-store');res.setHeader('Content-Type','application/json');res.end(JSON.stringify({ok:true,app:'BUILD',version:require('../package.json').version,garminConfigured:Boolean(process.env.GARMIN_PERSONAL_API_KEY),syncCodeRequired:Boolean(process.env.BUILD_SYNC_CODE),keyCheck:keyCheck(process.env.GARMIN_PERSONAL_API_KEY)}))};
