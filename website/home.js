// The home page (2026-12-23; 2026-12-28): the wallet and its hold, what linking gives, the balances, the Make private thread, and the film.
const $=(s,r=document)=>r.querySelector(s),$$=(s,r=document)=>[...r.querySelectorAll(s)],still=matchMedia('(prefers-reduced-motion:reduce)');
const press=(g,b)=>$$('button',g).forEach(x=>x.setAttribute('aria-pressed',x===b));
const feed=$('#feed'),acc=$$('li',feed),fig=$('#fig');let now=38176,run=0,seen=false;
const say=n=>fig.textContent='$'+Math.round(n).toLocaleString('en-US');
const count=(to,ms)=>{const from=now,id=++run,t0=performance.now();if(still.matches){now=to;return say(to)}(function f(t){if(id!==run)return;const q=Math.min(1,Math.max(0,(t-t0)/ms)),e=1-(1-q)**4;now=from+(to-from)*e;say(now);q<1&&requestAnimationFrame(f)})(t0)};
let play=0;const show=k=>{const id=++play,on=acc.filter(l=>k=='all'||l.dataset.g==k);acc.forEach(l=>{l.hidden=!on.includes(l);l.classList.remove('land','wait')});
 if(still.matches){now=on.reduce((s,l)=>s+ +l.dataset.v,0);return say(now)}
 let sum=0;run++;now=0;say(0);on.forEach(l=>l.classList.add('wait'));on.forEach((l,i)=>setTimeout(()=>{if(id!==play)return;l.classList.replace('wait','land');sum+= +l.dataset.v;count(sum,420)},60+i*(k=='all'?130:90)))};
$$('#places button').forEach(b=>b.onclick=()=>{seen=true;press($('#places'),b);show(b.dataset.k)});
new IntersectionObserver((e,o)=>{if(e[0].isIntersecting){o.disconnect();seen||still.matches||show('all')}},{rootMargin:'0px 0px -12% 0px'}).observe(fig);
// Earns, how soon, cost, limits, who: the app's own answers (Model/PrivatePlaces.swift). What stays hidden: docs, Privacy.
const F={aztec:['Earns nothing','5 to 15 minutes','0.5%','$100 a day, more with a co-signer','Aztec accounts, or any Ethereum address'],pools:['Earns in Aave','15 minutes to a few hours','Shown before you send','At least $10','Anyone'],rail:['Earns nothing','About an hour','0.25%','No limit','Anyone on Ethereum']};
const P={pools:['Privacy Pools',['paid','hold'],'Pays anyone. What stays hidden is which deposit paid which payment.'],rail:['Railgun',['paid','hold','got','much','did'],'To someone with Railgun, it stays private, start to finish. To anyone else on Ethereum, who got it and how much show.'],aztec:['Aztec',['paid','hold','got','much','did'],'To someone on Aztec, everything is private: your balance, who you pay and how much. To an Ethereum address, who got it and how much show.']};
const HUE={aztec:'#c8fa00',pools:'#f2f1ec',rail:'#62626c'};// each place's own colour (Design/ReceiveCard.swift)
const fact=n=>$$('.deck button').forEach(b=>$('.fact',b).textContent=F[b.dataset.k][n]);let touched=false,at='';fact(0);
$$('.led li').forEach((l,i)=>l.style.setProperty('--i',i));
$$('.ask button').forEach(b=>b.onclick=()=>{touched=true;press($('.ask'),b);fact(+b.dataset.f)});
const pick=k=>{at=k;const [n,h,c]=P[k];$$('.deck button').forEach(b=>{const on=b.dataset.k==k;b.setAttribute('aria-pressed',on);$('.mv b',b).textContent=on?'Chosen':'Move in'});
 $$('.led li').forEach(l=>{const x=h.includes(l.dataset.r),r=$('.r',l);l.classList.toggle('hid',x);if(x){r.setAttribute('role','img');r.setAttribute('aria-label','Hidden')}else{r.removeAttribute('role');r.removeAttribute('aria-label')}});
 $('#cap').textContent=c;$('#slip').hidden=true;const s=$('#send');s.hidden=false;s.textContent='Send USDC to '+n};
