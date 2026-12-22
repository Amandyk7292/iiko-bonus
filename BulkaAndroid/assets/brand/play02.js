let kk = false;
const tr = (ru, kz) => kk ? kz : ru;
function setLanguage(lang) {
  kk = lang === 'kk';
  document.documentElement.lang = kk ? 'kk' : 'ru';
}
const $ = (s) => document.querySelector(s),
  main = $('main'),
  view = $('section'),
  modal = $('#modal'),
  coin = '<i class=coin>Б</i>',
  num = (n) => n.toLocaleString(kk ? 'kk-KZ' : 'ru-RU');
let seq=0,pending,st,page=0,game=-1,session=0;
function esc(s) {
  const x = document.createElement('span');
  x.textContent = s;
  return x.innerHTML;
}
let levelUpPending=false;
function update(s) {
  if(Number(s.today)<300)limitFrom=null;
  else if(Number(st?.today)>=0 && Number(st.today)<300)limitFrom=Number(st.today);
  const previousXP=st?.xp;
  st = s;
  st.xp = Number(st.won) + st.played * 10;
  if(previousXP!=null && level(st.xp)>level(previousXP))levelUpPending=true;
}
window.receivePlay = (m) => {
  if (!pending || pending.seq !== m.seq) return;
  const p = pending;
  pending = null;
  clearTimeout(p.timer);
  if (m.lang && document.documentElement.lang !== m.lang) setLanguage(m.lang);
  if (m.error || !m.data) {
    fail();
    return;
  }
  if (m.data.state) update(m.data.state);
  p.fn(m.data);
};
window.addEventListener('message', (e) => {
  if (e.source === parent && e.origin === location.origin && typeof e.data === 'string')
    if (e.data === 'play-back') requestGameExit();
    else window.receivePlay(JSON.parse(e.data));
});
function fail() {
  if(inRound || game === 4) {
    modal.innerHTML='<div class="panel center">'+tr('Не удалось проверить результат. Обновите баланс.','Нәтижені тексеру мүмкін болмады. Балансты жаңартыңыз.')+'<button class="cta full" data-act="reload">'+tr('Обновить','Жаңарту')+'</button></div>';
    return;
  }
  modal.innerHTML =
    tr('<div class="panel center">Обновите баланс. Если обмен прошёл, код будет в разделе «Мои призы».<button class="cta full" data-act="reload">Обновить</button></div>', '<div class="panel center">Балансты жаңартыңыз. Айырбастау сәтті өтсе, код «Жүлделерім» бөлімінде болады.<button class="cta full" data-act="reload">Жаңарту</button></div>');
}
function api(action, body, fn) {
  if (pending) return;
  const data = JSON.stringify({ ...body, action, seq: ++seq });
  pending = {
    seq,
    fn,
    timer: setTimeout(() => {
      pending = null;
      fail();
    }, 22000),
  };
  if (window.BulkaPlay) BulkaPlay.postMessage(data);
  else parent.postMessage('play:' + data, location.origin);
}
function refresh(i = 0) {
  api('state', {}, (s) => {
    update(s);
    go(i);
  });
}
document.addEventListener('error',event=>{
  const img=event.target;
  if(img instanceof HTMLImageElement && img.classList.contains('giftPhoto')){
    img.outerHTML=giftArt({name:img.dataset.name,icon:img.dataset.icon});
  }
},true);
function giftArt(g) {
  if(typeof g.photo==='string' && g.photo.startsWith('https://')){
    const img=document.createElement('img');
    img.className='giftPhoto';img.alt='';img.decoding='async';img.referrerPolicy='no-referrer';
    img.src=g.photo;img.dataset.name=g.name||'';img.dataset.icon=g.icon||'';
    return img.outerHTML;
  }
  const name = (g.name || '').toLowerCase();
  const index = [/круассан|croissant/, /капучино|кофе|латте|cappuccino/, /пончик|донат|donut/, /кружк|чашк|кесе/, /сертификат|certificate/].findIndex(re => re.test(name));
  if (index < 0 && g.icon && g.icon !== '🎁') return '<span class="giftIcon">'+esc(g.icon)+'</span>';
  if(index===3)return '<span class="giftArt chefMug" aria-hidden="true" style="background-position:0% 100%"></span>';
  const n = index < 0 ? 5 : index;
  return '<span aria-hidden="true" class="giftArt" style="background-position:'+n%3*50+'% '+(n>2?100:0)+'%"></span>';
}
function giftName(g){return esc(kk && g.name_kk || g.name)}
function emptyShop(){
 const msg=tr('Ваши монеты сохранятся. Играйте и копите их на новые подарки.','Монеталарыңыз сақталады. Ойнап, жаңа сыйлықтарға монета жинаңыз.')
 show('<div class=store><h2>'+tr('Магазин подарков','Сыйлықтар дүкені')+'</h2><div class="emptyShop"><div class=scene><i>✦</i>'+giftArt({})+'<i>✦</i></div><div><h3>'+tr('Подарков пока нет','Сыйлықтар әзірге жоқ')+'</h3><p>'+msg+'</p></div>'+'<button class=playNow data-act="go(0)">'+tr('Перейти к играм','Ойындарға өту')+' →</button><button class=retry><svg viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none"><path d="M21 10a9 9 0 1 0-1 7M21 4v6h-6"/></svg>'+tr('Обновить','Жаңарту')+'</button></div><div class=note role=status></div></div>')
 const b=$('.retry'),n=$('.note')

 b.onclick=()=>{
   if(pending)return;
   b.disabled=true;
   n.textContent=tr('Проверяем…','Тексеріп жатырмыз…');
   api('state',{},s=>{
     update(s);
     if(st.gifts.length){go(1);return}
     head();
     b.disabled=false;
     n.textContent=tr('Пока новых подарков нет','Әзірге жаңа сыйлықтар жоқ');
   });
 };
}
function exchange(n=1){
 const max=Math.floor(st.money/100)
 n=Math.min(max,Math.max(1,n))
 const coins=n*100, bonus=n*10
 const left=tr('Останется монет','Қалатын монета')+' · '+num(st.money-coins)
 show(`<div class="gold81"><h2>${tr('Обмен монет','Монета айырбастау')}</h2>
 <div class="wallet81"><b>${tr('Игровые монеты','Ойын монеталары')}</b><h1>${coin} ${num(st.money)}</h1>
 100 ${tr('монет','монета')} = 10 ${tr('бонусов','бонус')}</div>
 <div class="choice81">${max?`<b>${tr('Сколько обменять?','Қанша айырбастайсыз?')}</b>
 <div class="line81"><button id="less" aria-label="${tr('Уменьшить','Азайту')}" ${n<=1?'disabled':''}>−</button><strong>${num(coins)} → +${num(bonus)} Б</strong><button id="more" aria-label="${tr('Увеличить','Көбейту')}" ${n>=max?'disabled':''}>+</button></div>
 <p>${left}</p><button id="allCoins">${tr('Выбрать максимум','Барлығын таңдау')}</button>`:tr('До обмена осталось','Айырбастауға жетпейді')+': '+(100-st.money)}</div>
 <button id="swap">${max?tr('Обменять на '+num(bonus)+' бонусов',num(bonus)+' бонусқа айырбастау'):tr('Играть','Ойнау')}</button></div>`)
 if(max){
 $('#less').onclick=()=>exchange(n-1)
 $('#more').onclick=()=>exchange(n+1)
 $('#allCoins').onclick=()=>exchange(max)
 }
 $('#swap').onclick=()=>{
 if(pending)return
 if(!max)return go(0)
 modal.innerHTML=`<div class="panel sheet81">${coin}<h2>${tr('Подтвердить обмен?','Айырбастауды растайсыз ба?')}</h2>
 <div class="line81">${tr('Спишется монет','Шегерілетін монета')}<strong>−${num(coins)}</strong></div>
 <div class="line81">${tr('Начислится бонусов','Қосылатын бонус')}<strong>+${num(bonus)} Б</strong></div><p>${left}</p>
 <button id="confirmSwap" class="primary81">${tr('Подтвердить обмен','Айырбастауды растау')}</button><button class="cancel81" data-act="close">${tr('Отмена','Бас тарту')}</button></div>`
 const nonce=crypto.randomUUID()
 $('#confirmSwap').onclick=()=>{
 if(pending)return
 modal.innerHTML='<div class="panel sheet81">'+tr('Обмениваем…','Айырбасталуда…')+'</div>'
 api('exchange',{nonce,coins},r=>{
 go(1)
 modal.innerHTML=`<div class="panel sheet81"><div class="tick81">${r.processing?'…':'✓'}</div><h2>${r.processing?tr('Обмен в обработке','Өңделуде'):'+'+num(r.bonus)+' Б '+tr('начислено','есептелді')}</h2><p>${tr('Осталось монет','Қалған монета')} · ${num(st.money)}</p><button class="primary81" data-act="close">${tr('Готово','Дайын')}</button></div>`
 })
 }
 }
}
function shop() {
  if(!st.gifts.length)return emptyShop();
  const gifts=st.gifts;
  const featured=gifts.findIndex(g=>g.stock>0 && g.price<=st.money);
  const first=featured>=0?featured:Math.max(0,gifts.findIndex(g=>g.stock>0));
  function card(g,i){
    const top=i===first;
    const pic='<span class="giftPic">'+giftArt(g)+'</span>';
    const price='<span class="giftPrice">'+coin+num(g.price)+'</span>';
    const label='<span class="giftInfo">'+(top?'<strong>'+tr('Выбор Bulka','Bulka таңдауы')+'</strong>':'')+'<b>'+giftName(g)+'</b><small>'+tr('Осталось ','Қалды · ')+num(g.stock)+'</small>'+(top?price:'')+'</span>';
    return '<button class="'+(top?'giftTop':'giftCard')+'" data-act="gift('+i+')" style="--tint:'+['#ffedc9','#ffdfc9','#ffdce8','#c8f2eb','#eadfff','#fff1b4'][i%6]+'">'+(top?label+pic:pic+label+price)+'</button>';
  }
  show('<div class="store"><h2>'+tr('Магазин подарков','Сыйлықтар дүкені')+'</h2>'+
    card(gifts[first],first)+
    (gifts.length>1?'<h3>'+tr('Ещё подарки','Басқа сыйлықтар')+'</h3><div class="giftList">'+gifts.map((g,i)=>i===first?'':card(g,i)).join('')+'</div>':'')+
    '<button class="full" data-act="reload">'+tr('Обновить','Жаңарту')+'</button></div>');
}

