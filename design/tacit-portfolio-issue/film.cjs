// The redesign's stills and clip, from the prototype itself: node film.cjs <tacit clone with node_modules> <address it is served at> <dir for frames, or none>
const {chromium}=require(process.argv[2]+'/node_modules/playwright-core'),url=process.argv[3],out=process.argv[4];
(async()=>{const b=await chromium.launch({executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'});
const open=async(at,w,h,d,colorScheme='dark')=>{const p=await b.newPage({viewport:{width:w,height:h},deviceScaleFactor:d,colorScheme});p.on('pageerror',e=>{throw e});await p.goto(`${url}?still&at=${at}`);await p.waitForSelector('html[data-ready]');return p};
if(out!=='none'){const FPS=25,N=Math.round(FPS*17),P=7,at={show:1.1,private:3.7,starfish:9.3,claim:12.9};
await Promise.all([...Array(P).keys()].map(async w=>{const p=await open('dark',1440,1190,1.5),from=Math.floor(N*w/P),to=Math.floor(N*(w+1)/P);
for(let i=0;i<to;i++){await p.evaluate(([i,FPS,at])=>{for(const[n,s]of Object.entries(at)){const el=document.querySelector(`[data-do="${n}"]`);if(i===Math.round(s*FPS)){el.style.minWidth=el.offsetWidth+'px';shore.act(n)}el.style.transform=i>=Math.round((s-.16)*FPS)&&i<Math.round(s*FPS)?'scale(.95)':''}shore.step(1/FPS);shore.frame();for(const a of document.getAnimations()){a.pause();a.currentTime=(a.currentTime||0)+1000/FPS}},[i,FPS,at]);
if(i>=from)await p.screenshot({path:`${out}/${String(i).padStart(4,'0')}.jpg`,type:'jpeg',quality:95})}await p.close()}))}
await Promise.all([['dark',1440,1190,2,'redesign-locked'],['open',1440,1190,2,'redesign-open'],['empty',1440,1190,2,'redesign-empty'],['open',1440,1190,2,'redesign-light','light'],['dark',390,844,3,'redesign-phone-locked'],['open',390,1480,3,'redesign-phone-open']].map(async([at,w,h,d,n,c])=>{const p=await open(at,w,h,d,c);await p.screenshot({path:`${__dirname}/${n}.png`})}));
await b.close()})();
