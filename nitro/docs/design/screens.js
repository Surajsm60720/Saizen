const HERO=[FR,16498,113415,21519,171018]
const TREND=[FR,16498,113415,171018,182255,189046,127230,161645]
const SEASON=[182255,189046,199066,185660,170942,171018]
const TOP=[...D.order].sort((a,b)=>M[b].sc-M[a].sc).slice(0,8)
const epOf=(id,n)=>id==FR&&D.eps[n-1]?D.eps[n-1]:{n,t:'Episode '+n,s:''}
const epName=e=>e.t=='Episode '+e.n?e.t:`${e.n}. ${esc(e.t)}`
const epImg=(id,n)=>epOf(id,n).img||M[id].b||M[id].img
const total=id=>M[id].eps||12
const cwOf=id=>st.cw.find(c=>c.id==id)
const isSaved=(id,e)=>st.saved.some(x=>x.id==id&&x.e==e)
const isQ=(id,e)=>st.queue.some(x=>x.id==id&&x.e==e)
const left=c=>Math.ceil((1-c.p)*(M[c.id].dur||24))
const R={}

function hero(slides){return `<div class="hero" ${K('c')}><div class="pager">${slides.map(s=>`<div class="slide">${s.art}<div class="ht"><h1>${esc(s.t)}</h1><p>${s.m}</p><button class="btn glass" ${on(s.f)}>${s.a}</button></div></div>`).join('')}</div>
<div class="dots">${slides.map((s,i)=>`<button aria-label="Show ${esc(s.t)}" aria-current="${i==st.hero}" ${on(()=>goSlide(i))}></button>`).join('')}<button class="pp" aria-label="${st.slide?'Pause':'Start'} slideshow" ${on(up(()=>st.slide=!st.slide))}>${ic(st.slide?'pause.fill':'play.fill',14)}</button></div></div>`}
const brandNav=(t,r)=>`<span class="brandw">${t}</span>${st.incog?`<span class="incog glass">${ic('eye.slash.fill',15)}Incognito</span>`:''}<span class="sp"></span>${r}`
const browse=(f)=>{st.f={...fresh().f,...f};st.q='';st.res='';st.editing=false;st.more=false;tab('search',true)}
const note=(t,m,a,f)=>`${h2(t)}<div class="note"><span class="grow sub">${m}</span><button class="btn sm tint" ${on(f)}>${a}</button></div>`
function cwMenu(el,c){menu(el,[{t:'Mark episode watched',i:'checkmark.circle.fill',f:()=>{if(c.e>=total(c.id))st.cw=st.cw.filter(x=>x!=c);else{c.e++;c.p=0}}},{t:'Hide from Home',i:'eye.slash.fill',red:1,f:()=>st.cw=st.cw.filter(x=>x!=c)}],`${esc(M[c.id].t)}, episode ${c.e}`)}
const cwCard=c=>{const m=M[c.id];return `<div class="cw"><button class="art2" aria-label="Play ${esc(m.t)}" ${on(()=>play(c.id,c.e))}>${img(epImg(c.id,c.e))}<span class="circ fill">${ic('play.fill',20)}</span>${c.p?prog(c.p):''}</button>
<div class="flex"><button class="grow" ${on(()=>openM(c.id))}><b class="clamp1">${esc(m.t)}</b><span class="cap">${isSaved(c.id,c.e)?'Offline':c.p?'Resume':'Next'} · Ep ${c.e}${c.p?` · ${left(c)} min left`:''}</span></button><button class="circ" data-cw ${K('c')} aria-label="Options for ${esc(m.t)}" ${on(el=>cwMenu(el,c))}>${ic('ellipsis',22)}</button></div></div>`}
const mrail=(t,ids,f,sub)=>h2(t,f&&(()=>browse(f)))+rail(ids.map((id,i)=>card(id,sub&&sub[i])).join(''))
const seqRow=(after,ids)=>`${h2('Continue this franchise')}<div class="sub h2s">After ${esc(after)}</div><div class="plain">${ids.map(id=>row({lead:img(M[id].img,'th'),t:esc(M[id].t),s:meta('Sequel',M[id].y),chev:1,f:()=>openM(id)})).join('')}</div>`

