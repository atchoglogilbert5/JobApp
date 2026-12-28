const assert = require("node:assert/strict");
(async()=>{
const base=process.argv[2]||"http://127.0.0.1:5000";
const read=async p=>{const r=await fetch(base+p);assert.equal(r.status,200);assert.match(r.headers.get("cache-control")||"",/no-cache/);return r.text()};
const home=await read("/");
assert.match(home,/flutter_bootstrap.js/);
assert.equal(await read("/shifts/demo"),home);
assert.ok((await read("/flutter_bootstrap.js")).length>100);
assert.ok((await read("/main.dart.js")).length>10000);
console.log("PASS homepage, route fallback, bootstrap, main bundle and cache headers");
})().catch(err=>{console.error(err.message);process.exitCode=1});