let prizeHistory=false;
function prizes(){
  if (!st.bag.length) {
    const cards=['Круассан','Пончик',''].map(name=>'<span class="album">'+giftArt({name})+'</span>').join('');
    show(`<div class="collection"><h2>${tr('Мои призы','Жүлделерім')}</h2>
      <div class="ep epr1">
        <div class="epart" aria-hidden="true"><i>✦</i>${cards}<i>✦</i></div>
        <h3>${tr('Призов пока нет','Әзірге жүлде жоқ')}</h3>
        <p>${tr('Соберите свою коллекцию. Начните с подарка из магазина.','Өз топтамаңызды жинаңыз. Дүкеннен алғашқы сыйлығыңызды таңдаңыз.')}</p>
        <button data-act="go(1)">${tr('Выбрать подарок','Сыйлық таңдау')} →</button>
        <button class="more" data-act="reload">${tr('Обновить','Жаңарту')}</button>
      </div></div>`);
    return;
  }
  const ready=st.bag.filter(g=>!g.issued), used=st.bag.filter(g=>g.issued);
  const list=prizeHistory?used:ready;
  const tones=['#ffdf82','#ffdbbf','#ffd8ea','#b6ede4','#e3ccff','#ffefab'];
  const title=g=>esc((kk && g.title_kk)||g.title);
  const label=tr('Показать код','Кодты көрсету');
  const items=list.map((g,i)=>{
    const face=giftArt({name:g.title,icon:g.icon,photo:g.photo})+
      '<span class="pstatus">'+(g.issued?tr('Выдан','Берілді'):tr('Можно забрать','Алуға болады'))+'</span>'+
      '<b>'+title(g)+'</b><small>−'+num(g.price)+' Б</small>';
    if(g.issued)return '<div class="pcard past">'+face+'</div>';
    return '<button class="pcard" style="--tone:'+tones[i%6]+'" aria-expanded="false">'+face+
      '<span class="paction">'+(g.code?label+' →':tr('Обновить','Жаңарту'))+'</span></button>';
  }).join('');
  const empty=prizeHistory?tr('Пока нет полученных призов','Әзірге алынған сыйлық жоқ'):tr('Нет призов к выдаче','Алуға дайын сыйлық жоқ');
  show('<div class="collection"><h2>'+tr('Мои призы','Жүлделерім')+'</h2><div class="ptabs">'+
    [tr('К выдаче','Алуға дайын'),tr('Получены','Алынды')].map((s,i)=>'<button aria-pressed="'+(!!i===prizeHistory)+'">'+s+' · '+[ready.length,used.length][i]+'</button>').join('')+'</div>'+
    (items?'<div class="pshelf">'+items+'</div>':'<div class="panel center">'+giftArt({})+'<h3>'+empty+'</h3>'+(prizeHistory?'':'<button class="full cta" data-act="go(1)">'+tr('В магазин','Дүкенге')+'</button>')+'</div>')+
    (ready.length&&!prizeHistory?'<p>'+tr('Показывайте код только при получении подарка.','Кодты сыйлықты алғанда ғана көрсетіңіз.')+'</p>':'')+
    '<button class="full" data-act="reload">'+tr('Обновить','Жаңарту')+'</button></div>');
  view.querySelectorAll('.ptabs button').forEach((b,i)=>b.onclick=()=>{
    if(!pending && prizeHistory!==!!i){prizeHistory=!!i;prizes()}
  });
  let close;
  view.querySelectorAll('button.pcard').forEach((b,i)=>{
    const face=b.innerHTML,g=list[i];
    function flip(content,open){
      b.innerHTML=content;
      b.setAttribute('aria-expanded',String(open));
      if(b.animate&&!matchMedia('(prefers-reduced-motion: reduce)').matches)
        b.animate([{transform:'perspective(600px) rotateY('+(open?-90:90)+'deg)',opacity:0},{transform:'none',opacity:1}],{duration:520,easing:'ease-out'});
    }
    b.onclick=()=>{
      if(pending)return;
      const wasOpen=b.getAttribute('aria-expanded')==='true';
      if(close)close();
      if(wasOpen)return;
      if(!g.code)return refresh(2);
      flip('<b>'+title(g)+'</b><strong>'+esc(String(g.code))+'</strong><span class="paction">'+tr('Скрыть код','Кодты жасыру')+'</span>',true);
      close=()=>{flip(face,false);close=null};
    };
  });
}
document.addEventListener('visibilitychange',()=>{
  if(document.hidden)view.querySelector('.pcard[aria-expanded=true]')?.click();
});

function gift(i) {
  const g=st.gifts[i],left=st.money-g.price;
  const rows=[[tr('Баланс','Баланс'),st.money],[tr('Стоимость','Құны'),g.price],left<0?[tr('Не хватает','Жетіспейді'),-left]:[tr('Останется','Қалады'),left]];
  popup(giftArt(g)+'<h2>'+giftName(g)+'</h2><div class="giftSum">'+rows.map(([s,n])=>'<div class=row>'+s+'<b>'+num(n)+' Б</b></div>').join('')+'</div>'+
    (!g.stock?tr('Подарок закончился','Сыйлық таусылды'):left<0?'':'<p>'+tr('Покажите код администратору Bulka при получении.','Сыйлықты алғанда кодты Bulka әкімшісіне көрсетіңіз.')+'</p><button class="cta full" data-act="buy('+i+')">'+tr('Обменять за ','Айырбастау · ')+num(g.price)+' Б</button>'));
}
function buy(i) {
  const g=st.gifts[i], before=st.money;
  if(!g || !g.stock || before<g.price || pending)return;
  const button=modal.querySelector('.cta');
  if(button){button.disabled=true;button.textContent=tr('Обмен…','Айырбастау…')}
  api('buy',{id:g.id,rev:g.rev,nonce:crypto.randomUUID()},s=>{
    update(s);
    go(2);
    if(matchMedia('(prefers-reduced-motion: reduce)').matches)return;
    modal.innerHTML='<div class="panel center"><h2>'+tr('Обмен монет','Монета айырбастау')+'</h2><b class="giftCount"></b><div class="exchange"><div class="giftBox">'+giftArt({})+'</div><div class="giftWon">'+giftArt(g)+'</div>'+coin.repeat(12)+'</div><button class="full" data-act="close">'+tr('Мои призы','Жүлделерім')+'</button></div>';
    const stage=modal.querySelector('.exchange'),count=modal.querySelector('.giftCount'),tokens=stage.querySelectorAll('.coin');
    const start=performance.now();
    function frame(now){
      if(!stage.isConnected)return;
      const p=Math.min(1,Math.max(0,(now-start)/2100)),q=Math.min(1,p/.73);
      count.textContent=num(Math.round(before+(s.money-before)*q))+' Б';
      tokens.forEach((el,j)=>{
        const f=Math.max(0,Math.min(1,(p-j*.028)/.41));
        el.style.transform='translate('+(1-f)*(j-5.5)*20+'px,'+(-125*(1-f)-35*Math.sin(f*Math.PI))+'px) rotateY('+f*720+'deg)';
        el.style.opacity=Math.sin(f*Math.PI);
      });
      if(p<1) requestAnimationFrame(frame);
      else {modal.innerHTML='';party()}
    }
    requestAnimationFrame(frame);
  });
}

