if(location.hash=='#locked')document.body.classList.add('locked');
const {createStage}=await import('/starfish/glyph/engine.js'),{createStarfish,starView}=await import('/starfish/glyph/starfish.js');
for(const c of document.querySelectorAll('canvas')){if(!c.offsetParent)continue;const w=+c.dataset.w;c.style.width=w+'px';c.style.height=w*400/446+'px';
const s=createStage(c,{crop:[257,70,446,400],clear:true,grid:1.5}),f=createStarfish(s,'155,208,176');s.fit(w,2);
s.render({T:1e9,draw(fr){fr.fieldLevel=0;f.set({tone:[.85,.85,.85,.85,.85],wave:.6,swell:1,curl:1.6});fr.solid({...f.body(starView(480,262,.8,{spin:+(c.dataset.spin||.35),tip:-.45,sway:.15})),gain:1.25})}},2)}
