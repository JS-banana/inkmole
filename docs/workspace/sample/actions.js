"use strict"
const $=s=>document.querySelector(s), all=s=>[...document.querySelectorAll(s)]
const esc=s=>String(s??'').replaceAll('&','&amp;').replaceAll('"','&quot;').replaceAll('<','&lt;').replaceAll('>','&gt;')
const paths={
 chat:'M11 16H8l-4 3v-4c-1.5-.8-2-2-2-4V7a4 4 0 0 1 4-4h8a4 4 0 0 1 4 4M15 10h4a3 3 0 0 1 3 3v3a3 3 0 0 1-2 3v3l-4-3h-1a3 3 0 0 1-3-3v-3a3 3 0 0 1 3-3Z',
 sun:'M12 1v22M1 12h22M6.5 2.47l11 19.06M2.47 6.5l19.06 11M6.5 21.53l11-19.06M2.47 17.5l19.06-11',
 wave:'M2 6q2.5-3 5 0t5 0 5 0 5 0M2 12q2.5-3 5 0t5 0 5 0 5 0M2 18q2.5-3 5 0t5 0 5 0 5 0',
 moon:'M20.8 13A9 9 0 0 1 11 3a9 9 0 1 0 9.8 10Z',
 day:'M17 12a5 5 0 1 0-10 0 5 5 0 1 0 10 0ZM12 1v2m0 18v2M1 12h2m18 0h2M4 4l2 2m12 12 2 2M4 20l2-2M18 6l2-2',
 check:'M3.5 12.5l5 5L20 6',ok:'M22 12a10 10 0 1 1-10-10 10 10 0 0 1 10 10ZM7 12l3.5 3.5 6.5-7',
 info:'M22 12a10 10 0 1 1-10-10 10 10 0 0 1 10 10ZM12 8v.5m0 3V17',
 settings:'M3 6h11m5 0h2M3 12h3m5 0h10M3 18h9m5 0h4M19 6a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0ZM11 12a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0ZM17 18a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0Z',
 search:'M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0Zm-2 5 6 6',
 disk:'M3 15l2.5-10h13L21 15v4H3Zm0 0h18m-4 2h.6',
 book:'M12 6Q9 3 2 5v14q7-2 10 1 3-3 10-1V5q-7-2-10 1v14',
 clock:'M3 5v5h5M3.3 10a9 9 0 1 1 .8 6M12 7v5l3 2',
 expand:'M4 4h16v16H4zM10 4v16',split:'M4 3h16q2 0 2 2v14q0 2-2 2H4q-2 0-2-2V5q0-2 2-2ZM12 3v18',
 pin:'M5.5 20.5V5q0-2 2-2h9q2 0 2 2v15.5L12 16z',
 exit:'M5 12v7h14v-7m-7 3V2M7 7l5-5 5 5',
 up:'M5 11l7-7 7 7m-7-7v16',back:'m15 5-7 7 7 7',next:'m9 5 7 7-7 7',down:'m6 9 6 6 6-6',
 open:'M6 18 18 6M7 6h11v11',cross:'M6 6l12 12M6 18 18 6',
 note:'m4 16 13-13 4 4-13 13-5 1zM14 6l4 4',more:'M5 12h.1m6.9 0h.1m6.9 0h.1',
 lock:'M5 10h14v11H5zM8 10V7a4 4 0 0 1 8 0v3m-4 5v2',
 off:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0ZM6 6l12 12',
 timer:'M12 3a9 9 0 1 1-9 9M12 7v5l3 2M3.4 8.5h.1M6 5h.1',
 warn:'M10.2 4a2 2 0 0 1 3.6 0l8 14q.9 2-2 2H4q-3 0-1.8-2zM12 9v4m0 3v.25',
 plus:'M12 5v14M5 12h14',trash:'M4 6h16M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7',
 change:'M3 7h17l-4-4m5 14H4l4 4',stop:'M6 6h12v12H6z',play:'M7 4v16l13-8z',
}
const icon=(n,c='')=>n?`<svg aria-hidden="true" viewBox="0 0 24 24" class="${c}"><path d="${paths[n]}" ${c==='goldfill'?'style="fill:currentColor"':''}/></svg>`:''
const act=(d,t,g,c='',attr='')=>`<button class="act ${c}" data-do="${d}" ${attr}>${icon(g)}${t}</button>`
const ic=(d,n,title,c='')=>`<button data-do="${d}" title="${title}" aria-label="${title}" class="ic ${c}">${icon(n)}</button>`
const spacer='<span class="flex"></span>',sep='<span class="gap"></span>'
const press=v=>`aria-pressed="${!!v}"`
const leg=(n,g,t,c='')=>`<button data-do="${n}" class="tiny ${c}">${icon(g)}${t}</button>`
const names=['ChatGPT','Claude','DeepSeek'],host=['chatgpt.com','claude.ai','chat.deepseek.com']
const glyph=i=>mark(i)
const scopeNames=['不保存','只存提问','提问与精选','问答文字']
const scopeInfo=['从现在起，不再为本机记录读取新问答。官网仍可能保留对话。','只留下之后提交的原话。回答无法在本机搜索或导出。','保留提问。下一次提交前可选留这轮完整回答。','保留之后的提问和能确认的回答文本。不含图片或附件。']
const empty=(title,txt,button='')=>`<div class="empty">${icon('book')}<b>${title}</b>${txt}${button}</div>`
let con=[], seq=0
function add(site,title,date,items){
 const j=con.length
 con.push({id:j,site,title,date,turns:items.map(([q,a,state='ok',star=false])=>({id:++seq,q,a,state,star})),gone:false})
 return j
}
add(0,'给书店画一张开业明信片','12 月 28 日',[
 ['给海边的周末书店画一张开业明信片。画上灯塔和门口打盹的猫。','我把灯塔放在海湾对岸，给窗边的那只猫留了一块阳光。'],
 ['背面只写一句。要像在邀请一位老朋友。','「这个周六，来海边翻一页吧。」']
])
add(1,'为什么只在周六开门','12 月 15 日',[
 ['家里的旧书想找个地方放，我们打算把外婆的老屋改成书店。','先把朝海的那间屋子腾出来，放一张能让人坐很久的长桌。'],
 ['为什么我总想只在周六开门？','你说过外婆家有个习惯。每到周六，大家就带一本看完的书来交换。开一天，也像是把那次聚会接下去。'],
 ['是啊，我想留下的是大家每周见一面的理由。','那就从一张长桌开始吧。新书慢慢添，老朋友照旧来。','ok',true]
])
add(2,'周末开店的准备清单','12 月 22 日',[
 ['周六试营业，哪些事可以延后？','可以先把收银和借阅分开，门口留一块写着今天推荐的黑板。','part'],
 ['把第二项单独展开。','','q']
])
add(0,'书店的名字','11 月 9 日',[
 ['外婆的老屋靠海。想取一个和时间有关的书店名字。','潮汐书屋。潮水有自己的时间表，人和书也一样。','ok',true],
 ['再想一个。','星期六的灯塔。每周亮一次，让老朋友知道你在。']
])
add(1,'给外婆的生日信','10 月 13 日',[
 ['记得小时候，每个周六都有人来家里换书。帮我从这里开头。','那时候我总盼着周六。有人敲门，带来一本旧书，也带来一下午的热闹。']
])
add(2,'挑一张适合阅读的桌子','9 月 20 日',[
 ['旧木桌要留吗？','','q'],['它靠窗，下午有阳光。','','q']
])
add(0,'整理家庭相册','8 月 4 日',[
 ['怎么整理一箱没有日期的旧照片？','把认识的人和地点写在信封上。时间不确定的，留着下次见面一起认。']
])
add(1,'第一次做小型展览','7 月 8 日',[
 ['周六的小展览，展签怎么写？','写清物品从哪里来，再留一句只有主人知道的事。']
])
const live=[0,1,2],order=[0,1,2],states=[3,1,0],web=live.map((i)=>con[i].turns.map((t,k)=>({q:t.q,a:t.a||'这是一段只停留在网页里的回答示例。',pic:i===0&&k===0})))
const drafts=['再短一点，把周六留下。','我想邀请外婆来剪彩，','']
const carets=drafts.map(t=>[t.length,t.length])
const committed=['上一轮问答文字已保存','上一轮问答文字已保存','上一轮只存了提问'],busy=[null,null,null],candidates=[null,null,null],unread=new Set()
let timeline=[8,5,6,1],personalNote='最后决定只在周六开门。那些每周来换书的人，才是我们想留下的。'
let current=0,partner=null,mode='web',side=false,reading=false,selected=1,thread=0,filterSite=-1,role=0,query='',fav=false,webMenu=-1,onlyMine=false,openEntry=false,displayDark=matchMedia('(prefers-color-scheme:dark)').matches
let lastFocus=null,failNext=false,identity=true,exportRole=0,format='md',exportTarget='current',undo=null,fromStory=false
const sheet=$('#sheet'),main=$('#content'),pos={},raf=()=>new Promise(requestAnimationFrame)
const small=()=>innerWidth<=970,thin=()=>innerWidth<=760
const valid=()=>con.filter(t=>!t.gone)
const getTurn=id=>valid().flatMap(t=>t.turns).find(k=>k.id===id)
const parent=id=>valid().find(t=>t.turns.some(k=>k.id===id))
const dataOf=id=>con.find(t=>!t.gone&&t.id===id)
const detailKey=()=>`${side?'peek':'book'}-${thread}`
const displayDate=c=>c.latest?'今天':c.date
function rich(s){
 const text=String(s??''),q=query.trim()
 if(!q)return esc(text)
 return text.split(q).map(esc).join('<mark>'+esc(q)+'</mark>')
}
let disappear
function notice(msg){clearTimeout(disappear);$('#notice').textContent=msg;disappear=setTimeout(()=>$('#notice').textContent='',3000)}