R.home=p=>{
 if(p.err)return {t:'Home',body:empty('wifi.slash','Can’t refresh Home','Check your connection.',`<button class="btn pri" ${on(up(()=>p.err=0))}>Try again</button><button class="lnk" ${on(()=>push('downloads'))}>Open downloads</button>`)}
 if(p.load)return {t:'',bleed:1,body:`<div class="skel" style="height:440px;border-radius:0"></div><div class="skel" style="height:22px;width:180px;margin:28px 16px 14px"></div><div class="rail">${'<div class="skel" style="flex:none;width:124px;height:186px"></div>'.repeat(3)}</div>`}
 let b=hero(HERO.map(id=>{const m=M[id];return {art:img(m.img),t:m.t,m:meta(m.y,m.g[0],m.eps>1?m.eps+' episodes':fmt(m.f),m.sc+'%'),a:'View details',f:()=>openM(id)}}))
 if(st.fallback)b+=`<div class="note" style="margin-top:14px;align-items:flex-start">${ic('exclamationmark.triangle.fill',24,'acc')}<div class="grow"><b style="font-size:15px">AniList is unavailable</b><div class="cap">Showing the MyAnimeList catalog. Connect MAL for list sync while AniList is down.</div><button class="acc" style="font-size:15px;margin-top:8px" ${on(()=>push('accounts'))}>Connect MAL</button></div><button aria-label="Dismiss" ${on(up(()=>st.fallback=false))}>${ic('xmark',16)}</button></div>`
 if(st.incog)b+=p.sess&&st.cw.length?h2('This session')+rail(st.cw.slice(0,1).map(cwCard).join('')):note('Incognito','Your session ends when you turn off Incognito.','Browse',()=>tab('search'))
 else{
  if(st.set.cw)b+=st.cw.length?h2('Continue watching')+rail(st.cw.map(cwCard).join('')):note('Continue watching','Your next episode will appear here.','Browse',()=>tab('search'))
  b+=st.cols.filter(c=>c.ids.length).map(c=>mrail(esc(c.n),c.ids)).join('')
  b+=seqRow(M[16498].t,[20958])
 }
 b+=mrail('Trending now',TREND,{sort:'Trending'})+mrail('Popular · Fall 2026',SEASON,{sort:'Popularity'})
 if(!st.incog)b+=signedIn()?mrail('Prequels & sequels',[182255,185660,20958],0,['Sequel · 2026','Sequel · 2025','Sequel · 2017'])+mrail('For you · Fantasy, Action',[101922,11061,142770,5114,101759],{g:['Fantasy'],sort:'Popularity',l:'Not in my list'}):note('From your list','Connect AniList or MyAnimeList for sequels and recommendations.','Accounts',()=>push('accounts'))
 b+=mrail('Top rated',TOP,{sort:'Score'})
 return {t:'',bleed:1,nav:brandNav('Saizen',navBtn('arrow.down.circle','Downloads',()=>push('downloads'))),body:b}}

const fchips=()=>{const f=st.f,a=f.g.map(g=>[g,()=>f.g=f.g.filter(x=>x!=g)]);for(const k of ['y','se','f','st','l'])if(f[k]!='Any')a.push([f[k],()=>f[k]='Any']);if(f.sort!='Best match')a.push([f.sort,()=>f.sort='Best match']);return a}
const match=(m,q)=>!q||(m.t+' '+(m.en||'')).toLowerCase().includes(q.toLowerCase())
function results(){const f=st.f;let r=D.order.map(i=>M[i]).filter(m=>match(m,st.res)&&f.g.every(g=>m.g.includes(g))&&(f.y=='Any'||m.y==f.y)&&(f.se=='Any'||cap1(m.se)==f.se)&&(f.f=='Any'||fmt(m.f)==f.f)&&(f.st=='Any'||cap1(m.st)==f.st)&&(f.l=='Any'||(f.l=='In my list')==!!st.list[m.id]))
 const s={Score:(a,b)=>b.sc-a.sc,'Newest release':(a,b)=>b.y-a.y,'Oldest release':(a,b)=>a.y-b.y,'Title (romaji)':(a,b)=>a.t.localeCompare(b.t),'Title (English)':(a,b)=>(a.en||a.t).localeCompare(b.en||b.t)}[f.sort];return s?r.sort(s):r}
