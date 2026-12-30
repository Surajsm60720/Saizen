const M=D.media, FR=154587
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
const ic=(n,z=22,c='')=>`<i class="ic ${c}" style="--m:var(--i-${n.replace(/\./g,'_')});--z:${z}px" aria-hidden="true"></i>`
const img=(k,c='')=>`<img class="${c}" data-i="${k}" alt="" draggable="false">`
const cap1=s=>s?s[0]+s.slice(1).toLowerCase().replace(/_/g,' '):''
const fmt=f=>({TV_SHORT:'TV Short',MOVIE:'Movie',SPECIAL:'Special',MANGA:'Manga',NOVEL:'Novel',MUSIC:'Music'}[f]||f||'')
const meta=(...a)=>a.filter(Boolean).join(' · ')
let H=[]
const on=f=>`data-h="${H.push(f)-1}"`
const inp=f=>`data-in="${H.push(f)-1}"`
const chg=f=>`data-ch="${H.push(f)-1}"`

const ACC=[['Gold','#e8c478'],['Sky','#7eb8ff'],['Azure','#3b82f6'],['Indigo','#818cf8'],['Teal','#2dd4bf'],['Mint','#4ade80'],['Violet','#c084fc'],['Rose','#fb7185']]
const mkMod=(m,adult)=>({id:m[0],n:m[1],on:!!m[2],kind:m[3],q:m[4],ok:m[5]||0,all:m[6]||0,last:m[7]||'No checks yet',adult})
function fresh(){return {
 tab:'home',stacks:{home:[['home']],search:[['search']],schedule:[['schedule']],more:[['settings']],adult:[['adult']]},
 sheet:null,menu:null,alert:null,player:null,toast:null,
 incog:false,adult:false,signed:{AniList:true,MyAnimeList:false},sync:false,fallback:false,
 acc:'#e8c478',glass:60,frost:true,
 set:{skip:false,gest:true,d2:10,d3:30,auto:false,low:false,buf:false,q:'1080p',cw:true,mark:90,wifi:true,par:2},
 cw:[{id:FR,e:6,p:.5},{id:113415,e:12,p:0},{id:171018,e:4,p:.3}],
 list:{[FR]:{s:'Watching',sc:9,p:5,r:0},113415:{s:'Watching',sc:8,p:11,r:0},171018:{s:'Watching',sc:0,p:3,r:0},21519:{s:'Completed',sc:9,p:1,r:1},16498:{s:'Completed',sc:9,p:25,r:0}},
 cols:[{n:'Weekend rewatch',ids:[21519,FR,5114,9253]},{n:'With friends',ids:[140960,128547]}],
 autosave:false,hero:0,slide:false,
 q:'',res:null,editing:false,more:false,f:{g:[],y:'Any',se:'Any',f:'Any',st:'Any',sort:'Best match',l:'Any'},
 day:2,src:'Season',
 queue:[{id:FR,e:9,st:'downloading',p:.62},{id:FR,e:10,st:'paused',p:.2}],
 saved:[{id:FR,e:7},{id:FR,e:8},{id:113415,e:12}],open:{[FR]:true},cache:146,folder:'On My iPhone › Saizen',
 mods:[...S.mods.map(m=>mkMod(m,false)),mkMod(['sample-a','Sample Source A',1,'HLS','1080p'],true),mkMod(['sample-b','Sample Source B',0,'MP4','720p'],true)],
 mf:{en:false,kind:'Any',q:'Any',t:''},mq:'',cats:[],
 aprim:'sample-a',aq:'',atags:[],ares:false,
}}
let st=fresh()

/* navigation */
const stack=()=>st.stacks[st.tab]
const cur=()=>stack().at(-1)
function push(r,p={}){st.sheet=st.menu=null;stack().push([r,p]);render(r=='anime'?'zoom':'push')}
function back(){if(stack().length>1){stack().pop();render('pop')}}
function tab(t,reset){st.sheet=st.menu=null;if(t==st.tab||reset)st.stacks[t]=st.stacks[t].slice(0,1);st.tab=t;render()}
function sheet(n,p={}){st.menu=null;st.sheet={n,p};render('sheet')}
function closeSheet(){st.sheet=null;render()}
function menu(el,items,head){st.menu={items,head,at:anchor(el)};render('menu')}
function alertBox(t,m,ok,fn,danger=true){st.menu=null;st.alert={t,m,ok,fn,danger};render('alert')}
let tt
function toast(m){st.toast=m;render();clearTimeout(tt);tt=setTimeout(()=>{st.toast=null;document.querySelector('#dev .toast')?.remove()},2200)}
const up=(f)=>()=>{f();render()}
const signedIn=()=>st.signed.AniList||st.signed.MyAnimeList