const districts=()=>kk?['Шатырдағы маяк','Көгілдір шығанақ','Жартасты соқпақ','Күннің батуы','Ақтау шамдары']:['Маяк на крыше','Бирюзовая бухта','Скальная тропа','Закат у колеса','Огни Актау'];
let leaveRun;
let stopRun=()=>{}, chosen=0;
function leaderboard(){
 const {top=[],player,rank,meters=0,profile={}}=st.ranking||{};
 const me=tr('Вы','Сіз');
 const names=r=>r.name||tr('Игрок','Ойыншы')+' №'+r.player;
 const face=r=>{
   const key=/^kz_(fe)?male_0[1-6]$/.test(r.avatar)?r.avatar:'kz_'+(r.player%2?'female':'male')+'_0'+(1+(r.player||0)%6);
   return '<img alt="" src="../avatars/'+key+'.webp">';
 };
 const crown='<svg class="crown" viewBox="0 0 50 38"><path d="M7 31L2 9L16 18L25 3L34 18L48 9L43 31Z M8 35H42" fill="#ffcc24" stroke="#90440a" stroke-width="3" stroke-linejoin="round"/><path d="M12 26H38" stroke="#fff28a" stroke-width="3"/></svg>';
 const stars=Array.from({length:16},(_,i)=>`<i aria-hidden="true" class="ast" style="left:${i*37%97}%;top:${i*17%72}%;animation-delay:-${i*.21}s">✦</i>`).join('');
 const podium=[1,0,2].map(i=>{
  const r=top[i];
  return `<button class="pod p${i+1}" ${r?'data-place="'+i+'"':'disabled'}>${i?'':crown}${r?face(r):'<div class="vacant">?</div>'}<strong>${r?esc(names(r)):'—'}</strong><small>${r?num(r.meters)+' м':' '}</small><div class="block">${i+1}</div></button>`;
 }).join('');
 const rows=top.slice(3).map((r,i)=>`<button class="runner ${r.player===player?'self':''}" data-place="${i+3}"><b>${i+4}</b>${face(r)}<span>${esc(names(r))}</span><strong>${num(r.meters)} м</strong></button>`).join('');
 return `<div class="arena"><div class="ah">${tr('Рейтинг игроков','Ойыншылар рейтингі')}<small>${tr('Топ-10','Үздік 10')}</small></div>
 <div id="stage">${stars+podium}</div>
 <div class="myrank">${face({...profile,player})}<div>${tr('Моё место','Менің орным')} · ${rank?'№ '+rank:'—'}<small>${tr('Личный рекорд','Жеке рекорд')}</small></div><strong>${num(meters)} м</strong></div>
 ${rows?'<div class="ranklist">'+rows+'</div>':''}</div>`;
}
let rankObserver;function bindRanks(){
 const arena=view.querySelector('.arena');
 const observer=rankObserver=new IntersectionObserver(entries=>{
  if(!arena.isConnected||entries.some(e=>e.isIntersecting)){
    observer.disconnect();
    arena.classList.add('reveal');
  }
 });
 observer.observe(arena);
 arena.onclick=e=>{
   const b=e.target.closest('[data-place]');
   if(!b)return;
   const i=Number(b.dataset.place),r=st.ranking.top[i];
   popup(`<div class="rankCard">${b.querySelector('img').outerHTML}<h2>${esc(r.name||tr('Игрок','Ойыншы')+' №'+r.player)}</h2>${tr('Место','Орын')} № ${i+1} · ${num(r.meters)} м</div>`);
 };
}
function lobby(){
 chosen=1;
 show(`<style>
 main{--bg:#ffce51!important;background:#ffce51!important}
 main .today .bar{background:#fff7}main .today .bar i{background:#633217}
 .ticketRun .cta.full{background:#3c2013;color:#fff;font-weight:900;border-radius:16px;font-size:17px;height:49px;padding:0;margin:0}
 .ticketRun .route{margin:10px 1px;display:flex;justify-content:space-between;align-items:center;gap:4px}
 .ticketRun .route span{white-space:nowrap}
 .runSlip{background:white;border-radius:9px;margin-top:10px;padding:12px 16px 25px;clip-path:polygon(0 0,100% 0,100% 96%,97% 100%,94% 96%,91% 100%,88% 96%,85% 100%,82% 96%,79% 100%,76% 96%,73% 100%,70% 96%,67% 100%,64% 96%,61% 100%,58% 96%,55% 100%,52% 96%,49% 100%,46% 96%,43% 100%,40% 96%,37% 100%,34% 96%,31% 100%,28% 96%,25% 100%,22% 96%,19% 100%,16% 96%,13% 100%,10% 96%,7% 100%,4% 96%,0 100%);line-height:1.42;font-size:13px}
 .runSlip h3{display:flex;justify-content:space-between;margin:0 0 9px;font-size:17px;gap:4px}
 .runSlip h3 span{color:#eb4050;letter-spacing:1px}
 .runSlip p{margin:6px 0}.runSlip p:first-of-type{font-size:12px;color:#735748}
 .slipRows{border-block:2px dashed #decdbb;padding:4px 0}
 .slipRows>div{display:flex;align-items:center;gap:10px;height:28px;font-size:14px}
 .slipRows b{margin-left:auto;font-size:18px}
 .slipRows svg,.slipRows .coin{width:25px;height:25px}
 .runSlip section{display:flex;gap:8px}
 .runSlip button{margin:0;flex:1;background:#fff5dc;border:1px solid #efd499;border-radius:12px;padding:11px 2px;font-size:13px}
 .runSlip small{display:block;text-align:center;color:#735748;font-size:11px;margin-top:8px}
 @media(prefers-reduced-motion:no-preference){.slipRows>div{animation:slipIn .42s backwards}.slipRows>div:nth-child(2){animation-delay:.09s}.slipRows>div:last-child{animation-delay:.18s}}
 @keyframes slipIn{from{transform:translateY(8px);opacity:0}}
 @media(orientation:landscape) and (max-height:560px){.quest.ticketRun{display:grid;grid-template-columns:44% 1fr;gap:12px}.ticketRun .runSlip{margin:0}.ticketRun .vista canvas{width:100%}}
 </style><div class="quest ticketRun"><div>
 <div class="vista"><canvas width="256" height="136"></canvas><strong>Bulka Run</strong></div>
 <div class="route"><b>${tr('Бесконечный забег','Шексіз жүгіру')}</b><span>×1,0 → ×1,5</span></div>
  <button class="cta full" data-act="start(${chosen})">${tr('Играть','Ойнау')}　→</button>

 ${st.today>=300?'<small style="display:block;text-align:center;margin-top:9px">'+tr('Лимит на сегодня достигнут. Можно бежать за рекордом.','Бүгінгі шекке жеттіңіз. Рекорд үшін жүгіре аласыз.')+'</small>':''}</div>
 ${leaderboard()}</div>`);
 for(const b of view.querySelectorAll('[data-first]'))b.onclick=()=>start(1,null,+b.dataset.first);
 bindRanks();
 const cv=view.querySelector('canvas'),paint=runPainter(cv,chosen),s=BakeryRun.create(chosen);
 function frame(ms){
   if(!cv.isConnected)return;
   paint.draw(s,ms*.06,true);
   if(!matchMedia('(prefers-reduced-motion: reduce)').matches)requestAnimationFrame(frame);
 }
 frame(0);
}
function start(n,button,firstMove=0){
const glyph={
'3':[30,3,3,14,3,3,30],'2':[14,27,3,6,12,24,31],'1':[6,14,30,6,6,6,31],
'Б':[31,24,24,30,27,27,30],'С':[15,24,24,24,24,24,15],'Т':[31,31,4,4,4,4,4],'А':[14,27,27,31,27,27,27],'Р':[30,27,27,30,24,24,24],'!':[16,16,16,16,16,0,16]};
function letters(n){
 const word=n?String(n):tr('СТАРТ!','БАСТА!'),scale=n?13:7;let paths=['','',''];
 [...word].forEach((ch,k)=>glyph[ch].forEach((bits,y)=>{for(let x=0;x<5;x++)if(bits&(16>>x))paths[y===0?0:y<5?1:2]+='M'+(6*k+x)+' '+y+'h1v1h-1Z'}));
 const ink='#412034',colors=['#fffad2','#ffda34','#ff9226'];
 return '<g transform="translate('+(160-scale*(n?2.5:15.5))+' '+(110-3.5*scale)+') scale('+scale+')"><path transform="translate(0 .56)" d="'+paths.join('')+'" stroke="'+ink+'" stroke-width="1.1"/><path d="'+paths.join('')+'" stroke="'+ink+'" stroke-width="1.05"/>'+paths.map((p,j)=>'<path d="'+p+'" fill="'+colors[j]+'"/>').join('')+'</g>'
}
function rect(x,y,w,h,c){return '<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" fill="'+c+'"/>'}

function paintRunCount(box,n){
 let art='',fx='';
 for(let k=0;k<16;k++)art+='<g transform="rotate('+k*22.5+' 160 110)">'+rect(155,10,10,k%2?15:24,k%2?'#fff':'#ffdb31')+'</g>';
 art='<g class="rays">'+art+'</g>';
 for(let k=0;k<12;k++){let r=k*2.4,x=Math.round(Math.cos(r)*115),y=Math.round(Math.sin(r)*76);fx+='<g class="bits" style="--x:'+x+'px;--y:'+y+'px">'+rect(156,99,8,22,'#fff')+rect(149,106,22,8,'#fff')+rect(156,106,8,8,'#ffe144')+'</g>'}
 
 box.classList.toggle('start',!n);
 box.setAttribute('aria-label',n?String(n):tr('СТАРТ!','БАСТА!'));
 box.innerHTML='<svg aria-hidden="true" viewBox="0 0 320 220" shape-rendering="crispEdges">'+art+fx+'<g class="digit">'+letters(n)+'</g></svg>';
}

 RunAudio.unlock();
 game=4;
 chosen=1;
 api('runStart',{level:1,endless:true},({id,seed,taken=[],upcoming=[]})=>{
   const previousRank=st.ranking?.rank;const previous=st.ranking?.meters||0;
   function hidePicked(indices){for(const i of indices)if(s.coins[i])s.coins[i].taken=true}
   const before=st.xp;
   game=4;page=0;
const icon=(rows,colors)=>'<svg viewBox="0 0 '+rows[0].length+' '+rows.length+'" aria-hidden="true">'+rows.map((r,y)=>[...r].map((c,x)=>+c?'<rect x="'+x+'" y="'+y+'" width="1" height="1" fill="'+colors[c-1]+'"/>':'').join('')).join('')+'</svg>';
const heart=icon(['0110110','1221221','1322221','1222221','0122210','0012100','0001000'],['#651e33','#ff465c','#fff']),gold=icon(['0011100','0133310','1322321','1321321','1321221','1222221','0122210','0011100'],['#b75508','#ffbf00','#fff898']),jump=icon(['000010000','000121000','001232100','012333210','122232221','111232111','001232100','001222100','001111100'],['#542320','#ff8d18','#fff3a9']),bag=icon(['001101100','001333100','000111000','001222100','012333210','123343321','123443321','123343321','012222210','001111100'],['#502238','#f5bb75','#fff9da','#ae5624']);

   show(`<style>
.runGold{position:absolute;pointer-events:none;top:44%;left:50%;transform:translate(-50%,-50%);width:90%;width:min(94%,79cqh,380px)}
.runGold svg{display:block;width:100%;overflow:visible;animation:goldFade 970ms forwards}
.runGold.start svg{animation-duration:680ms}
.runGold g:not([transform]){transform-box:view-box;transform-origin:center}
.runGold .digit{animation:pop47 .46s both}
.runGold.start .digit{animation-duration:.35s}
.runGold .bits{animation:bits47 .82s both}
.runGold .rays{animation:rays47 .93s linear both}
@keyframes goldFade{0%,82%{opacity:1}100%{opacity:0}}
@keyframes pop47{0%{transform:scale(.14)}56%{transform:scale(1.22)}80%{transform:scale(.91)}100%{transform:none}}
@keyframes bits47{0%{transform:scale(.1)}65%{opacity:1;transform:translate(var(--x),var(--y))}100%{opacity:0;transform:translate(var(--x),var(--y)) scale(.25)}}
@keyframes rays47{from{transform:rotate(-28deg) scale(.45)}to{transform:rotate(20deg)}}
@media(prefers-reduced-motion:reduce){.runGold svg,.runGold g{animation:none}.runGold .bits{display:none}}
.course.pixelRun{--dark:#402032;--face:#fff5d7;--gold:#ffce39;--text:#402032;--shade:#d59748;--rim:#fff;--cut:polygon(0 7px,4px 7px,4px 3px,8px 3px,8px 0,calc(100% - 8px) 0,calc(100% - 8px) 3px,calc(100% - 4px) 3px,calc(100% - 4px) 7px,100% 7px,100% calc(100% - 7px),calc(100% - 4px) calc(100% - 7px),calc(100% - 4px) calc(100% - 3px),calc(100% - 8px) calc(100% - 3px),calc(100% - 8px) 100%,8px 100%,8px calc(100% - 3px),4px calc(100% - 3px),4px calc(100% - 7px),0 calc(100% - 7px));font:bold 14px Consolas,monospace;user-select:none;touch-action:none;container-type:size}

.hud,.pixelKeys{position:absolute;inset:16px 12px auto;display:flex;gap:6px;flex-wrap:wrap;align-items:center;justify-content:space-between}
.pixelKeys{inset:auto 6% 6%;pointer-events:none}.pixelKeys button{pointer-events:auto}
.px,.cluster{position:relative;display:flex;align-items:center;justify-content:center;gap:6px;white-space:nowrap}
.px{background:var(--dark);color:var(--text);clip-path:var(--cut);padding:0 11px;height:37px;isolation:isolate;font-weight:900}
.px:before{content:"";position:absolute;inset:3px 3px 5px;background:var(--face);clip-path:var(--cut);box-shadow:inset 0 3px var(--rim),inset 0 -4px var(--shade);z-index:-1}
.px svg{height:17px;width:17px;shape-rendering:crispEdges}
.px:active:is(button),.pressed{transform:translateY(4px);filter:brightness(.87)}
.pixelExit{font-size:13px}.location{flex:1}.wallet44{font-size:15px}
.cluster{order:4;flex:1}.cluster .px{flex:1;padding:0 6px}.sound{order:5;width:39px;padding:0}
#life{gap:1px}#life svg{width:16px}.pixelTrack{order:6;width:100%;height:8px;background:#44253588;padding:2px}.pixelTrack div{height:100%;background:var(--gold);min-width:3px}
.pixelKeys .px{width:83px;height:78px;flex-direction:column;gap:3px;font-size:13px;padding:0 0 6px;filter:drop-shadow(0 3px #301324)}.pixelKeys svg{width:33px;height:33px}
.pixelJump,.wallet44{--face:var(--gold);--shade:#e48a1a;--rim:#fff396;color:#421e20}

main.running header{display:none}
.pixelRun .px{border:0;border-radius:0;box-shadow:none;text-shadow:none;letter-spacing:0;margin:0;font-family:Consolas,monospace;font-size:14px}
.pixelRun .location{min-width:0;white-space:normal;text-align:center;font-size:12px;line-height:1.05;padding:0 8px;overflow:hidden}
.pixelRun .sound{position:relative;inset:auto;display:flex;height:37px;background:var(--dark);color:var(--text)}
.pixelRun .sound svg{width:21px;height:21px}
.pixelRun .pixelTrack{background:#44253588}
.pixelTrack i{display:block;height:100%;background:#ffce34}
.pixelRun .pixelKeys button{touch-action:none;-webkit-touch-callout:none;transition:transform .08s}
.pixelRun .pixelKeys button:active{transform:translateY(4px);filter:brightness(.88)}
.pixelRun .pixelKeys button svg{pointer-events:none}
.pixelRun .cluster{min-width:0;flex:1 0 calc(100% - 50px)}
.pixelRun .cluster .px{font-size:clamp(11px,3.4vw,14px);min-width:max-content;gap:3px}
.pixelRun .cluster #life{gap:0}
.pixelRun .hud{top:10px}
.pixelRun .wallet44{max-width:34%;font-size:13px}.wallet44 span{overflow:hidden;text-overflow:ellipsis}
@media(max-width:370px){.pixelRun .hud{left:5px;right:5px;gap:3px}.pixelRun .hud .px{padding:0 6px;font-size:11px}.pixelRun .cluster{gap:2px}.pixelRun .cluster .px{padding:0 4px}.pixelRun #life svg{width:13px}}
@media(orientation:landscape) and (min-width:570px){
.pixelRun .hud{top:7px;flex-wrap:nowrap;gap:4px}
.pixelRun .cluster{order:0;flex:2}
.pixelRun .hud .px{font-size:12px;height:32px;padding:0 6px}
.pixelRun .pixelTrack{position:absolute;top:100%;margin-top:3px;left:0}
.pixelRun .pixelKeys{bottom:4%;left:3%;right:3%}
.pixelRun .pixelKeys button.px{height:clamp(48px,18vh,78px);width:74px;font-size:11px;gap:1px}
.pixelRun .pixelKeys svg{width:24px;height:24px}}
@media(max-height:350px){.pixelRun .pixelKeys button.px{height:45px;font-size:10px}.pixelRun .pixelKeys svg{height:19px}}
@media (orientation:landscape) {
  .course.pixelRun .hud {
    left:calc(12px + env(safe-area-inset-left,0px));
    right:calc(12px + env(safe-area-inset-right,0px));
    top:calc(7px + env(safe-area-inset-top,0px));
  }
  .course.pixelRun .pixelKeys {
    left:max(3%,calc(8px + env(safe-area-inset-left,0px)));
    right:max(3%,calc(8px + env(safe-area-inset-right,0px)));
    bottom:max(4%,calc(6px + env(safe-area-inset-bottom,0px)));
  }
}
</style><div class="course pixelRun">
   <canvas width=256 height=300></canvas>
   <div class=hud>
    <button class="px pixelExit" data-act="exit">${tr('← Игры','← Ойындар')}</button>
    <div class="px location">${districts()[0]}</div>
    <div class="px wallet44">${gold}<span>${num(st.money)}</span></div>
    <div class=cluster>
     <div class=px id=life>${heart.repeat(3)}</div>
     <div class=px title="${tr('Монеты','Монеталар')}">${gold}<span>0</span></div>
     <div class=px title="${tr('Враги','Жаулар')}"><svg width="35" height="35" viewBox="0 0 18 18"><path fill="#492133" d="M3 2h3v2h6V2h3v3h2v3h1v6h-3v3h-3v-2H6v2H3v-3H0V8h1V5h2Z"/><path fill="#ff5466" d="M4 5h10v1h2v3h1v4H1V9h1V6h2Z"/><path fill="#fff7d1" d="M3 7h4v4H3zm8 0h4v4h-4z"/><path fill="#48243a" d="M5 8h2v3H5zm6 0h2v3h-2zM7 12h4v1H7z"/></svg><span>0</span></div>
     <div class=px><span>0 м</span></div>
    </div>
    <button class="px sound sound-toggle" type=button></button>
    <div class=pixelTrack><i></i></div>
   </div>
   <div class=pixelKeys>
    <button class=px data-key="8">${bag}${tr('Мука','Ұн')}</button>
    <button class="px pixelJump" data-key="4">${jump}${tr('Прыжок','Секіру')}</button>
   </div></div>`,true);
   view.classList.add('run-active');main.classList.add('running');
   let distance=0,coins=0,kills=0,earned=0,elapsedTicks=0,saving=false;
   let s=BakeryRun.create(chosen,seed);
   const cv=view.querySelector('canvas'),hud=view.querySelectorAll('.cluster span'),life=view.querySelector('#life');
   hidePicked(taken);
   const countdown=document.createElement('div');
   countdown.className='runGold';
   countdown.setAttribute('role','status');
   cv.after(countdown);
   view.querySelector('.pixelTrack i').style.width='0%';
   let countdownMs=0,beat=-1;
   let paint, time=0, acc=0, raf, taps=0, paused=false;
   const log=[],inputs=new Map(), controller=new AbortController();
   RunAudio.attach($('.sound-toggle'), controller.signal);
   const on=(el,name,fn)=>el.addEventListener(name,fn,{signal:controller.signal});
   function resize(){
     const ratio=cv.clientWidth/Math.max(1,cv.clientHeight);
     cv.width=Math.max(228,Math.round(225*ratio));
     cv.height=Math.round(cv.width/ratio);
     paint=runPainter(cv,1);
   }
   const observer=new ResizeObserver(resize);
   observer.observe(cv);
   resize();on(window,'resize',resize);
   controller.signal.addEventListener('abort',()=>observer.disconnect());
   const keys={KeyW:4,Space:4,ArrowUp:4,KeyX:8,KeyF:8};
   function clear(){inputs.clear();taps=0;time=0}
   on(window,'blur',clear);
   on(document,'visibilitychange',clear);
   on(window,'keydown',e=>{
     if($('#exitRound').open)return;
     if(e.key==='Escape'){requestGameExit();return}
     const k=keys[e.code];
     if(k){e.preventDefault();if(!e.repeat){inputs.set(e.code,k);taps|=k}}
   });
   on(window,'keyup',e=>inputs.delete(e.code));
   for(const el of view.querySelectorAll('[data-key]')){
     on(el,'pointerdown',e=>{
       e.preventDefault();el.setPointerCapture(e.pointerId);
       const k=+el.dataset.key;inputs.set(e.pointerId,k);taps|=k;
     });
     for(const type of ['pointerup','pointercancel','lostpointercapture'])on(el,type,e=>inputs.delete(e.pointerId));
     on(el,'contextmenu',e=>e.preventDefault());
   }
   stopRun=()=>{leaveRun=null;controller.abort();cancelAnimationFrame(raf);view.classList.remove('run-active');main.classList.remove('running');stopRun=()=>{}};
   let quitting=false,closing=false;
   function saveEnd(){
     if(closing)return;
     closing=true;
     controller.abort();
     cancelAnimationFrame(raf);
     if(!s.tick){go(0);return}
     $('.course .location').textContent=tr('Сохраняем…','Сақталуда…');
     api('runFinish',{id,log,stopAt:s.tick},r=>{
       earned+=r.gain;
       if(quitting)go(0);else result();
     });
   }
   leaveRun=()=>{
     quitting=true;
     cancelAnimationFrame(raf);
     controller.abort();
     if(!saving)saveEnd();
   };
   function frame(ms){
     if(!cv.isConnected)return stopRun();
     if($('#exitRound').open||document.hidden){if(!paused&&countdown.isConnected)countdown.getAnimations({subtree:true}).forEach(x=>x.pause());clear();paused=true;raf=requestAnimationFrame(frame);return}
     if(paused){if(countdown.isConnected)countdown.getAnimations({subtree:true}).forEach(x=>{if(x.playState==='paused')x.play()});time=ms;paused=false}
     const delta=time?Math.min(85,ms-time):0;
     time=ms;
     if(beat<3){
       countdownMs+=delta;
       const current=Math.floor(countdownMs/1000);
       if(current!==beat){
         beat=current;if(beat===3)taps|=firstMove;
         paintRunCount(countdown,3-beat);
         RunAudio.cue(beat===3);
       }
       if(beat<3){
         taps=0;
         paint.draw(s,0);
         raf=requestAnimationFrame(frame);
         return;
       }
     }else if(countdown.isConnected){
       countdownMs+=delta;
       if(countdownMs>=3680)countdown.remove();
     }
     acc+=delta;
     while(acc>=1000/60&&!s.done){
       acc-=1000/60;
       let mask=taps;taps=0;
       for(const val of inputs.values())mask|=val;
       if(mask!==s.keys)log.push(s.tick*16+mask);
       BakeryRun.tick(s,mask);
       for(const e of s.events){paint.burst(e,s.tick);RunAudio.effect(e.sound||e.kind,s.done==='lost')}
     }
     const travelled=(distance+s.peak-38)/10;
     paint.draw(s,s.tick,false,travelled,elapsedTicks+s.tick);
     const locationName=districts()[Math.floor(travelled/500)%5];
     const label=locationName+(chosen>1?' · ×'+(s.vx/BakeryRun.speed(1)).toFixed(1).replace('.',','):'');
     if($('.course .location').textContent!==label)$('.course .location').textContent=label;
     const meters=Math.floor((distance+s.peak-38)/10);
     if(life.dataset.hp!==String(s.hp)){
       life.dataset.hp=s.hp;
       life.innerHTML=Array.from({length:3},(_,n)=>n<s.hp?heart:'<span style="opacity:.28">'+heart+'</span>').join('');
     }
     const labels=[String(coins+s.collected),String(kills+s.beaten),meters+' м'];
     labels.forEach((v,i)=>{if(hud[i].textContent!==v)hud[i].textContent=v});
     $('.wallet44 span').textContent=num(st.money);
     $('.pixelTrack i').style.width=100*s.x/s.end+'%';
     if(!s.done){raf=requestAnimationFrame(frame);return}
     if(s.done==='lost'){
       controller.abort();
       if(!saving)saveEnd();
       else $('.course .location').textContent=tr('Проверяем результат…','Нәтиже тексерілуде…');
       return;
     }
     if(saving){time=0;raf=requestAnimationFrame(frame);return}
     saving=true;
     distance+=s.peak-38;coins+=s.collected;kills+=s.beaten;
     const hp=s.hp;
     chosen=Math.min(chosen+1,BakeryRun.count);
     elapsedTicks+=s.tick;
     seed=(seed+7)%11;
     s=BakeryRun.create(chosen,seed);
     s.hp=hp;hidePicked(upcoming);
     paint=runPainter(cv,1);
     api('runFinish',{id,log:log.splice(0)},r=>{
       id=r.next;upcoming=r.upcoming||[];saving=false;earned+=r.gain;
       $('header .chip').innerHTML=coin+num(st.money);
       if(quitting||s.done==='lost')saveEnd();
     });
     raf=requestAnimationFrame(frame);
   }
   function result(){
     stopRun();
     const meters=Math.floor((distance+s.peak-38)/10);
     goldFinish(meters,previous,coins+s.collected,kills+s.beaten,earned,previousRank);
     if(earned)party();
     if(level(st.xp)>level(before)){levelUpPending=false;showLevelUp(before,st.xp)}
   }
   raf=requestAnimationFrame(frame);
 });
}
const paths = [
  'M3 11L12 3L21 11V21H15V14H9V21H3Z',
  'M4 9H20V21H4ZM2 5H22V9H2ZM12 5V21M12 5Q3 6 7 2Q9 0 12 5Q17 -1 18 3Q19 5 12 5',
  'M4 7H20L22 21H2ZM8 9V6A4 4 0 0 1 16 6V9',
  'M4 21V14H8V21ZM10 21V4H14V21ZM16 21V10H20V21Z',
];
let inRound = false;
function requestGameExit() {
  if (!inRound) return;
  const dialog = $('#exitRound');
  if (dialog.open) return dialog.close();
  dialog.innerHTML = `<style>
#exitRound{width:min(92%,325px);padding:5px 5px 10px;max-height:96dvh;clip-path:var(--cut);border-radius:0;background:#44202b;color:#41211b;--cut:polygon(0 7px,4px 7px,4px 3px,8px 3px,8px 0,calc(100% - 8px) 0,calc(100% - 8px) 3px,calc(100% - 4px) 3px,calc(100% - 4px) 7px,100% 7px,100% calc(100% - 7px),calc(100% - 4px) calc(100% - 7px),calc(100% - 4px) calc(100% - 3px),calc(100% - 8px) calc(100% - 3px),calc(100% - 8px) 100%,8px 100%,8px calc(100% - 3px),4px calc(100% - 3px),4px calc(100% - 7px),0 calc(100% - 7px));--dark:#44202b;--text:#41211b}
#exitRound[open]{animation:drop49 .46s both}
#exitRound::backdrop{background:#24132d80}
#exitRound .sheet50{clip-path:var(--cut);padding:0 18px 18px;background:#fff2cf;box-shadow:inset 0 -6px #42131525}
#exitRound .caption50{background:#ffce3d;margin:0 -18px;padding:11px;border-bottom:4px solid #492128;font:bold 14px Consolas,monospace;letter-spacing:2px}
#exitRound .pic50{margin:16px auto 12px;position:relative;width:fit-content}
#exitRound .pic50 svg{width:64px;height:64px;shape-rendering:crispEdges;animation:pulse49 1.3s steps(5) infinite}
#exitRound .pic50:before,#exitRound .pic50:after{content:"✦";color:#ffbe18;position:absolute;font-size:25px;top:0;left:-36px;animation:star49 1.1s steps(4) alternate infinite}
#exitRound .pic50:after{left:auto;right:-35px;top:35%;animation-delay:-.7s}
#exitRound h2{font-size:23px;line-height:1.14;font-weight:900;letter-spacing:-.7px;margin:8px 0;text-wrap:balance}
#exitRound p{opacity:.8;margin:10px 0 20px;font-size:14px}
#exitRound button{width:100%;font-family:inherit;font-size:15px;font-weight:700;height:48px;padding:0 0 4px;margin:5px 0 0;--face:#fff9e9;--shade:#dac498;--rim:white;border-radius:0}
#exitRound #leave{color:#41211b}#exitRound #resume{--face:#ffc633;--shade:#e48a1a;--rim:#fff28a}
#exitRound button:focus-visible:before{outline:2px dashed #703d1b;outline-offset:-7px}
@keyframes drop49{0%{transform:translateY(-60px) scale(.7);opacity:0}70%{transform:translateY(6px) scale(1.02)}}
@keyframes star49{to{scale:.45;opacity:.5}}@keyframes pulse49{20%,55%{scale:1.15}35%,70%{scale:1}}
@media(max-height:455px){
 #exitRound{width:min(94%,470px)}
 #exitRound .caption50{padding:5px}
 #exitRound .pic50{float:left;width:24%;margin:14px 0}
 #exitRound .pic50:before,#exitRound .pic50:after{display:none}
 #exitRound h2{font-size:19px;margin-top:14px}
 #exitRound p{margin:7px 0}
 #exitRound .choices50{display:grid;grid-template-columns:1.65fr 1fr;gap:7px;clear:both}
 #exitRound button{height:42px}
}
@media(prefers-reduced-motion:reduce){#exitRound[open],#exitRound .pic50 svg,#exitRound .pic50:before,#exitRound .pic50:after{animation:none}}
</style>
<div class="sheet50"><div class="caption50">${tr('ПАУЗА','ҮЗІЛІС')}</div>
<div class="pic50" aria-hidden="true">${view.querySelector('#life svg')?.outerHTML || '♥'}</div>
<h2 id="exitTitle">${tr('Вы точно хотите выйти из игры?', 'Ойыннан шыққыңыз келетініне сенімдісіз бе?')}</h2>
<p>${tr('Забег завершится.','Жүгіру аяқталады.')}</p>
<div class="choices50"><button autofocus class="px" id="resume">▶ ${tr('Продолжить','Жалғастыру')}</button>
<button class="px" id="leave">${tr('Выйти','Шығу')}</button></div></div>`;
  $('#resume').onclick = () => dialog.close();
  $('#leave').onclick = () => {
    dialog.close();
    if(leaveRun)return leaveRun();
    if (pending) {
      clearTimeout(pending.timer);
      pending = null;
    }
    go(0);
    refresh(0);
  };
  RunAudio.pause();
  dialog.showModal();
}
function head() {
  const title = page === 0 && game === -1 && !inRound
    ? `<div class="today">${tr('Сегодня','Бүгін')} · <b>${num(st.today)} / 300</b> ${tr('монет','монета')}${bar(st.today / 3)}</div>`
    : '';
  $('header').innerHTML =
    inRound ? `<button data-act="exit" class="exit">${tr('← Игры','← Ойындар')}</button><span class=chip>${coin}${num(st.money)}</span>` :
    title + '<button data-act="go(1)">' + coin + num(st.money) + '</button>';
  renderWave();
}
let wavePage = 0, waveBox;
function placeWave(slide) {
  const active = $('nav .on'), marker = $('nav .indicator');
  if (!active || !marker || !active.offsetWidth) return;
  const box = {left: active.offsetLeft+'px', top: active.offsetTop+'px',
    width: active.offsetWidth+'px', height: active.offsetHeight+'px'};
  Object.assign(marker.style, box);
  if (slide && waveBox && marker.animate) {
    const dx = active.offsetLeft - parseFloat(waveBox.left);
    const stretch = {left: Math.min(active.offsetLeft,parseFloat(waveBox.left))+'px',
      width: (Math.abs(dx)+active.offsetWidth)+'px', offset:.38};
    marker.animate([waveBox,stretch,box],{duration:530,easing:'cubic-bezier(.22,.78,.25,1)'});
  }
  waveBox = box;
}
addEventListener('resize',()=>placeWave(false));
function renderWave() {
  const nav = $('nav');
  if (nav.hidden) { waveBox = null; return; }
  const changed = page !== wavePage && !matchMedia('(prefers-reduced-motion: reduce)').matches;
  const direction = page >= wavePage ? 1 : -1;
  const focused = nav.contains(document.activeElement);
  nav.innerHTML = [tr('Игры','Ойындар'),tr('Обмен монет','Монета айырбастау'),null,tr('Прогресс','Жетістік')]
    .map((label,i)=>!label?"":`<button aria-label="${label}" aria-pressed="${page===i}" class="${page===i?'on':''}" data-act="go(${i})"><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" fill="none" stroke-linejoin="round" stroke-linecap="round"><path d="${paths[i]}"/></svg><span>${label}</span></button>`)
    .join('')+'<i class="indicator" aria-hidden="true"></i>';
  placeWave(changed);
  if (focused) $('nav .on').focus({preventScroll:true});
  if (changed && view.animate) {
    const ease='cubic-bezier(.22,.78,.25,1)';
    view.animate([{transform:'translateX('+direction*90+'px) scale(.94)',opacity:.18},{transform:'none',opacity:1}],{duration:390,easing:ease});
    $('nav .on svg').animate([{transform:'scale(.72)'},{transform:'scale(1.16) rotate('+direction*8+'deg)'},{transform:'none'}],{duration:460,easing:ease});
    $('nav .on span').animate([{opacity:0},{opacity:0,offset:.28},{opacity:1}],{duration:360,easing:ease});
  }
  wavePage = page;
}
function trainingVortex(hero) {
  const canvas=document.createElement('canvas');
  canvas.width=1032;
  canvas.height=544;
  canvas.setAttribute('aria-hidden','true');
  const c=canvas.getContext('2d'),tau=Math.PI*2;
  if(!c)return;
  c.scale(canvas.width/1728,canvas.height/910);
  let t=0,boost=-2;
const chef=new Image();
const parts=[[791, 604, [767, 544, 795, 690, 838, 660, 918, 492, 1041, 432, 1050, 170, 800, 205, 798, 458]], [532, 990, [464, 986, 508, 1000, 614, 1010, 554, 1254, 309, 1254, 335, 1090]], [795, 950, [724, 977, 778, 930, 824, 882, 861, 880, 892, 891, 1040, 805, 1070, 1100, 831, 1132]], [627, 627, [187, 0, 790, 0, 775, 270, 724, 316, 780, 537, 810, 678, 846, 798, 893, 890, 855, 895, 826, 913, 788, 955, 745, 988, 661, 1030, 590, 1026, 521, 1018, 463, 1003, 375, 976, 460, 796, 481, 757, 493, 746, 498, 711, 486, 686, 466, 661, 390, 394, 186, 375]], [478, 711, [56, 384, 399, 396, 424, 646, 470, 666, 496, 675, 511, 700, 510, 734, 499, 756, 473, 771, 157, 790]]].map(([px,py,points])=>{
 const path=new Path2D();
 for(let i=0;i<points.length;i+=2)path.lineTo(points[i],points[i+1]);
 path.closePath();return {px,py,path}
});
function wave(x,y,angle,phase){
 c.save();c.translate(x,y);c.rotate(angle);c.scale(.53,.53);c.translate(-627,-627);
 const stride=Math.sin(phase),angles=[.29*Math.sin(phase*2),-.32*stride,.36*stride,0,.17*Math.sin(phase+.55)];
 parts.forEach(({px,py,path},i)=>{
  c.save();c.translate(px,py);c.rotate(angles[i]);c.translate(-px,-py);
  c.clip(path);c.drawImage(chef,0,0,1254,1254);c.restore()
 });
 c.restore()
}
function coin(x,y,k,h,a){
 c.save();c.translate(x,y);c.rotate(a);c.scale(k,h);
 const gold=c.createLinearGradient(-90,-90,75,92);
 gold.addColorStop(0,'#ffe68a');gold.addColorStop(.35,'#fff5b5');gold.addColorStop(.68,'#ef9b00');gold.addColorStop(1,'#ffd547');
 c.lineWidth=10;c.strokeStyle='#e68a05';c.fillStyle=gold;
 c.beginPath();c.arc(0,0,101,0,tau);c.fill();c.stroke();
 c.beginPath();c.arc(0,0,82,0,tau);c.strokeStyle='#ffeb91';c.stroke();
 c.font='bold 130px sans-serif';c.textAlign='center';c.fillStyle='#ba6603';c.fillText('Б',0,46);c.restore()
}
const arc=x=>x>=0&&x<=1?4*x*(1-x):0
function draw(){
 c.clearRect(0,0,1728,910)
 c.save();c.translate(1220,460);c.rotate(t*.05);c.fillStyle='#fff7ba36'
 for(let i=0;i<24;i++){c.rotate(tau/24);c.beginPath();c.moveTo(0,0);c.lineTo(1600,0);c.lineTo(1600,140);c.fill()}c.restore()

 let u=(t/2.65)%1,a=u*tau,j=arc(u/.45)+.66*arc((u-.48)/.34),extra=arc((t-boost)/.72)
 let x=1220+25*Math.sin(a),y=492-128*j-72*extra*(1-.8*j),rot=.3*Math.sin(2*a)
 let shadow=c.createRadialGradient(0,0,0,0,0,1);shadow.addColorStop(0,'#86300088');shadow.addColorStop(1,'#9a430000')
 c.save();c.translate(x,830);c.scale(270-90*j,36-13*j);c.fillStyle=shadow;c.fillRect(-1,-1,2,2);c.restore()
 let front=[]

 for(let i=0;i<7;i++){
 const p=i/7,q=p*tau+a,f=(p+u)%1
 let X,Y,k,z
{let f=(p+u)%1;X=1210+375*Math.cos(q*2);Y=800-700*f;k=.65*Math.sin(Math.PI*f);z=Math.sin(q*2)}
X=Math.max(865,X);if(Math.abs(X-x)<240&&Y>y-170&&Y<y+145)z=-1
 const paint=()=>coin(X,Y,k*(.16+.84*Math.abs(Math.cos(4*t+i))),k,q*.6+t)
 if(z>0)front.push(paint);else paint()
 }
 wave(x+35,y,.12*Math.sin(2*a),a*3);front.forEach(fn=>fn())
 for(let i=0;i<9;i++){let v=t*2+i*4,r=9+10*Math.sin(v),xx=1200+417*Math.cos(i*2.4),yy=442+335*Math.sin(i*2.4);c.fillStyle='white';c.beginPath();for(let n=0;n<8;n++){let d=n%2?r*.27:r;c.lineTo(xx+d*Math.cos(n*tau/8),yy+d*1.4*Math.sin(n*tau/8))}c.fill()}
}

  const motion=matchMedia('(prefers-reduced-motion: reduce)');
  let startTime,last=-Infinity;
  function frame(now){
    if(!hero.isConnected)return;
    if(startTime===undefined)startTime=now;
    if(now-last>=30){
      last=now;
      t=(now-startTime)*0.0005;
      draw();
      if(!canvas.parentNode)hero.prepend(canvas);
    }
    if(!motion.matches) requestAnimationFrame(frame);
  }
  hero.addEventListener('click',e=>{
    if(!motion.matches && !e.target.closest('button'))boost=t;
  });
  chef.onload=()=>requestAnimationFrame(frame);
  chef.src='welcome-chef.png';

}