const doSearch=()=>{st.res=st.q.trim();st.editing=false;st.more=false;document.activeElement.blur();render()}
R.search=()=>{const ch=fchips();let b=`<h1 class="large">Search</h1>`+searchF(st.q,'Title or keyword',v=>{st.q=v;st.editing=true;render()},doSearch,()=>{st.q='';st.res=ch.length?'':null;st.editing=false})
 if(ch.length)b+=chips([...ch,['Clear filters',()=>{st.f=fresh().f;if(!st.res)st.res=null}]])
 if(st.editing){const sg=st.q?D.order.map(i=>M[i]).filter(m=>match(m,st.q)).slice(0,5):[]
  b+=`<div class="plain">${row({lead:ic('magnifyingglass'),c:'act',t:st.q?`Search for “${esc(st.q)}”`:'Clear title',f:doSearch})}</div>`+(sg.length?h2('From trending')+`<div class="plain">${sg.map(m=>row({in:76,lead:img(m.img,'th'),t:esc(m.t),f:()=>openM(m.id)})).join('')}</div>`:'')}
 else if(st.res!=null){const r=results()
  if(!r.length)b+=empty('magnifyingglass','No matches','Check the spelling or try another title.',`<button class="btn tint" ${on(()=>document.querySelector('#dev .search input').focus())}>Edit search</button>`)
  else b+=h2('Results')+`<div class="plain" ${K('n')}>${r.slice(0,st.more?99:7).map(m=>row({in:76,lead:img(m.img,'th'),t:esc(m.t),s:(m.en&&m.en!=m.t?esc(m.en)+'<br>':'')+meta(fmt(m.f),m.y,m.eps&&m.eps+' eps',m.sc+'%'),chev:1,f:()=>openM(m.id)})).join('')}</div>`+(r.length>7&&!st.more?`<div class="pad" style="margin-top:14px"><button class="btn tint" ${on(up(()=>st.more=true))}>Load more</button></div>`:'')}
 else b+=h2('Explore by genre')+`<div class="genres">${[['Fantasy',FR],['Action',16498],['Drama',20665],['Comedy',140960]].map(([g,id])=>`<button ${on(()=>browse({g:[g]}))}>${img(M[id].b)}<span>${g}</span></button>`).join('')}</div>`+h2('Trending now')+`<div class="grid">${[...TREND,140960,101922,142770,21827].map(id=>card(id,0,1)).join('')}</div>`
 return {t:'Search',large:1,right:navBtn('line.3.horizontal.decrease','Filters',()=>sheet('filters',{f:{...st.f,g:[...st.f.g]}}),ch.length?'badge':''),body:b}}