/* controls */
const K=k=>`data-k="${k}"`
const navBtn=(i,l,f,c='')=>`<button class="nb2 glass ${c}" ${K('c')} aria-label="${l}" ${on(f)}>${ic(i,22)}</button>`
const navTxt=(t,f)=>`<button class="nb2 glass txt" ${K('c')} ${on(f)}>${t}</button>`
const grp=(rows,h='',f='')=>`<section class="sec">${h?`<div class="sh">${h}</div>`:''}<div class="grp">${[].concat(rows).filter(Boolean).join('')}</div>${f?`<div class="sf">${f}</div>`:''}</section>`
function row(o){const tag=o.f?'button':'div';const lead=o.lead||(o.i?`<span class="tile" style="--b:${o.b||'#3a3a3c'}">${ic(o.i)}</span>`:'')
 return `<${tag} class="row ${o.c||''}" ${o.k?K(o.k):''} style="--in:${o.in||(o.i?58:16)}px" ${o.f?on(o.f):''} ${o.attr||''}>${lead}<span class="grow">${o.t}${o.s?`<small>${o.s}</small>`:''}</span>${o.v!=null?`<span class="val">${o.v}</span>`:''}${o.r||''}${o.chev?ic('chevron.right',15,'chev'):''}</${tag}>`}
const sw=(v,l,f)=>`<button class="sw" ${K('c')} role="switch" aria-checked="${!!v}" aria-label="${esc(l)}" ${on(()=>{f(!v);render()})}></button>`
const tog=(t,s,o,k,c='')=>row({t,s,c,k:'c',r:sw(o[k],t,v=>o[k]=v)})
const pick=(t,o,k,opts,s)=>row({t,s,k:'c',v:`${o[k]} ${ic('chevron.up.chevron.down',14)}`,f:el=>menu(el,opts.map(x=>({t:x,ck:x==o[k],f:()=>o[k]=x})))})
const seg=(opts,v,f)=>`<div class="seg" ${K('c')} role="tablist">${opts.map(o=>`<button role="tab" aria-selected="${o==v}" ${on(up(()=>f(o)))}>${o}</button>`).join('')}</div>`
const stepper=(o,k,min,max,l)=>`<span class="step" ${K('c')}><button aria-label="Decrease ${l}" ${o[k]<=min?'disabled':''} ${on(up(()=>o[k]--))}>${ic('minus',18)}</button><button aria-label="Increase ${l}" ${o[k]>=max?'disabled':''} ${on(up(()=>o[k]++))}>${ic('plus',18)}</button></span>`
function slider(t,o,k,min,max,step,fmtv,s='',c='',live){const p=(o[k]-min)/(max-min)*100
 return `<div class="row col2 ${c}" ${K('c')}><div class="flex"><span class="grow">${t}${s?`<small>${s}</small>`:''}</span><span class="val">${fmtv(o[k])}</span></div><input type="range" min="${min}" max="${max}" step="${step}" value="${o[k]}" style="--p:${p}%" aria-label="${t}" ${inp(el=>{o[k]=+el.value;el.style.setProperty('--p',(o[k]-min)/(max-min)*100+'%');el.previousElementSibling.lastElementChild.textContent=fmtv(o[k]);live&&live()})}></div>`}
const field=(v,ph,f,c='')=>`<input class="field ${c}" value="${esc(v)}" placeholder="${ph}" aria-label="${ph}" ${inp(el=>f(el.value))}>`
const searchF=(v,ph,f,enter,clear)=>`<div class="search" ${K('c')}>${ic('magnifyingglass',20)}<input data-keep="s" value="${esc(v)}" placeholder="${ph}" aria-label="${ph}" ${inp(el=>f(el.value))} data-en="${H.push(enter||(()=>{}))-1}">${v?`<button aria-label="Clear search" ${on(up(clear))}>${ic('xmark.circle.fill',20)}</button>`:''}</div>`
const prog=p=>`<div class="prog"><i style="width:${p*100}%"></i></div>`
const empty=(i,t,m,a='')=>`<div class="empty">${ic(i,56)}<h2>${t}</h2><p>${m}</p>${a}</div>`
const h2=(t,f,s='')=>f?`<button class="h2" ${on(f)}>${t}${ic('chevron.right',18)}</button>`:`<h2 class="h2">${t}${s?`<small>${s}</small>`:''}</h2>`
const rail=x=>`<div class="rail" ${K('n')}>${x}</div>`
const openM=id=>push(M[id].type=='MANGA'?'manga':'anime',{id})
const card=(id,sub,noMeta)=>{const m=M[id];return `<button class="card" ${on(()=>openM(id))}>${img(m.img)}<b>${esc(m.t)}</b>${noMeta?'':`<span class="cap">${sub||meta(fmt(m.f),m.y,m.sc&&m.sc+'%')}</span>`}</button>`}
const pcard=(p,kind,sub)=>`<button class="card person" ${on(()=>push(kind,{id:p.id}))}>${img(p.img)}<b>${esc(p.n)}</b><span class="cap">${esc(sub||cap1(p.role))}</span></button>`
const chips=a=>a.length?`<div class="chips">${a.map(([t,f])=>t=='Clear filters'?`<button class="chip clr" ${on(up(f))}>Clear all</button>`:`<button class="chip" aria-label="Remove ${esc(t)}" ${on(up(f))}>${esc(t)} ${ic('xmark',13)}</button>`).join('')}</div>`:''
const prose=(t,p)=>`<p class="prose ${p.x?'':'cut'}">${esc(t)}</p>${t.length>220?`<button class="more" ${on(up(()=>p.x=!p.x))}>${p.x?'Show less':'Read more'}</button>`:''}`