function show(s, playing = false) { rankObserver?.disconnect();
  if (playing !== inRound) {
    inRound = playing;
    if (!playing) $('#exitRound').close();
    const signal = JSON.stringify({action:'roundVisibility',active:playing});
    if (window.BulkaPlay) BulkaPlay.postMessage(signal);
    else if (parent !== window) parent.postMessage('play:' + signal, location.origin);
  }
  $('nav').hidden = playing;
  view.classList.toggle('memory', playing && game === 3);
  head();
  view.innerHTML = '<article>' + s + '</article>';
  const progressCard=view.querySelector('.toastCard');
  if(progressCard)trainingVortex(progressCard);


  view.scrollTop = 0;
}
function bar(n) {
  return '<div class=bar><i style="width:' + Math.min(100, n) + '%"></i></div>';
}
function go(i) {
  stopRun();
  if(i!==2 || page!==2)prizeHistory=false;
  session++;
  game = -1;
  page = i;
  modal.innerHTML = '';
  if(i===0)lobby();
  if (i === 1) exchange();
  if (i === 2) go(1);
  if(i===3)playerProgress();
}
const level=x=>Math.floor(x/300)+1
let limitFrom=null;
function limitCard(){
 const cup='<svg viewBox="0 0 320 156"><defs><linearGradient id=capGold><stop stop-color="#e9900b"/><stop offset=".32" stop-color="#fff7aa"/><stop offset=".7" stop-color="#ffbe10"/><stop offset="1" stop-color="#cf6800"/></linearGradient></defs><ellipse cx="160" cy="146" rx="55" ry="6" fill="#ae600532"/><g class=lift><path fill="none" stroke="#e58a00" stroke-width="10" d="M122 34H91Q92 81 140 81M198 34H229Q228 81 180 81"/><path fill="url(#capGold)" stroke="#e9910d" stroke-width="2" d="M114 19H206Q203 87 168 94V112L187 125H133L152 112V94Q117 87 114 19"/><rect x="110" y="15" width="100" height="10" rx="5" fill="url(#capGold)"/><rect x="127" y="122" width="66" height="22" rx="6" fill="#562711"/><rect x="141" y="127" width="38" height="11" rx="3" fill="#ffcd42"/><path fill="#b45d00" d="M160 33l7 14 16 2-12 12 3 16-14-8-14 8 3-16-12-12 16-2Z"/></g></svg>';
 const stars=[0,1,2,3,4,5].map((x)=>'<i style="left:'+[11,23,15,77,86,72][x]+'%;top:'+[25,8,65,17,49,68][x]+'%;animation-delay:'+x*.12+'s">✦</i>').join('')
 return '<div class="cap"><div class=capart>'+cup+stars+'</div><div class=capscore><strong class=capnum>300</strong> / 300</div><div class=capline><div></div></div><h3>'+tr('Лимит дня достигнут!','Күндік шекке жеттіңіз!')+'</h3><p>'+tr('Сегодня вы собрали 300 монет. Снова зарабатывать их можно завтра.','Бүгін 300 монета жинадыңыз. Ертең тағы монета жинай аласыз.')+'</p><button data-act="go(1)">'+tr('Выбрать подарок','Сыйлық таңдау')+' →</button></div>';
}
function animateLimit(){
 const from=limitFrom;
 limitFrom=null;
 if(from===null || matchMedia('(prefers-reduced-motion: reduce)').matches)return;
 const count=view.querySelector('.capnum'),fill=view.querySelector('.capline div'),begin=performance.now();
 function tick(now){
  if(!count.isConnected)return;
  const value=Math.round(from+(300-from)*Math.min(1,Math.max(0,(now-begin)/1050)));
  count.textContent=value;
  fill.style.width=value/3+'%';
  if(value<300)requestAnimationFrame(tick);
 }
 tick(begin);
}
function playerProgress(){
 if(Number(st.played)===0 && !Number(st.won) && !Number(st.today)){
   show('<div class=pg><h2>'+tr('Мой прогресс','Жетістіктерім')+'</h2><div class="zcard z4"><svg viewBox="0 0 320 200"><circle cx="57" cy="55" r="22" fill="#ed8a21"/><ellipse cx="57" cy="55" rx="35" ry="8" transform="rotate(-24 57 55)" stroke="#fff6d8" stroke-width="4" fill="none"/><g class=jet><g transform="translate(160 95) rotate(30)"><path fill="#ff7615" d="M-16 39Q-20 70 0 98Q20 70 16 39"/><path fill="#cc6015" d="M-25 0Q-57 17-50 58L0 30 50 58Q57 17 25 0"/><path fill="#fffaf1" d="M-25 45Q-48-26 0-77Q48-26 25 45Z"/><path fill="#b54b13" d="M-24-41Q-16-62 0-77Q16-62 24-41Z"/><circle r="17" fill="#ffce44" stroke="#613014" stroke-width="6"/></g></g><path class=shine fill="white" d="M73 44l4 10 10 4-10 4-4 10-4-10-10-4 10-4ZM267 121l6 15 15 6-15 6-6 15-6-15-15-6 15-6Z"/></svg><h3>'+tr('Готовы к старту?','Ұшуға дайынсыз ба?')+'</h3><p>'+tr('Сыграйте первый раунд, чтобы увидеть здесь свои результаты.','Нәтижеңізді көру үшін алғашқы ойынды ойнаңыз.')+'</p><button data-act="start(0)">'+tr('Начать игру','Ойынды бастау')+' →</button></div></div>');
   return;
 }
 const l=level(st.xp),d=st.xp%300,day=st.today
 const lv=tr('Уровень ','Деңгей ')+l
 const next=tr('До уровня '+(l+1)+' · ',(l+1)+'-деңгейге дейін · ')+(300-d)+' XP'
 const track=n=>'<div class=track><i data-track="'+n+'"></i></div>'
 const daily='<div class=card><div class=line><b>'+tr('Сегодня','Бүгін')+'</b><b>'+day+' / 300 Б</b></div>'+track(day)+'<small>'+(day>=300?tr('Дневной лимит достигнут','Күндік шекке жеттіңіз'):tr('Ещё можно заработать ','Тағы жинауға болады · ')+(300-day)+' Б')+'</small></div>'
 const stats='<div class=stats>'+[tr('Раунды','Кезеңдер'),tr('Заработано','Жиналды'),tr('Монеты','Монеталар')].map((n,i)=>'<div><b>'+[num(st.played),num(st.won)+' Б',num(st.money)][i]+'</b><small>'+n+'</small></div>').join('')+'</div>'
 const main='<div class="card toastCard"><div class=lead>'+lv+'</div><small>'+d+' / 300 XP</small>'+track(d)+'</div><div class="card line"><b>'+next+'</b>'+coin+'</div>'+stats+daily
 show('<div class="pg"><h2>'+tr('Мой прогресс','Жетістіктерім')+'</h2>'+(day>=300?limitCard()+stats:main)+
   '<button class="start" data-act="go(0)">'+tr('Продолжить играть','Ойынды жалғастыру')+' →</button></div>');
 if(day>=300)animateLimit();
 const animate=!matchMedia('(prefers-reduced-motion: reduce)').matches;
 view.querySelectorAll('[data-track]').forEach(el=>{
   const width=Math.min(100,Number(el.dataset.track)/3)+'%';
   el.style.width=width;
   if(animate && el.animate)el.animate([{width:'0%'},{width}],{duration:820,easing:'ease-out'});
 });
 if(animate && levelUpPending)party();
 levelUpPending=false;
}
function popup(s) {
  modal.innerHTML =
    '<div class="panel center">' + s + tr('<button class=full data-act="close">Закрыть</button></div>', '<button class=full data-act="close">Жабу</button></div>');
}
function party() {
  for (let i = 0; i < 24; i++) {
    let x = document.createElement('i');
    x.className = 'conf';
    x.style.cssText =
      'left:' +
      Math.random() * 98 +
      '%;background:' +
      ['#fa5', '#79c', '#fc3', '#e58'][i % 4] +
      ';animation-delay:' +
      Math.random() * 0.4 +
      's';
    main.append(x);
    setTimeout(() => x.remove(), 2100);
  }
}
function showLevelUp(before,after){
 const old=level(before),current=level(after);
 const art='<div class=rays></div><div class=medal><svg viewBox="0 0 140 70"><path d="M20 58L6 11 45 31 70 3 95 31 134 11 120 58Z" fill="#ffce45" stroke="#8b4709" stroke-width="5" stroke-linejoin="round"/><path stroke="#fff5a3" stroke-width="5" d="M25 48H115"/></svg></div>';
 const r=document.createElement('dialog');
 r.id='rise';r.className='r0';r.setAttribute('aria-labelledby','riseTitle');
  r.innerHTML='<div class=riseBox><div class=scene>'+art+Array.from({length:8},(_,i)=>'<i style="left:'+ [12,23,7,26,80,91,75,87][i]+'%;top:'+ [25,6,64,83,14,48,76,87][i]+'%;animation-delay:'+i*.12+'s">✦</i>').join('')+'</div><div class=riseInfo><div class=caption></div><h2 id=riseTitle></h2><div class=readout><b></b><strong>+'+(after-before)+' XP</strong></div><div class=rail><div></div></div><p></p><button id=toProgress>'+tr('Мой прогресс','Жетістіктерім')+' →</button><button id=again>'+tr('К результату','Нәтижеге')+'</button></div></div>'
 main.append(r);
 const get=s=>r.querySelector(s);
 const medal=get('.medal'),digits=document.createTextNode(old);
 medal.append(digits);
 medal.style.setProperty('--digits',(155/String(current).length)+'px');
 r.onclose=()=>r.remove();
 get('#again').onclick=()=>r.close();
 get('#toProgress').onclick=()=>{r.close();go(3)};
 r.showModal();
 const begin=performance.now(),reduced=matchMedia('(prefers-reduced-motion: reduce)').matches;
 function step(now){
  if(!r.open)return;
  const time=reduced?1800:now-begin,done=time>=1100;
  const start=before%300;
  const xp=done?Math.round(after%300*Math.min(1,(time-1100)/700)):start+Math.round((300-start)*Math.min(1,Math.max(0,(time-240)/620)));
  if(done){r.classList.add('achieved');digits.data=String(current)}
  const n=done?current:old;
  get('.caption').textContent=done?tr('Новый уровень!','Жаңа деңгей!'):tr('Раунд завершён','Кезең аяқталды');
  get('h2').textContent=tr('Уровень '+n,n+'-деңгей');
  get('.readout b').textContent=xp+' / 300 XP';
  get('.rail div').style.width=xp/3+'%';
  get('p').textContent=tr('До уровня '+(n+1)+' · ',(n+1)+'-деңгейге дейін · ')+(300-xp)+' XP';
  if(time<1800)requestAnimationFrame(step);
 }
 step(begin);
}