const DAYS=[['Mon',28],['Tue',29],['Wed',30],['Thu',31],['Fri',1],['Sat',2],['Sun',3]]
R.schedule=()=>{const ids=[171018,182255,113415,189046,185660,199066,170942,FR,161645],times=['09:30','13:00','16:30','18:30','20:00','21:30']
 const rows=d=>d==4?[]:[0,1,2,3,4].map(i=>({id:ids[(d*3+i)%9],tm:times[(i+(d==2?0:d%2))],e:3+(d*5+i*3)%20})).filter(r=>st.src=='Season'||(signedIn()&&st.list[r.id]))
 const r=rows(st.day),today=st.day==2,past=x=>st.day<2||(today&&x.tm<'17:00'),nx=r.filter(x=>!past(x)),er=r.filter(past)
 const line=(x,i,old)=>row({c:old?'aired':'',in:138,lead:`<span class="time">${x.tm}</span>${img(M[x.id].img,'th')}`,t:`<span class="clamp2">${esc(M[x.id].t)}</span>`,s:(today&&!old&&!i?'<span class="acc" style="font-weight:600">Up next</span> · ':'')+`Episode ${x.e} · ${fmt(M[x.id].f)}`,f:()=>openM(x.id)})
 let b=`<h1 class="large" style="margin-bottom:2px">Schedule</h1><div class="sub pad" style="margin-bottom:14px">Dec 28 – Jan 3 · Local time</div>`+seg(['Season','My list'],st.src,v=>st.src=v)
 b+=`<div class="days">${DAYS.map(([d,n],i)=>`<button aria-selected="${i==st.day}" ${on(up(()=>st.day=i))}>${d}<b class="${i==2?'acc':''}" ${i==2&&st.day!=2?'style="color:var(--ac)"':''}>${n}</b><i style="${rows(i).length?'':'visibility:hidden'}"></i></button>`).join('')}</div>`
 if(!r.length)return {t:'Schedule',large:1,body:b+(st.src!='Season'&&!signedIn()?empty('calendar','Sign in to see your list','Sign in with AniList or MAL in Settings to see your list.',`<button class="btn tint" ${on(()=>push('accounts'))}>Accounts</button>`):empty('calendar','Nothing airing',st.src=='Season'?'Nothing airs on this day.':'Nothing from your Watching list airs on this day.'))}
 b+=h2(today?'Today':`${DAYS[st.day][0]}, ${st.day<4?'Dec':'Jan'} ${DAYS[st.day][1]}`,0,r.length+' airing'+(r.length>1?'s':''))+`<div class="plain">${nx.map((x,i)=>line(x,i)).join('')}</div>`
 if(er.length)b+=`<div class="sh" style="margin:22px 16px 4px">${nx.length?'Earlier today':'Already aired'}</div><div class="plain">${er.map((x,i)=>line(x,i,1)).join('')}</div>`
 return {t:'Schedule',large:1,body:b}}