$$('.deck button').forEach(b=>b.onclick=()=>{touched=true;pick(b.dataset.k)});
$('#send').onclick=()=>{touched=true;$('#send').hidden=true;$('#slipi').innerHTML=$('.deck .'+at+' .ai').outerHTML;$('#slipn').textContent='USDC to '+P[at][0];$('#slips').textContent=F[at][0];$('#slip').style.setProperty('--hue',HUE[at]);$('#slip').hidden=false};
new IntersectionObserver((e,o)=>{if(e[0].isIntersecting){o.disconnect();setTimeout(()=>touched||pick('pools'),1900)}},{threshold:.9}).observe($('.deck'));
const v=$('#reel'),pl=$('#play'),so=$('#sound');
const mark=()=>{const on=!v.paused;pl.setAttribute('aria-pressed',on);pl.setAttribute('aria-label',on?'Pause the film':'Play the film');so.setAttribute('aria-pressed',!v.muted);so.setAttribute('aria-label',v.muted?'Turn sound on':'Turn sound off')};
v.onplay=v.onpause=v.onvolumechange=mark;const go=()=>v.play().catch(mark);pl.onclick=()=>v.paused?go():v.pause();so.onclick=()=>{v.muted=!v.muted;v.paused&&go()};let own=false;pl.addEventListener('click',()=>own=true);
still.matches||new IntersectionObserver(e=>{if(own)return;e[0].isIntersecting?go():v.pause()},{threshold:.35}).observe(v);
const tell=$('#tell'),rest=tell.textContent,links=$('#links');
$$('button',links).forEach(b=>{const f=()=>{const n=document.createElement('b');n.textContent=$('span:last-child',b).textContent;tell.replaceChildren(n,' '+b.dataset.tag)};b.onpointerenter=e=>e.pointerType=='mouse'&&f();b.onfocus=b.onclick=f});
links.onpointerleave=e=>{if(e.pointerType=='mouse'&&!links.contains(document.activeElement))tell.textContent=rest};links.onfocusout=e=>links.contains(e.relatedTarget)||(tell.textContent=rest);

// The hero is the wallet. Hold the key and Aztec's colour spreads from it over the page; let go early and it
// goes back. Held to the end, it lands on the card the money went to and sinks in, as it does in the app.
const key=$('#hold'),again=$('#again'),fl=$('#flood'),mv=$('#mv'),word=key.textContent;let p=0,held=false,going=false,last=0,cx=0,cy=0;
const far=()=>Math.hypot(Math.max(cx,innerWidth-cx),Math.max(cy,innerHeight-cy));
const paint=()=>{fl.style.visibility=p>0?'visible':'hidden';if(still.matches){fl.style.clipPath='none';fl.style.opacity=p}else fl.style.clipPath=`circle(${p**1.7*far()}px at ${cx}px ${cy}px)`};
const clear=()=>{p=0;fl.classList.remove('sink');fl.removeAttribute('style')};
const land=()=>{going=held=false;key.classList.remove('down');key.hidden=true;key.textContent=word;again.hidden=false;mv.classList.add('priv');
 if(still.matches){fl.style.opacity=0;return clear()}
 const r=mv.getBoundingClientRect(),n=mv.nextElementSibling,b=n?n.getBoundingClientRect().top:r.bottom;
 fl.style.clipPath='inset(0px 0px 0px 0px round 0px 0px 0px 0px)';fl.classList.add('sink');
 requestAnimationFrame(()=>requestAnimationFrame(()=>{fl.style.transition='clip-path .42s cubic-bezier(.3,.75,.25,1)';fl.style.clipPath=`inset(${r.top}px ${innerWidth-r.right}px ${innerHeight-b}px ${r.left}px round 20px 20px 0px 0px)`;
  setTimeout(()=>{fl.style.transition='opacity .22s';fl.style.opacity=0;setTimeout(clear,240)},430)}))};
const tick=t=>{const d=Math.min(40,t-last);last=t;p=Math.max(0,Math.min(1,p+(held?d/1100:-d/240)));paint();if(p>=1)return land();if(p>0||held)requestAnimationFrame(tick);else{going=false;key.textContent=word}};
const down=()=>{if(held||!again.hidden)return;const r=key.getBoundingClientRect();cx=r.left+r.width/2;cy=r.top+r.height/2;held=true;key.classList.add('down');key.textContent='Keep holding';if(!going){going=true;last=performance.now();requestAnimationFrame(tick)}};
const up=()=>{held=false;key.classList.remove('down')};
key.onpointerdown=e=>{e.preventDefault();try{key.setPointerCapture(e.pointerId)}catch(_){}down()};key.onpointerup=key.onpointercancel=up;key.oncontextmenu=e=>e.preventDefault();
key.onkeydown=e=>{if((e.key==' '||e.key=='Enter')&&!e.repeat){e.preventDefault();down()}};key.onkeyup=e=>(e.key==' '||e.key=='Enter')&&up();key.onblur=up;
again.onclick=()=>{mv.classList.remove('priv');again.hidden=true;key.hidden=false;key.focus({preventScroll:true})};
// The apps are dealt from the first one's place when the list comes on screen.
if(!still.matches&&'IntersectionObserver'in window){const li=$$('li',links),o=li[0].getBoundingClientRect();li.forEach((l,i)=>{const r=l.getBoundingClientRect();l.style.setProperty('--i',i);l.style.setProperty('--dx',o.left-r.left+'px');l.style.setProperty('--dy',o.top-r.top+'px')});
 links.classList.add('deal');new IntersectionObserver((e,ob)=>{if(e[0].isIntersecting){ob.disconnect();links.classList.remove('deal');setTimeout(()=>li.forEach(l=>l.style.transitionDelay='0s'),900)}},{threshold:.25}).observe(links)}