const titles=['开业明信片','周六开门的理由','试营业清单']

const views=$('#views'),paper=$('#documents'),panel=$('#quick')
let horizontal=true,boundary=false,finishStyle="group",globalStop=false,quick=-1
const paused=[false,false,false],fault=[false,false,false],people=['日常','写作','私人']
const running=i=>!(globalStop||paused[i]||fault[i]||(!identity&&i===2)||con[live[i]]?.gone)
const short=['不保存','仅提问','选留','问答']
const mark=(i)=>`<span class="markV brand-${i}" aria-hidden="true">${$('#brand'+i).innerHTML}</span>`
const policy=i=>i===2&&!identity?'身份待确认':fault[i]?'写入失败':globalStop?'全局暂停':paused[i]?'已暂停':short[states[i]]
Object.assign(paths,{pause:'M22 12a10 10 0 1 1-10-10 10 10 0 0 1 10 10ZM9 8v8m6-8v8',ask:'M4 5a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-7l-6 4v-4l-1-1zM8 8h8m-8 4h5',help:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0ZM9 9a3 3 0 1 1 4.5 2.6C12 12.5 12 12.5 12 14m0 3h.1'})
function source(i){
 const alert=!running(i)||!states[i],error=i===2&&!identity||fault[i]
 const g=error?'warn':!running(i)?'pause':busy[i]?'timer':['off','ask','pin','disk'][states[i]]
 const label=policy(i)
 const title=esc(names[i]+' · 本机记录 · '+policy(i)+' · '+committed[i])
 return `<button data-do="status-${i}" class="identity" aria-expanded="${quick===i}" title="${title}" aria-label="${title}"><span class="source"><b>${host[i]}</b><span class="by">个人 · ${people[i]}</span></span>${sep}<span class="modeStatus ${error?'red':alert?'gold':'teal'}">${icon(g)}${label}</span></button>${candidates[i]?ic('keep-'+i,'pin','精选并保留回答','gold'):''}`
}
function chrome(){
 document.documentElement.classList.toggle('dark',displayDark)
 $('#theme').innerHTML=icon(displayDark?'day':'moon')
 $('#theme').title=displayDark?'浅色外观':'深色外观'
 $('#theme').setAttribute('aria-label',$('#theme').title)
 $('#guide').innerHTML=icon('help')
 $('.window').className='window'+(horizontal?' hor':'')+(boundary?' edge':'')+(finishStyle==='tile'?' tiles':finishStyle==='group'?' grouped':'')
 for(const [name,on] of [['horizontal',horizontal],['vertical',!horizontal],['edge',boundary],['plain',finishStyle==='plain'],['tile',finishStyle==='tile'],['group',finishStyle==='group']]){
 const b=$(`[data-do="${name}"]`);b.setAttribute('aria-pressed',on);b.classList.toggle('active',on)
 }
 const show=mode==='web'&&!(side&&small()),dual=show&&partner!==null
 const services=order.map(i=>{
 const on=show&&current===i, second=dual&&partner===i
 const title=names[i]+' · '+people[i]+' · '+policy(i)+'　⌘'+(i+1)
 return `<button data-do="service-${i}" class="brandbtn ${second?'second':''}" title="${title}" aria-label="${title}" ${press(on)}>${glyph(i)}${busy[i]||unread.has(i)?`<span class="dot">${icon(busy[i]?'timer':'ok')}</span>`:''}</button>`
 }).join('')
 const local=show?ic('library','book','本机记录与回顾　⌘0'):''
 const cfg=ic('settings','settings','本机记录设置　⌘,')
 const back=act(mode==='web'?'exitpeek':'toWeb','返回 '+names[current],'back','tiny teal')
 const nav=show?ic('split','split',dual?'结束并排':'并排网页',dual?'active':'')+ic('search','search','搜本机　⇧⌘K',side?'active':''):back
 const tabs=`<div class="switch starttabs"><button data-do="library" ${press(mode==='library')}>记录</button><button data-do="story" ${press(mode==='story')}>回顾</button></div>`
 const mid=dual?'':show?source(current):mode==='web'?'搜本机':tabs
 $('#bar').innerHTML=`<div class="lights" aria-hidden="true"><i></i><i></i><i></i></div>${horizontal?'<nav class="svc">'+services+'</nav>':''}${spacer}<div class="caps">${mid}</div>${spacer}<div class="util">${nav}${horizontal?local+sep+cfg:''}</div>`
 $('#rail').hidden=horizontal
 $('#rail').innerHTML=horizontal?'':`<div class="svc">${services}</div>${spacer}<div class="util">${local}${cfg}</div>`
 views.hidden=!show
 for(let i=0;i<3;i++){
  const root=$('#browser'+i)
  root.hidden=!(show&&(i===current||i===partner))
  root.style.order=i===current?0:1
  root.classList.toggle('right',i===partner)
  root.querySelector('.caps').innerHTML=dual&&!root.hidden?source(i):''
  post(i,{theme:displayDark})
 }
}
function page(i){
 return `<!doctype html><html lang="zh-CN"><meta charset="utf-8"><style>
 *{box-sizing:border-box}
 body{margin:0;height:100dvh;display:flex;flex-direction:column;color:#242625;background:${i===1?'#fcfaf6':'#fff'};--muted:#5b6466;--paper:#fff;--ask:#f1f3f3;--edge:#d1d4d3;font:16px/1.74 -apple-system,BlinkMacSystemFont,'PingFang SC',sans-serif;-webkit-font-smoothing:antialiased}
 body.dark{color:#f3f5f4;background:#232627;--muted:#b6c3c1;--paper:#2c3033;--ask:#353c3e;--edge:#5a6568}
 header{display:flex;align-items:center;gap:11px;font-weight:590;font-size:17px;letter-spacing:-.02em;min-height:58px;padding:12px 23px}
 .markV,.markV svg,.markV img{display:block;width:24px;height:24px}
 main{min-height:0;flex:1;padding:6px 6% 14px;overflow:auto;scrollbar-width:thin}
 .measure{max-width:678px;margin:auto}.q,.a{white-space:pre-wrap;overflow-wrap:anywhere}
 .q{max-width:90%;width:fit-content;line-height:1.66;font-size:15px;margin-left:auto;border-radius:20px 20px 7px 20px;padding:10px 16px;background:var(--ask)}
 .a{margin:20px 0 24px;${i===1?'font:17px/1.8 "Songti SC",serif':''}}
 .a img{width:100%;display:block;border-radius:15px}
 .pic{margin-top:14px;cursor:zoom-in;width:100%;border:0;border-radius:15px;display:block;background:transparent;padding:0}
 footer{padding:8px 6% 20px}
 .entry{background:var(--paper);box-shadow:0 3px 14px #0e361e0c;border:1px solid var(--edge);border-radius:21px;padding:13px 13px 11px 17px}
 .entry:focus-within{outline:1.5px solid var(--muted)}
 textarea{font:15px/1.65 -apple-system,BlinkMacSystemFont,"PingFang SC",sans-serif;color:inherit;border:0;resize:none;background:none;outline:none;width:100%;height:42px;display:block}
 .actions{display:flex;align-items:center;justify-content:space-between;font-size:12px;color:var(--muted)}
 #submit{width:32px;height:32px;border:none;background:${i===1?'#ac4d2d':i===2?'#375ed4':'currentColor'};color:inherit;cursor:pointer;border-radius:${i===1?'9px':'50%'};display:grid;place-items:center}
 #submit svg{fill:none;stroke:${i===0?'var(--paper)':'#fff'};stroke-width:2;width:19px;height:19px;stroke-linecap:round;stroke-linejoin:round}
 #submit:disabled{opacity:.42;cursor:default}
 @media(max-height:640px),(max-width:650px){body{font-size:15px}header{min-height:46px;padding:10px 16px;font-size:15px}.a{margin:15px 0 20px;font-size:15px}.q{font-size:14px}footer{padding-bottom:11px}textarea{height:34px}.entry{padding:10px 12px}}
 .websiteMain{flex:1;display:flex;min-width:0;flex-direction:column}body{flex-direction:row}
 aside{width:232px;flex:none;height:100%;background:#f7f7f7;padding:15px 12px 17px;display:flex;flex-direction:column;color:#242726;gap:3px;overflow:auto;font-size:14px}
 .dark aside{background:#1b1e1e;color:#eee}
 aside .line{display:flex;align-items:center;gap:10px;padding:8px 9px;line-height:1.4;border-radius:9px}
 aside .bar{padding:0 8px 14px}
 #toggle,#insideToggle{background:none;border:0;color:inherit;display:grid;place-items:center;width:29px;height:29px;border-radius:7px;cursor:pointer}
 aside .bar button{margin-left:auto}
 #toggle:hover,#insideToggle:hover,aside .active{background:#7a837826}
 aside .group{font-weight:480;color:var(--muted);font-size:12px;margin:17px 9px 3px}
 aside .line svg:not(.markV svg),#insideToggle svg{width:18px;height:18px;stroke:currentColor;fill:none;stroke-width:1.75;stroke-linecap:round;stroke-linejoin:round}
 .profile{margin-top:auto;display:flex;align-items:center;gap:9px;padding:16px 7px 0}
 .avatar{border-radius:100%;display:grid;place-items:center;width:28px;height:28px;background:#4d766f;color:#fff;font:600 12px -apple-system,sans-serif}
 header{font-size:16px;gap:9px;padding-inline:19px}
 header .markV{width:21px;height:21px}
 body:not(.closed) header .markV,body:not(.closed) #insideToggle,.closed aside{display:none}
 .a{line-height:1.75}
 @media(max-width:760px){body:not(.popped) aside{display:none}body:not(.popped) #insideToggle{display:grid}body:not(.popped) header .markV{display:block}.popped aside{position:absolute;z-index:2;box-shadow:4px 0 26px #18292014}}
 @media(min-width:761px){.popped #insideToggle{display:none}}
 @media(max-height:650px){.measure{max-width:560px}aside{padding-top:10px}.a{margin:11px 0 18px}}
 </style><body><aside>
 <div class="line bar">${glyph(i)}<button title="收起网站导航" aria-label="收起网站导航" id="toggle">${icon('expand')}</button></div>
 <div class="line">${icon('note')} 新对话</div>
 <div class="line">${icon('search')} 搜索聊天</div>
 <div class="group">最近</div>
 <div class="line active">${titles[i]}</div>
 ${[['书店的名字','旧照片怎么整理','旅行清单'],['给外婆的生日信','展览开场白','海边的下午'],['阅读用的木桌','书架采购清单','整理旧书']][i].map(n=>'<div class="line">'+n+'</div>').join('')}
 <div class="profile"><span class="avatar">A</span> 示例账号</div>
 </aside><div class="websiteMain">
 <header><button id="insideToggle" title="展开网站导航" aria-label="展开网站导航">${icon('expand')}</button>${glyph(i)} ${names[i]}</header>
 <main><div class="measure" id="scroll"></div></main>
 <footer><div class="entry measure"><textarea aria-label="${names[i]} 草稿" spellcheck="false" autocomplete="off" placeholder="写给 ${names[i]}"></textarea><div class="actions"><span>模拟网页</span><button id="submit" aria-label="模拟提交"></button></div></div></footer>
 </div><script>
 document.querySelector('#toggle').onclick=()=>{document.body.classList.add('closed');document.body.classList.remove('popped')}
 document.querySelector('#insideToggle').onclick=()=>{document.body.classList.remove('closed');document.body.classList.toggle('popped',innerWidth<=760)}
 matchMedia('(max-width:760px)').addEventListener('change',()=>document.body.classList.remove('popped'))
 const box=document.querySelector('textarea'),btn=document.querySelector('#submit'),scrollbox=document.querySelector('main')
 const inform=(event)=>parent.postMessage(event,'*')
 let active=false
 function sync(){
 btn.disabled=!active&&!box.value.trim()
 btn.title=active?'停止模拟生成':'仅在样机提交'
 btn.setAttribute('aria-label',btn.title)
 btn.innerHTML=active?'${icon('stop')}':'${icon('up')}'
 }
 function submit(){
 if(active)inform({action:'stop'})
 else if(box.value.trim()){inform({action:'submit',body:box.value});box.value='';sync()}
 box.focus()
 }
 box.oninput=sync;box.onfocus=()=>inform({action:'focus'});btn.onclick=submit
 document.addEventListener('keydown',e=>{
  if(e.isComposing)return
  if(e.target===box&&e.key==='Enter'&&!e.shiftKey){e.preventDefault();if(!active)submit();return}
  const mod=e.metaKey||e.ctrlKey
  if((mod&&['0','1','2','3',','].includes(e.key))||(mod&&e.shiftKey&&e.key.toLowerCase()==='k')||e.key==='Escape'){
   e.preventDefault();inform({action:'key',key:e.key})
  }
 })
 function addRow(q,a,pic){
  for(const [role,s] of [['q',q],['a',a]]){
    const el=document.createElement('div');el.className=role;el.textContent=s
    if(role==='a'&&pic){
      const b=document.createElement('button');b.className='pic';b.innerHTML='${i===0?$('#sea').innerHTML:''}';b.onclick=()=>inform({action:'art'});el.append(b)
    }
    document.getElementById('scroll').append(el)
  }
 }
 addEventListener('message',e=>{
   if(e.source!==parent)return
   const d=e.data
   if(typeof d.theme==='boolean')document.body.classList.toggle('dark',d.theme)
   if(d.focus&&navigator.userActivation?.isActive)box.focus({preventScroll:true})
   if(d.reset){document.querySelectorAll('aside .line:not(.bar),aside .group').forEach(n=>n.remove());box.value='';active=false;document.getElementById('scroll').replaceChildren();sync()}
   if(d.msg){
     if(d.create)addRow(d.msg.q,d.msg.a,false)
     else document.getElementById('scroll').lastElementChild.textContent=d.msg.a
     active=d.running;sync();scrollbox.scrollTop=scrollbox.scrollHeight
   }
 })
 for(const t of ${JSON.stringify(web[i])})addRow(t.q,t.a,t.pic)
 box.value=${JSON.stringify(drafts[i])};sync()
 <\/script></body></html>`
}


const frames=names.map((n,i)=>{
 const root=document.createElement('section');root.className='pane';root.id='browser'+i
 root.innerHTML=`<div class="caps"></div><div class="page"><iframe title="${n} · 网页示例" sandbox="allow-scripts"></iframe></div>`
 const f=root.querySelector('iframe')
 views.append(root)
 f.onload=()=>post(i,{theme:displayDark})
 f.srcdoc=page(i)
 return f
})
function post(i,d){frames[i].contentWindow?.postMessage(d,'*')}
window.addEventListener('message',e=>{
 const i=frames.findIndex(f=>f.contentWindow===e.source)
 if(i<0||frames[i].closest('section').hidden||views.hidden||sheet.open||!e.data)return
 const {action,body,key}=e.data
 if(action==='submit'&&typeof body==='string'&&body.trim()&&!busy[i]){
   drafts[i]=body;send(i)
 }else if(action==='stop'&&busy[i])finish(i,true)
 else if(action==='focus'){lastFocus=i;dismiss()}
 else if(action==='art')run('art')
 else if(action==='key'){
  if(key==='Escape'){if(quick!==-1)dismiss();else if(side)run('exitpeek');else if(partner!==null)run('split')}
  else if(key===',')run('settings')
  else if(key.toLowerCase()==='k')lookupNow()
  else if(['0','1','2','3'].includes(key))run(key==='0'?'library':'service-'+(+key-1))
 }
})
function saveView(){all('[data-y]').forEach(n=>pos[n.dataset.y]=n.scrollTop)}
function draftFocus(i=current){if(!views.hidden&&!frames[i].closest('section').hidden){frames[i].focus({preventScroll:true});post(i,{focus:true})}}
function updateWeb(i){
 const item=web[i].at(-1)
 post(i,{msg:{q:item.q,a:item.a},create:item.a==='正在模拟生成…',running:!!busy[i]})
 chrome()
 if(quick===i){dismiss();showQuick(i)}
}
function dismiss(){
 if(quick>=0)$(`[data-do="status-${quick}"]`)?.setAttribute('aria-expanded','false')
 quick=-1;panel.replaceChildren();panel.hidden=true
}
function showQuick(i){
 if(quick===i)return dismiss()
 dismiss()
 const trigger=$(`[data-do="status-${i}"]`)
 if(!trigger)return
 quick=i
 trigger.setAttribute('aria-expanded','true')
 const disabled=globalStop||fault[i]||!identity&&i===2||con[live[i]]?.gone
 const canPause=states[i]&&!disabled
 const action=fault[i]?act('repair-'+i,'模拟恢复写入','change','popact'):canPause?act('pause-'+i,paused[i]?'恢复本机记录':'暂停本机记录',paused[i]?'play':'pause','popact'):''
 const text=fault[i]?'上轮写入失败，已暂停。':globalStop?'全局暂停，期间的消息不会补录。':paused[i]?'已暂停记录，官网历史不受影响。':committed[i]
 panel.hidden=false
 panel.innerHTML=`<div class="line">${glyph(i)}<div><b>${names[i]}</b><div class="sub">个人 · ${people[i]}</div></div>${spacer}${ic('dismiss','cross','收起')}</div><div class="outcome"><div class="sub">${text}</div></div><button data-do="scope-${i}" class="act popact">${icon('disk')}本机记录${spacer}<span class="teal">${scopeNames[states[i]]}</span>${icon('next')}</button>${action}${globalStop?act('settings','查看全局暂停…','pause','popact'):''}`
 const l=trigger.getBoundingClientRect(),w=$('.window').getBoundingClientRect()
 panel.style.left=Math.min(w.width-panel.offsetWidth-8,Math.max(8,l.left+l.width/2-w.left-panel.offsetWidth/2))+'px'
 panel.style.top=(l.bottom-w.top+6)+'px'
}
window.addEventListener('resize',dismiss)
window.addEventListener('blur',()=>{if(document.activeElement?.tagName==='IFRAME')dismiss()})
function settings(){
 popup('本机记录',` <div class="block">${order.map(i=>`<button data-do="scope-${i}" class="settingLine">${glyph(i)}<div><b>${names[i]}</b><div class="sub">个人 · ${people[i]}</div></div>${spacer}<div class="${states[i]?'teal':'faint'}">${scopeNames[states[i]]}${!running(i)?'<div class="sub">'+policy(i)+'</div>':''}</div>${icon('next')}</button>`).join('')}</div><p class="small micro">只影响之后的问答。官网历史由各服务管理。</p>`,act('pauseAll',globalStop?'解除全局暂停':'暂停全部记录',globalStop?'play':'pause','teal')+spacer+act('close','完成','','fill'))
 sheet.classList.add('config')
}
function simulate(){
 popup('演示异常',`<div class="dialogrow"><div class="flex"><b>下次写入失败</b><p class="sub">仅影响下一次本应保存的模拟提交。</p></div>${act('fail',failNext?'取消模拟':'模拟一次',null,'secondary')}</div>
 <div class="dialogrow">${glyph(2)}<div class="flex"><b>DeepSeek 身份变化</b><p class="sub">暂停本站记录。恢复后需重新确认。</p></div>${act('identity',identity?'模拟变化':'恢复身份',null,'secondary')}</div>`,done)
}
function editScope(i){
 const fromList=sheet.open&&sheet.classList.contains('config')
 if(con[live[i]]?.gone)return popup('会话在本机废纸篓中','<p>先恢复记录，再选择保存范围。期间的消息不会补录。</p>',cancel+act('bin','废纸篓','','fill'))
 if(i===2&&!identity)return popup('身份待确认','<p>暂时无法确认 DeepSeek 当前账号，已暂停保存。</p>',cancel+act('identity','恢复示例身份','','fill'))
 const init=states[i]
 popup(names[i]+' · '+people[i],`<div class="block">${[3,1,2,0].map(v=>`<label class="choice"><input name="scope" type="radio" value="${v}" ${v===init?'checked':''}><div><b>${scopeNames[v]}</b><span class="sub">${scopeInfo[v]}</span></div></label>`).join('')}</div>
 <p class="small micro">${'仅影响此账号。已存记录不变，进行中的回答只保留已写入的部分。'+(!running(i)?' 仍需单独恢复记录。':'')}</p>`,act(fromList?'settings':'close','取消')+act('apply-'+i,'确认','','fill'))
 sheet.classList.add('config')
 $('#dt').insertAdjacentHTML('afterbegin',glyph(i))
}
function pause(i){
 if(paused[i]){paused[i]=false;committed[i]='从下一轮恢复，不补录'}
 else if(states[i]&&running(i)){paused[i]=true;interrupt(i)}
 draw()
}

const liveSize=web.map(a=>a.length)
const offlineReply=['周六，来海边翻一页。','给外婆留一张邀请函。周六，来坐在老地方吧。','先留出门口和窗边的空间，试营业当天再观察大家喜欢坐在哪里。']
function send(i){
 if(!drafts[i].trim()||busy[i])return
 saveView()
 const q=drafts[i],a=web[i].length>liveSize[i]?['周六，海边见。','把第一张邀请函夹进她最爱的那本书里。','让朋友们试坐长桌，再决定添几把椅子。'][i]:offlineReply[i],policyNow=running(i)?states[i]:0,failed=failNext&&policyNow!==0
 if(failed){failNext=false;fault[i]=true}
 const m={q,a:'正在模拟生成…'};web[i].push(m);drafts[i]='';carets[i]=[0,0];candidates[i]=null
 let row=null,doc=dataOf(live[i])
 if(!doc&&policyNow&&!failed){
   live[i]=add(i,'新对话 · '+names[i],'今天',[]);doc=dataOf(live[i])
 }
 if(doc&&policyNow&&!failed){
   row={id:++seq,q,a:'',fresh:true,state:policyNow===3?'pending':'q',star:false}
   doc.turns.push(row);doc.latest=seq
 }
 committed[i]=failed?'写入失败 · 本轮未保留':!policyNow?'本轮不保存':'提问已保存 · 回答生成中'
 const job={m,row,scope:policyNow,failed,answer:a}
 busy[i]=job
 job.delay=setTimeout(()=>{
   if(busy[i]!==job)return
   m.a=a.slice(0,Math.ceil(a.length/2))
   if(row&&job.scope===3){row.a=m.a;row.state='part';committed[i]='已保存部分回答 · 生成中'}
   updateWeb(i,true)
 },1050)
 job.end=setTimeout(()=>finish(i,false),3800)
 updateWeb(i,true);draftFocus(i);if(side)refreshLocal()
}
function finish(i,stopped){
 const j=busy[i];if(!j)return
 clearTimeout(j.delay);clearTimeout(j.end)
 busy[i]=null
 j.m.a=stopped?(j.m.a==='正在模拟生成…'?'生成已停止':j.m.a+'…'):j.answer
 if(j.row&&j.scope===3){
    if(!stopped){j.row.a=j.answer;j.row.state='ok'}
    committed[i]=stopped?(j.row.a?'已停止 · 只存到部分回答':'已停止 · 只存到提问'):'上一轮问答文字已保存'
 }else if(j.row&&j.scope===2&&!stopped){
    candidates[i]={row:j.row,answer:j.answer};committed[i]='只存了提问'
 }else if(j.interrupted){committed[i]='已停止记录，先前保存的部分保留'}else if(!j.failed)committed[i]=j.scope?'上一轮只存了提问':'本轮不保存'
 if(mode!=='web'||(current!==i&&partner!==i)||side&&small())unread.add(i)
 updateWeb(i,true)
 if(mode==='library'||side)refreshLocal()
 if(mode==='story'&&j.row&&timeline.includes(j.row.id))draw()
}
function interrupt(i){
 candidates[i]=null
 const j=busy[i]
 if(j){j.row=null;j.scope=0;j.interrupted=committed[i]}
}


function hitlist(){
 const matches=[],term=query.trim()
 for(const t of valid().sort((a,b)=>entryDate(b.turns.at(-1))-entryDate(a.turns.at(-1)))){
  if(filterSite!==-1&&filterSite!==t.site)continue
  if(!term&&!fav&&role===0){matches.push({t,k:t.turns.at(-1),text:t.turns.at(-1)?.q});continue}
  for(const k of [...t.turns].reverse()){
   if(fav&&!k.star)continue
   const text=[role!==2&&k.q,role!==1&&k.a].find(s=>s&&s.includes(term))
   if(text)matches.push({t,k,text})
  }
 }
 return matches
}
function results(){
 const list=hitlist(),single=Boolean(query.trim()||fav||role!==0)
 const title=single?list.length+' 条命中':list.length+' 段对话'
 return `<div class="kicker line">${title}${spacer}${leg('clear','','清除筛选','teal')}</div>`+(list.length?list.map(({t,k,text})=>{
 const index=t.turns.indexOf(k),active=!side&&t.id===thread&&(!single||k.id===selected)
 const pos=Math.max(text.indexOf(query.trim())-17,0),excerpt=text.slice(pos,pos+110)
 return `<button class="hit ${active?'active':''}" data-do="hit-${k.id}" ${press(active)}><div class="crop">${esc(t.title)}</div><div class="excerpt">${pos?'…':''}${rich(excerpt)}</div>
 <div class="meta">${glyph(t.site)}${names[t.site]} · ${single?'第 '+(index+1)+' 轮':t.turns.length+' 轮'}${(single?k.star:t.turns.some(v=>v.star))?icon('pin','gold'):''}${spacer}${displayDate(t)}</div></button>`
 }).join(''):empty('没有匹配的本机记录','换个词，或调整筛选条件。',act('clear','查看全部记录','','teal')))
}
function selectEl(label,field,options,cur){
 return `<select aria-label="${label}" id="${field}">${options.map(([v,t])=>`<option value="${v}" ${String(v)===String(cur)?'selected':''}>${t}</option>`).join('')}</select>`
}
function listbox(){
 return `<div class="tools"><label class="search">${icon('search')}<input type="search" id="query" aria-label="搜索本机原文" placeholder="搜索已存的原话" value="${esc(query)}" autocomplete="off" spellcheck="false"></label>
 <div class="filters">${selectEl('站点筛选','bySite',[[-1,'全部站点'],...names.map((n,i)=>[i,n])],filterSite)}${selectEl('搜索范围','byRole',[[0,'全部原文'],[1,'我的提问'],[2,'助手回答']],role)}
 <button class="filterstar" aria-label="只看精选" title="只看精选" data-do="stars" ${press(fav)}>${icon('pin',fav?'goldfill':'')}</button></div></div>
 <div class="run hits" data-y="hits">${results()}</div>`
}
function recordHtml(t){
 if(!t)return empty('选择一段记录','在本机查阅对话，随时返回网页。')
 return `<div class="recordpad"><h1>${esc(t.title)}</h1><div class="meta">${glyph(t.site)}${names[t.site]} · ${people[t.site]}　／　${t.date}　·　${t.turns.length} 轮</div>
 ${t.turns.map((k,i)=>{
 const picked=timeline.includes(k.id)
 return `<article class="record ${selected===k.id?'focus':''}" id="turn${k.id}">
 <div class="meta turn">第 ${i+1} 轮　·　我</div><h3>${role===2?esc(k.q):rich(k.q)}</h3>
 ${k.a?`<div class="meta">回答${k.state==='part'?'<span class="gold">· 只存到部分回答</span>':''}</div><p>${role===1?esc(k.a):rich(k.a)}</p>`:`<div class="line emptyline">${icon(k.state==='pending'?'timer':'off')}${k.state==='pending'?'还未确认回答':'当时只保存了提问'}</div>`}
 ${k.id===1?'<div class="meta">图片未存到本机</div>':''}
 <div class="actions">${k.a&&k.state==='ok'?ic('star-'+k.id,'pin',k.star?'取消精选':'精选',k.star?'gold pinned':''):''}${ic('collect-'+k.id,picked?'check':'plus',picked?'已在回顾，点开查看':'加入回顾',picked?'teal':'')}</div>
 </article>`}).join('')}</div>`
}
function reader(){
 const c=dataOf(thread)
 return `<div class="reading">
 ${!side?`<div class="head">${thin()?leg('backlist','back','列表'):fromStory?leg('story','back','回顾'):`<span class="meta extra">${icon('lock')}仅本机</span>`}${spacer}${c?ic('origin','open','打开 '+names[c.site]+' 原会话','teal')+ic('export','exit','导出本次会话')+ic('trash','trash','移至本机废纸篓'):''}</div>`:''}
 <div class="run flex" tabindex="0" aria-label="已保存的原文" data-y="${detailKey()}">${recordHtml(c)}</div></div>`
}
function lookup(){
 const c=dataOf(thread)
 const source=reading&&c?`<span class="line smallSvg peeksource">${glyph(c.site)} ${names[c.site]} · 第 ${c.turns.findIndex(k=>k.id===selected)+1} 轮</span>`:''

 return `<aside class="docket"><div class="head">${reading?leg('backlist','back','结果'):'<strong>搜本机</strong>'}${spacer}${source}${spacer}${reading?ic('library','book','在本机记录中查看','teal'):leg('library','book','在记录中查看','teal')}${ic('exitpeek','cross','回到草稿 Esc')}</div>
 ${reading?reader():listbox()}<div class="base">${icon('lock')}仅本机查看，未带入网页${spacer}${leg('exitpeek','back','回到 '+names[current],'teal')}</div></aside>`
}
function library(){
 return (thin()&&reading?'':`<aside class="sidelist"><div class="head"><strong>本机记录</strong>${spacer}${ic('bin','trash','本机废纸篓')}${ic('allExport','exit','导出全部可见会话')}</div>${listbox()}</aside>`)+(!thin()||reading?reader():'')
}
function story(){
 if(!valid().length)return '<div class="flex">'+empty('还没有可回顾的原话','先在一个已授权站点模拟提交，再到「记录」选入一轮。')+'</div>'
 const items=timeline.map(id=>getTurn(id)).filter(Boolean).sort((a,b)=>entryDate(a)-entryDate(b))
 return `<div class="desk"><div class="head"><span class="headword sub">仅本机</span>${spacer}<div class="switch"><button data-do="both" ${press(!onlyMine)}>问答</button><button data-do="mine" ${press(onlyMine)}>只看我说的</button></div>${spacer}${act('addRecord','加原话','plus','teal smallSvg')}</div>
 <div class="run flex" data-y="story" tabindex="0"><div class="sheet">

 <h1>海边的周末书店</h1>
 <div class="meta">${items.length} 处原话 · ${new Set(items.map(k=>parent(k.id).site)).size} 个站点</div>
 ${items.map(k=>{
  const t=parent(k.id),date=k.fresh?'今天':t.date
  return `<div class="chapter"><div class="moment">${date}</div><div class="tree entry">
  <div class="line meta">${glyph(t.site)}${names[t.site]} · 第 ${t.turns.indexOf(k)+1} 轮${spacer}${ic('originText-'+k.id,'open','查看原文','teal')}${ic('remove-'+k.id,'cross','从回顾移除第 '+k.id+' 条引用')}</div>
  <p>${esc(k.q)}</p>
  ${onlyMine?'':k.a?`<p class="reply">${esc(k.a)}${k.state==='part'?'（仅保留片段）':''}</p>`:'<p class="small gold">当时未保存回答</p>'}
  </div></div>`
 }).join('')}
 <div class="chapter finish"><div class="moment">后来</div><div class="tree">
 <div class="line gold">${icon('note')}我的后记${spacer}${leg('note','note','编辑','teal')}</div>
 <p class="journal">${esc(personalNote||'可以在这里写下你的决定。')}</p>
 </div></div>
 </div></div></div>`
}
function entryDate(k){if(k.fresh)return 2000+k.id/1000;let [m,d]=parent(k.id).date.match(/\d+/g)||[12,29];return m*100+Number(d)+k.id/1000}


function draw(jump=false){
 saveView()
 dismiss();chrome()
 paper.hidden=mode==='web'&&!side
 paper.innerHTML=mode==='web'?(side?lookup():''):mode==='library'?library():story()
 all('[data-y]').forEach(n=>{n.scrollTop=pos[n.dataset.y]||0})
 const q=$('#query')
 if(q){
   q.oninput=()=>{query=q.value;redolist()}
   q.onkeydown=ev=>{if(!ev.isComposing&&ev.key==='Enter')$('.hit')?.click()}
   $('#bySite').onchange=e=>{filterSite=+e.target.value;redolist()}
   $('#byRole').onchange=e=>{role=+e.target.value;redolist()}
 }
 if(jump)toTurn()
}
function redolist(){
 const hits=$('.hits')
 if(hits){hits.innerHTML=results();hits.scrollTop=0}
 if(mode==='library'&&!thin()){
  const item=hitlist()[0]
  thread=item?.t.id??-1;selected=item?.k.id??-1
  $('.reading').outerHTML=reader()
  hits.innerHTML=results()
  toTurn()
 }
}
function toTurn(){
 const el=$('#turn'+selected)
 if(el&&el.previousElementSibling?.classList.contains('record')){
   const box=el.closest('.run')
   box.scrollTop+=el.getBoundingClientRect().top-box.getBoundingClientRect().top-15
 }else if($('.recordpad'))$('.recordpad').parentNode.scrollTop=0
}
function refreshLocal(){
 const l=$('.hits')
 if(l){const y=l.scrollTop;l.innerHTML=results();l.scrollTop=y}
 const r=$('.recordpad')
 if(r&&dataOf(thread)){const outer=r.parentNode,y=outer.scrollTop;r.outerHTML=recordHtml(dataOf(thread));outer.scrollTop=y}
}
function lookupNow(){
 if(mode==='library'){if(thin()){reading=false;draw()}}
 else{mode='web';partner=null;webMenu=-1;side=true;reading=false;draw()}
 $('#query')?.focus();$('#query')?.select()
}
function pick(id){
 const t=parent(id);if(!t)return
 thread=t.id;selected=id;reading=true;draw(true)
 $('.reading .run')?.focus({preventScroll:true})
}
function resetFilters(){query='';fav=false;role=0;filterSite=-1}
function toSite(i){
 current=i;unread.delete(i);mode='web';partner=null;webMenu=-1;lastFocus=i
 if(small())side=false
 draw();if(!side||reading)draftFocus(i)
}
sheet.addEventListener("close",()=>{if(!sheet.open)sheet.replaceChildren()})
const close=()=>{if(sheet.open)sheet.close();sheet.replaceChildren()}
const done=leg('close','','关闭','teal')
function popup(title,body,foot='',cls=''){
 sheet.className=cls
 sheet.innerHTML=`<div class="head"><strong id="dt">${esc(title)}</strong>${spacer}${ic('close','cross','关闭面板')}</div><div class="popbody">${body}</div>${foot?`<div class="base">${foot}</div>`:''}`
 dismiss();if(!sheet.open)sheet.showModal()
 sheet.querySelector('.popbody').scrollTop=0
 sheet.querySelector('[data-do="close"]').focus({preventScroll:true})
}
const cancel=act('close','取消')
function explain(){
 popup('Inkmole · 体验指引',`<p>三个模拟网页共用一个本机资料库。为了直接体验日常场景，示例里有已授权的站点。</p>
 <div class="dialogrow"><div class="flex"><b>边写边找</b><p class="sub">在 ChatGPT 保留半句草稿，搜索“周六”。打开一段往事，按 Esc 回来。</p></div>${act('demoSearch','试一试','search','teal')}</div>
 <div class="dialogrow"><div class="flex"><b>两站同时用</b><p class="sub">分别试写。模拟提交后，切换服务也能回来看结果。</p></div>${act('demoSplit','并排','split','teal')}</div>
 <div class="dialogrow"><div class="flex"><b>晚些时候再回顾</b><p class="sub">在原文下加入一轮，看看只读自己的话能否想起当初的理由。</p></div>${act('story','回顾','clock','teal')}</div>
 <div class="dialogrow"><div class="flex"><b>体验第一次使用</b><p class="sub">从不保存开始，选择一站授权。也可以点击窗口外的「演示异常」检查故障。</p></div>${act('first','初次体验','play','teal')}</div>
 <div class="tipbox">⌘1–3 切站 · ⌘0 本机记录 · ⇧⌘K 搜本机<br>演示使用内存和预写回复。请勿输入私人资料。只有明确下载的文件会留下。</div>`)
}
function exportSheet(target){
 exportTarget=target;exportRole=0;format='md'
 popup('导出本机文字',`<div class="field">导出对象${selectEl('导出对象','targetE',[...(dataOf(thread)?[['current','当前会话']]:[]),...names.map((n,i)=>['site'+i,n+' 的全部会话']),['all','当前个人空间的全部会话']],target)}</div>
 <div class="field">包含内容${selectEl('包含内容','whoE',[[0,'仅我的消息'],[1,'仅助手回复'],[2,'已保存的问答']],0)}</div>
 <div class="field">文件格式${selectEl('文件格式','formatE',[['md','Markdown'],['jsonl','JSONL']],'md')}</div>
 <p class="meta" id="countE"></p><pre class="plain" id="sampleE" tabindex="0" aria-label="导出全文"></pre><p class="sub">预览为文件全文。仅含选定角色的消息，排除标题、网址、图片、后记和废纸篓。明文文件可被其他人读到，无法用它恢复应用。</p>`,cancel+act('download','下载示例文件','exit','fill'),'wide')
 for(const id of ['targetE','whoE','formatE'])$('#'+id).onchange=previewExport
 previewExport()
}
function safeMd(t){return t.split('\n').map(line=>'    '+line.replace(/\r/g,'')).join('\n')}
function previewExport(){
 exportTarget=$('#targetE').value;exportRole=+$('#whoE').value;format=$('#formatE').value
 const lines=[];let count=0,serial=0
 for(const t of valid()){
  if(exportTarget==='current'?thread!==t.id:exportTarget!=='all'&&exportTarget!=='site'+t.site)continue
  const rows=[]
  for(const [n,k] of t.turns.entries()){
   if(exportRole!==1)rows.push([n+1,'我',k.q,'已保存'])
   if(exportRole!==0&&k.a)rows.push([n+1,'助手',k.a,k.state==='part'?'部分回答':'已保存'])
  }
  if(!rows.length)continue
  serial++
  for(const [turn,speaker,text,state] of rows){
   count++
   lines.push(format==='jsonl'?JSON.stringify({site:names[t.site],conversation:serial,turn,speaker,state,text}):`## ${names[t.site]} · 会话 ${serial} · 第 ${turn} 轮 · ${speaker} · ${state}\n\n${safeMd(text)}\n`)
  }
 }
 const file=lines.join('\n')
 $('#countE').textContent=`个人空间　·　${serial} 段会话　·　${count} 条消息　·　Inkmole.${format}`
 $('#sampleE').textContent=file||'这个范围内没有已保存的消息。'
 $('#sampleE').scrollTop=0
 $('[data-do="download"]').disabled=!count
 return file
}


function addItems(){
 if(valid().every(t=>t.turns.every(k=>timeline.includes(k.id))))return popup('没有其他原话','本机可见的所有原话都已加入回顾。',done)
 popup('加入「海边的周末书店」','<p class="para">选择保留在个人空间中的一轮原话。原文更新后，回顾里的引用一并更新。</p>'+valid().flatMap(t=>t.turns.map((k,n)=>!timeline.includes(k.id)?`<button class="hit" data-do="collect-${k.id}"><div class="meta">${glyph(t.site)} ${names[t.site]} · 第 ${n+1} 轮</div><div class="excerpt">${esc(k.q)}</div></button>`:'')).join('')||'全部已选',done)
}
function bin(){
 const gone=con.filter(t=>t.gone)
 popup('本机废纸篓',gone.length?'<p class="sub">仅在本次体验中保留。恢复后，与该会话关联的引用可重新查看。</p>'+gone.map(t=>`<div class="dialogrow">${glyph(t.site)}<b class="flex">${esc(t.title)}</b>${act('restore-'+t.id,'恢复','','teal')}</div>`).join(''):empty('废纸篓是空的','移到这里的会话可以恢复。'),done)
}
function run(code){
 if(!code.startsWith('status-'))dismiss()
 const [op,v]=code.split('-'),i=Number(v)
 switch(op){
 case 'status':showQuick(i);break
 case 'horizontal':case 'vertical':horizontal=op==='horizontal';chrome();break
 case 'edge':boundary=!boundary;chrome();break
 case 'simulate':simulate();break
 case 'pause':pause(i);break
 case 'repair':fault[i]=false;paused[i]=true;committed[i]='本轮未写入，当前已暂停';draw();break
 case 'pauseAll':{
  if(!globalStop){
    globalStop=true;states.forEach((_,j)=>interrupt(j));close();draw();notice('已暂停全部本机记录')
  }else{
    const list=names.filter((_,k)=>states[k]&&!paused[k]&&!fault[k]&&!(k===2&&!identity))
    popup('解除全局暂停？','<p>'+(list.length?'恢复 '+list.join('、')+' 的记录。':'当前没有已启用的站点。')+'单独暂停的账号保持暂停，期间的消息不会补录。</p>',cancel+act('resumeAll','确认恢复','','fill'))
  }break}
 case 'resumeAll':globalStop=false;close();draw();break
 case 'tile':case 'plain':case 'group':finishStyle=op;chrome();break
 case 'theme':displayDark=!displayDark;chrome();break
 case 'reset':location.reload();break
 case 'intro':explain();break
 case 'first':
  close();busy.forEach((x,n)=>{if(x)finish(n,true);states[n]=0;committed[n]='尚未开启保存';candidates[n]=null})
  con.forEach(c=>c.gone=true);con=[];timeline=[];personalNote='';identity=true;failNext=false;side=false;reading=false;thread=-1;resetFilters()
  titles.fill('新对话');web.forEach((a,n)=>{a.length=0;drafts[n]='';live[n]=-1;carets[n]=[0,0]})
  unread.clear();globalStop=false;paused.fill(false);fault.fill(false);frames.forEach((_,i)=>post(i,{reset:true}));toSite(0)
  popup('在这台 Mac 上保留对话？','<p>你可以先浏览，或为 ChatGPT 选择保存范围。只有之后提交并能确认来源的文字才会进入个人空间。</p><p class="para">这是离线演示，网站和身份验证均为模拟。本页刷新后恢复起始样例。</p>',act('close','先浏览')+act('scope-0','选择保存范围','','fill'));break
 case 'close':close();break
 case 'service':fromStory=false;toSite(i);break
 case 'toWeb':side=false;fromStory=false;toSite(current);break
 case 'webside':webMenu=webMenu===i?-1:i;draw();break
 case 'settings':settings();break
 case 'demoSearch':close();query='周六';filterSite=-1;role=0;fav=false;current=0;mode='web';lookupNow();break
 case 'search':if(side)run('exitpeek');else lookupNow();break
 case 'exitpeek':side=false;reading=false;draw();draftFocus();break
 case 'demoSplit':close();mode='web';current=0;partner=null;run('split');break
 case 'split':
  if(partner!==null){if(lastFocus===partner)current=partner;partner=null;draw();draftFocus();break}
  popup('选择并排的网页',`<p class="para">左侧保留 ${names[current]}。两边各自输入，互不共享内容。</p>`+names.map((n,k)=>k!==current?`<button class="hit" data-do="pair-${k}"><div class="line">${glyph(k)}<b>${n}</b>${spacer}<span class="sub">${policy(k)}</span>${icon('next')}</div><div class="excerpt">${titles[k]}</div></button>`:'').join(''),cancel);break
 case 'pair':close();partner=i;side=false;webMenu=-1;lastFocus=current;unread.delete(i);draw();break
 case 'art':popup('明信片 · 仅网页示例','<div class="largeimg">'+$('#sea').innerHTML+'</div>',done,'previewpic');break
 case 'fail':failNext=!failNext;close();notice(failNext?'下次写入将模拟失败':'已取消模拟');break
 case 'identity':identity=!identity;interrupt(2);states[2]=0;paused[2]=false;fault[2]=false;committed[2]='已暂停保存';close();draw();notice(identity?'已恢复示例身份，保存仍关闭':'身份变化，已暂停 DeepSeek 保存');break
 case 'scope':editScope(i);break
 case 'apply':{
  const option=+sheet.querySelector('input:checked').value
  if(states[i]!==option){
   interrupt(i);states[i]=option;if(!option){paused[i]=false;fault[i]=false}
   committed[i]=busy[i]?'已暂停当前轮记录，已有部分保留':option?'新范围从下次提交生效':'新对话不保存 · 已存记录保留'
  }
  close();draw();notice(names[i]+' · '+scopeNames[option]);break}
 case 'send':send(i);break
 case 'stop':finish(i,true);break
 case 'keep':if(candidates[i])popup('保留这条回答？',`<div class="meta">${names[i]} · 本机精选</div><p class="para">${esc(candidates[i].row.q)}</p><p>${esc(candidates[i].answer)}</p>`,cancel+act('confirmKeep-'+i,'保留到精选','','fill'));break
 case 'confirmKeep':{
   const x=candidates[i];close();if(!x||!getTurn(x.row.id))return
   Object.assign(x.row,{a:x.answer,state:'ok',star:true});candidates[i]=null;committed[i]='已保留到精选';draw();break}
 case 'library':{
  const peek=side&&reading
  if(!peek&&(!dataOf(thread)||side&&query.trim())){const first=hitlist()[0];thread=first?.t.id??-1;selected=first?.k.id??-1}
  fromStory=false;mode='library';side=false;reading=peek;partner=null;webMenu=-1;draw(peek);break}
 case 'hit':fromStory=false;pick(i);break
 case 'stars':fav=!fav;draw();redolist();break
 case 'clear':resetFilters();draw();redolist();$('#query')?.focus();break
 case 'backlist':reading=false;draw();$('#query')?.focus();break
 case 'star':{const k=getTurn(i);if(!k?.a||k.state!=='ok')break;k.star=!k.star;draw();if(fav&&!k.star&&!side)redolist();notice(k.star?'已标为精选':'已取消精选，回答仍保留');break}
 case 'story':close();mode='story';side=false;reading=false;partner=null;fromStory=false;draw();break
 case 'originText':resetFilters();fromStory=true;mode='library';pick(i);break
 case 'mine':onlyMine=true;draw();break
 case 'both':onlyMine=false;draw();break
 case 'addRecord':addItems();break
 case 'collect':
  if(timeline.includes(i)){run('story');break}
  if(getTurn(i)){close();timeline.push(i);pos.story=0;draw();notice('已加入回顾「海边的周末书店」')}break
 case 'remove':timeline=timeline.filter(id=>id!==i);draw();notice('已从回顾移除，本机原文仍保留');break
 case 'note':popup('我的后记','<textarea id="memo" class="dialogtext" aria-label="我的后记" placeholder="后来，你怎么决定的？"></textarea><p class="para">这是你自己的记录，独立于聊天原文。刷新即还原。</p>',cancel+act('saveNote','完成','','fill'));$('#memo').value=personalNote;$('#memo').focus();break
 case 'saveNote':personalNote=$('#memo').value;close();draw();break
 case 'origin':{
   const t=dataOf(thread)
   if(!t)break
   if(t.site===2&&!identity){popup('暂时无法回原站','需要重新确认官网身份。本地内容仍然可读。',done);break}
   const same=live[t.site]===thread
   popup('回到 '+names[t.site]+'？',`<p>${esc(t.title)}</p><p class="para">${same?'这段对话还开着。确认后切回对应的模拟网页，不会发送旧话。':'当前官网正在显示另一段对话。真实跳转可能丢失未发送的草稿。这个样机没有连接官网，只演示跳转前的确认。'}</p>`,act('close','留在记录')+(same?act('goSite-'+t.site,'回到网页','','fill'):''));break}
 case 'goSite':close();run('toWebSite-'+i);break
 case 'toWebSite':side=false;toSite(i);break
 case 'bin':bin();break
 case 'trash':{
  const t=dataOf(thread)
  if(!t)break
  if(busy[t.site]&&live[t.site]===thread){notice('本轮回答仍在生成，请完成后再操作');break}
  popup('移到本机废纸篓？',`<p>${esc(t.title)}</p><p class="para">这段对话会从搜索、精选、回顾和导出中移除。官网不受影响，可以从废纸篓恢复。</p>`,cancel+act('confirmTrash-'+thread,'移到废纸篓','trash','red'));break}
 case 'confirmTrash':{
   const t=dataOf(i);close();if(!t)break
   t.gone=true
   if(live[t.site]===i){interrupt(t.site);states[t.site]=0;paused[t.site]=false;fault[t.site]=false;committed[t.site]='已暂停保存 · 本机会话在废纸篓中'}
   thread=-1;selected=-1;reading=false;draw();redolist();notice('已移到本机废纸篓，可从记录页恢复');break}
 case 'restore':con[i].gone=false;close();resetFilters();draw();redolist();notice('已恢复本机记录，保存策略不变');break
 case 'export':exportSheet('current');break
 case 'allExport':exportSheet('all');break
 case 'download':{
   const text=previewExport();if(!text)break
   const a=document.createElement('a'),u=URL.createObjectURL(new Blob([text],{type:'text/plain;charset=utf-8'}));a.href=u;a.download='Inkmole.'+format;a.click();setTimeout(()=>URL.revokeObjectURL(u),5000);close();notice('已请求下载，请在浏览器中确认');break}
 }
}
document.addEventListener('click',e=>{const b=e.target.closest('[data-do]');if(b)run(b.dataset.do);else if(!panel.contains(e.target))dismiss()})
document.addEventListener('keydown',e=>{
 if(e.isComposing||sheet.open)return
 const mod=e.ctrlKey||e.metaKey
 if(mod&&e.key===','){e.preventDefault();run('settings');return}
 if(mod&&e.shiftKey&&e.key.toLowerCase()==='k'){e.preventDefault();lookupNow();return}
 if(mod&&['0','1','2','3'].includes(e.key)){e.preventDefault();run(e.key==='0'?'library':'service-'+(+e.key-1));return}
 if(e.key==='Escape'){
  e.preventDefault()
  if(quick>=0)dismiss()
  else if(side)run('exitpeek')
  else if(mode==='library'&&fromStory)run('story')
  else if(mode==='library'&&reading&&thin())run('backlist')
  else if(mode!=='web')run('toWeb')
  else if(webMenu!==-1){webMenu=-1;draw()}
  else if(partner!==null)run('split')
 }
})
for(const w of [970,760])matchMedia('(max-width:'+w+'px)').addEventListener('change',()=>draw())
draw()