function play(id,e,o={}){st.sheet=st.menu=null;st.player={id,e,t:o.t||M[id].t,pos:o.pos??(cwOf(id)?.e==e&&cwOf(id).p?cwOf(id).p*1440:95),paused:false,speed:'1×',q:'1080p',cc:'English',...o};render('push')}
R.anime=p=>{const id=p.id,m=M[id],c=cwOf(id),L=st.list[id],n=total(id),fr=id==FR;p.tab??='Episodes'
 const next=c?.e||(L?Math.min(L.p+1,n):1),watched=e=>L?e<=L.p:c?e<c.e:false
 let b=`<div class="dh">${img(m.img)}<div><h1>${esc(m.t)}</h1><div class="sub">${meta(fmt(m.f),m.y,n>1&&n+' episodes',m.sc&&'★ '+m.sc+'%')}</div><div class="cap" style="margin-top:4px">${m.g.slice(0,4).join(' · ')}</div>
 <button class="btn pri" style="margin-top:18px" ${on(()=>play(id,next))}>${ic('play.fill',20)}${c||L?'Continue':'Play'} episode ${next}</button>
 <div class="acts">${signedIn()&&!st.incog?`<button ${on(()=>editList(id))}>${ic(L?'checkmark.circle.fill':'plus',26)}${L?L.s:'Add to list'}</button>`:''}${st.incog?'':`<button ${on(()=>sheet('cols',{id}))}>${ic(st.cols.some(x=>x.ids.includes(id))?'bookmark.fill':'bookmark',26)}Collections</button>`}<button ${on(()=>toast('Trailer opens in the browser'))}>${ic('film',26)}Trailer</button></div></div></div>`
 if(!st.incog)b+=grp(tog('Save next episode','On Wi-Fi with at least 1 GB free',st,'autosave'))
 b+=seg(['Episodes','About','Relations'],p.tab,v=>p.tab=v)
 if(p.tab=='Episodes'){const size=12,starts=[];for(let i=1;i<=n;i+=size)starts.push(i);p.from??=starts.filter(s=>s<=next).at(-1);const to=Math.min(n,p.from+size-1);p.sel??=[]
  b+=`<div class="tool"><button class="btn sm" ${K('c')} ${on(el=>menu(el,starts.slice(0,30).map(s=>({t:`${s}–${Math.min(n,s+size-1)}`,ck:s==p.from,f:()=>p.from=s})),'Episode range'))}>${p.from}–${to} of ${n} ${ic('chevron.up.chevron.down',13)}</button><span class="sp"></span><button class="acc" style="font-size:15px;padding:8px" ${on(up(()=>{p.selm=!p.selm;p.sel=[]}))}>${p.selm?'Cancel':'Select'}</button><button class="btn sm tint" ${on(()=>dlPick(id,p.sel))}>${ic('arrow.down.circle',18)}${p.sel.length?p.sel.length:'Download'}</button></div><div class="plain" ${K('n')}>`
  for(let e=p.from;e<=to;e++){const ep=epOf(id,e),act=c?.e==e,un=isSaved(id,e)||isQ(id,e),sel=p.sel.includes(e)
   b+=row({in:p.selm?16:140,c:p.selm&&un?'dis':'',lead:(p.selm?ic(sel?'checkmark.circle.fill':'circle',24,sel?'acc':''):'')+`<span class="thw">${img(epImg(id,e),'th w')}${watched(e)?`<span class="ok">${ic('checkmark',14)}</span>`:''}${act&&c.p?prog(c.p):''}</span>`,
    t:`<span class="clamp2" style="font-size:15px;font-weight:500">${epName(ep)}</span>`,s:(act?'<span class="acc">Continue</span> · ':'')+meta(watched(e)&&'Watched',isSaved(id,e)?'Saved':isQ(id,e)&&'In queue',act&&c.p?left(c)+' min left':(m.dur||24)+' min'),
    f:()=>p.selm?(p.sel=sel?p.sel.filter(x=>x!=e):[...p.sel,e],render()):isSaved(id,e)?play(id,e):openSrc(id,e)})}
  b+='</div>'+(to<n?`<div class="pad" style="margin-top:12px"><button class="btn tint" ${on(up(()=>p.from=to+1))}>Next episodes · ${to+1}–${Math.min(n,to+size)}</button></div>`:'')}
 else if(p.tab=='About'){b+=h2('Story')+prose(m.d,p)+h2('Information')+`<dl class="facts">${[['Status',cap1(m.st)],['Season',m.se&&cap1(m.se)+' '+m.y],['Studio',m.studio],['Source',cap1(m.src)],['Length',m.dur&&`About ${m.dur} min`],['English title',m.en]].filter(x=>x[1]).map(([k,v])=>`<dt>${k}</dt><dd>${esc(v)}</dd>`).join('')}</dl>`
  b+=h2('Opening & Ending')+(fr?`<div class="sub h2s">Tap a theme to copy it</div><div class="plain">${D.themes.map(([k,t,a])=>row({in:70,lead:`<span class="cap" style="width:42px;font-weight:600">${k}</span>`,t,s:a,r:ic('doc.on.doc',20),f:()=>{navigator.clipboard?.writeText(`${t} — ${a}`).catch(()=>{});toast('Copied. Paste into Spotify or YouTube')}})).join('')}</div>`:'<p class="sub pad">No themes found for this title</p>')
  if(fr)b+=mrail('Source material',[118586],0,['Manga · 2020'])+h2('Characters')+rail(D.chars.map(x=>pcard(x,'character')).join(''))+h2('Voice actors')+rail(D.vas.map(x=>pcard(x,'staff',D.chars.find(c=>c.id==x.ch).n)).join(''))+h2('Staff')+rail(D.staff.map(x=>pcard(x,'staff',x.role)).join(''))
  b+=mrail('More like this',fr?D.recs:TOP.filter(x=>x!=id).slice(0,6))}
 else{const w=fr?[[FR,'This title'],[170068,'Side story'],[182255,'Sequel'],[189513,'Side story']]:[16498,20958].includes(id)?[[16498,id==16498?'This title':'Prequel'],[20958,id==20958?'This title':'Sequel']]:[171018,185660].includes(id)?[[171018,id==171018?'This title':'Prequel'],[185660,id==185660?'This title':'Sequel']]:[]
  b+=w.length?h2('Watch order')+`<div class="plain">${w.map(([x,r],i)=>row({in:110,lead:`<span class="num">${i+1}</span>${img(M[x].img,'th')}`,t:`<span class="clamp2">${esc(M[x].t)}</span>`,s:x==id?`<span class="acc">This title</span> · ${M[x].y}`:meta(r,M[x].y,M[x].sc&&M[x].sc+'%'),chev:x!=id,f:x==id?0:()=>openM(x)})).join('')}</div>`:empty('film','No related titles','No franchise links on AniList for this title.')}
 return {t:m.t,bleed:1,fade:1,notabs:1,body:b}}