setLanguage('ru');
refresh();

document.addEventListener('click', (e) => {
  if (e.target.closest('[data-act="exit"]')) return requestGameExit();
  if (pending || (!st && e.target.dataset.act !== 'reload')) return;
  const b = e.target.closest('button[data-act]');
  if (!b) return;
  const a = b.dataset.act;
  if (a === 'close') {
    modal.innerHTML = '';
    return;
  }
  
  if (a === 'reload') return refresh(page);
  const m = /^(start|gift|buy|go)\((\d*)(?:,this)?\)$/.exec(a);
  if (m) ({ start, gift, buy, go })[m[1]](+m[2], b);
});




function goldFinish(m,prev,c,k,pay,oldRank){
 const cup=`<svg class=cup viewBox="0 0 240 182">
<defs><linearGradient id=g><stop stop-color="#b75305"/><stop offset=".12" stop-color="#ffba1c"/><stop offset=".34" stop-color="#fff59b"/><stop offset=".6" stop-color="#ffc627"/><stop offset=".88" stop-color="#f08b03"/><stop offset="1" stop-color="#9a4307"/></linearGradient><linearGradient id=d x2="0" y2="1"><stop stop-color="#fffaa9"/><stop offset=".38" stop-color="#ffcb29"/><stop offset="1" stop-color="#f57900"/></linearGradient></defs>
<ellipse cx="120" cy="169" rx="73" ry="7" fill="#af4900" opacity=".16"/>
<path d="M69 38H37Q24 89 94 96M171 38H203Q216 89 146 96" fill="none" stroke="#af5100" stroke-width="14"/><path d="M69 36H37Q24 87 94 94M171 36H203Q216 87 146 94" fill="none" stroke="url(#d)" stroke-width="10"/>
<path fill="url(#g)" stroke="#ab540b" stroke-width="2" d="M108 97H132Q126 131 151 137H89Q114 131 108 97Z"/>
<rect x="80" y="135" width="80" height="12" rx="5" fill="url(#g)"/><path d="M77 143H163L171 164H69Z" fill="#683014" stroke="#442211" stroke-width="3"/><rect x="90" y="147" width="60" height="13" rx="2" fill="url(#g)"/><rect x="64" y="161" width="112" height="8" rx="4" fill="#391b13"/>
<path d="M62 24H178Q174 111 120 115Q66 111 62 24Z" fill="url(#g)" stroke="#b65a03" stroke-width="2"/>
<rect x="55" y="16" width="130" height="15" rx="7" fill="url(#g)" stroke="#c56807" stroke-width="2"/><path d="M63 19H176M73 39Q75 63 84 73" fill="none" stroke="#fffbd6" stroke-width="5" stroke-linecap="round"/>
<circle cx="120" cy="68" r="30" fill="url(#d)" stroke="#d47a09" stroke-width="3"/><circle cx="120" cy="68" r="24" fill="#ffca22" stroke="#fff187" stroke-width="2"/><text x="120" y="81" text-anchor="middle" font-size="36" font-family="Arial" font-weight="900" fill="#984206">Б</text><path fill="white" d="M59 2L63 16 77 20 63 24 59 38 55 24 41 20 55 16Z M179 70L182 80 192 83 182 86 179 96 176 86 166 83 176 80Z"/>
</svg>`; const sparks=Array.from({length:14},(_,i)=>`<i class=spark style="top:${i*29%67}%;left:${(i%2?76:4)+i*7%18}%;animation-delay:-${i*.17}s">✦</i>`).join('');
 const {rank,profile={},player}=st.ranking||{};
 const avatar=/^kz_(fe)?male_0[1-6]$/.test(profile.avatar)?profile.avatar:'kz_'+(player%2?'female':'male')+'_0'+(1+(player||0)%6);
 show(`<style>
 .gf{display:grid;gap:10px;text-align:center;color:#402214}
 .gf .sun{background:radial-gradient(#fff8a4,transparent 58%),linear-gradient(145deg,#ffb307,#ffdc70);border-radius:23px;position:relative;overflow:hidden;padding:10px;isolation:isolate}
 .gf .sun:before{content:"";position:absolute;inset:-150%;background:repeating-conic-gradient(#fff4 0deg 8deg,transparent 8deg 18deg);animation:gfspin 35s linear infinite;z-index:-1}
 .gf .spark{position:absolute;color:white;font-size:21px;animation:gft 1.4s infinite alternate}
 .gf .cup{display:block;margin:auto;height:clamp(88px,19dvh,166px);animation:gfin .75s both,gff 3s .8s infinite}
 .gf strong{display:block;font-size:46px;font-weight:900;line-height:1.18}
 .gf small{display:block;font-size:12px;color:#73452a}
 .gf .summary{display:grid;gap:9px}
 .gf .counts,.gf .place{display:flex;align-items:center;border-radius:18px;background:white;padding:14px 8px;text-align:left}
 .gf .counts>div{width:50%;padding:0 6px;font-weight:850;font-size:20px}
 .gf .counts>div+div{border-left:1px solid #f3e7d7}
 .gf .place{background:#ffedbd;gap:9px;width:100%}
 .gf img{width:38px;height:38px;border-radius:50%}
 .gf .place b{margin-left:auto;white-space:nowrap;font-size:19px}
 .gf .cta{width:100%;background:#ffca39;color:#382012;border-radius:17px;padding:13px}
 .gf .counts,.gf .place{animation:gfin .45s .24s both}
 .gf .place{animation-delay:.42s}
 @keyframes gfin{0%{opacity:0;transform:scale(.6)}70%{transform:scale(1.06)}100%{opacity:1;transform:scale(1)}}
 @keyframes gfspin{to{transform:rotate(360deg)}}@keyframes gft{to{opacity:.25;transform:scale(.45)}}@keyframes gff{50%{transform:translateY(-5px) rotate(4deg)}}
 @media(orientation:landscape) and (max-height:560px){.gf{grid-template-columns:1fr 1.2fr;align-items:center}.gf .cup{height:75px}.gf strong{font-size:32px}.gf .summary{gap:4px}.gf .counts,.gf .place,.gf .cta{padding:6px}}
 @media(prefers-reduced-motion:reduce){.gf *,.gf .sun:before{animation:none!important}}
 </style><section class=gf><div class=sun>${sparks+cup}<b>${m>prev?tr('Новый рекорд!','Жаңа рекорд!'):tr('Забег завершён','Жүгіру аяқталды')}</b><strong><span>${num(m)}</span> м</strong><small>${m>prev?tr('Было','Бұрын')+' '+num(prev)+' м · +'+num(m-prev):tr('Личный рекорд','Жеке рекорд')+' '+num(prev)} м</small></div>
 <div class=summary><div class=counts><div>${coin} ${num(c)}<small>${tr('Монет собрано','Жиналған монета')}</small></div><div><svg width="24" height="18" viewBox="0 0 12 9"><path fill="#632030" d="M0 3h2V1h2V0h4v1h2v2h2v5h-2v1H8V7H4v2H2V8H0z"/><path fill="#ff5360" d="M1 4h2V2h6v2h2v2H1z"/><path fill="white" d="M3 3h2v2H3zm4 0h2v2H7z"/></svg> ${num(k)}<small>${tr('Врагов побеждено','Жеңілген жаулар')}</small></div></div>
 <button class=place><img alt="" src="../avatars/${avatar}.webp"><span>${tr('Место в рейтинге','Рейтингтегі орын')}${rank&&oldRank>rank?'<small>'+tr('Подъём с '+oldRank+'-го места',oldRank+'-орыннан көтерілдіңіз')+'</small>':''}</span><b>${rank?'№ '+rank:'—'} ›</b></button>
 <div>${tr('Начислено за забег','Жүгіру үшін есептелді')} <b>+${num(pay)}</b> ${coin}${st.today>=300?'<small>'+tr('Дневной лимит достигнут','Күндік шекке жеттіңіз')+'</small>':''}</div>
 <button class=cta data-act="start(1)">${tr('Ещё забег','Тағы жүгіру')} →</button></div></section>`);
 view.querySelector('.gf .place').onclick=()=>{go(0);view.querySelector('.arena')?.scrollIntoView({block:'start'})};
 const el=view.querySelector('.gf strong span'),t=performance.now();
 if(!matchMedia('(prefers-reduced-motion:reduce)').matches)requestAnimationFrame(function step(now){
 if(!el.isConnected)return;
 const q=Math.min(1,Math.max(0,(now-t)/950));el.textContent=num(Math.round(m*(1-(1-q)**3)));if(q<1)requestAnimationFrame(step);
 });
}