const dob=d=>d?.month?new Date(2000,d.month-1,d.day||1).toLocaleDateString('en',{month:'long',day:'numeric'})+(d.year?', '+d.year:''):''
const facts=a=>`<dl class="facts" style="margin-bottom:8px">${a.filter(x=>x[1]).map(([k,v])=>`<dt>${k}</dt><dd>${esc(v)}</dd>`).join('')}</dl>`
function bio(x,p,h='About'){const [main,...sp]=x.d.split('~!');let b=main.trim()?h2(h)+prose(main.trim(),p):''
 if(sp.length)b+=`<div style="margin-top:18px">${grp([row({t:'Story spoilers',r:ic(p.sp?'chevron.up':'chevron.down',16),f:up(()=>p.sp=!p.sp)}),p.sp&&`<div class="row sub">${esc(sp[0].split('!~')[0])}</div>`])}</div>`;return b}
const prof=(x,sq)=>`<div class="prof">${img(x.img,sq?'sq':'')}<h1>${esc(x.n||x.t)}</h1>${x.jp?`<div class="sub">${esc(x.jp)}</div>`:''}</div>`
R.character=p=>{const x=D.chars.find(c=>c.id==p.id);return {t:x.n,fade:1,body:prof(x)+facts([['Gender',x.gender],['Age',x.age],['Born',dob(x.dob)],['Favourites',x.fav?.toLocaleString('en')]])+bio(x,p)+mrail('Appears in',[FR,182255,118586],0,['Anime · Main','Anime · Main','Manga · Main'])}}
R.staff=p=>{const x=[...D.vas,...D.staff,...D.creators].find(c=>c.id==p.id),ch=D.chars.find(c=>c.id==x.ch)
 return {t:x.n,fade:1,body:prof(x)+facts([['Occupation',x.occ?.slice(0,3).join(', ')],['From',x.home],['Born',dob(x.dob)],['Active',x.act?.length&&(x.act[1]?x.act.join('–'):'Since '+x.act[0])],['Favourites',x.fav?.toLocaleString('en')]])+(ch?h2('Voice roles')+rail(pcard(ch,'character','Sousou no Frieren')):'')+bio(x,p)+(ch?'':mrail('Staff credits',[FR,182255,118586],0,[x.role,x.role,x.role]))}}
R.manga=p=>{const m=M[p.id];return {t:m.t,fade:1,body:prof(m,1).replace('</div>',`<div class="cap">${meta('Manga',m.y)}</div><div class="cap">${m.g.join(' · ')}</div></div>`)+h2('Anime adaptations')+`<div class="plain">${[FR,182255].map(i=>row({in:76,lead:img(M[i].img,'th'),t:esc(M[i].t),s:meta('TV',M[i].y),chev:1,f:()=>openM(i)})).join('')}</div>`+bio({d:m.d},p,'Synopsis')+h2('Creators')+rail(D.creators.map(x=>pcard(x,'staff',x.role)).join(''))+mrail('Related titles',[170068,189513])}}
