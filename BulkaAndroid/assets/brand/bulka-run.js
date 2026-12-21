// Shared 60 Hz simulation. Inputs: jump 4, flour 8.
const BakeryRun = (() => {
  const courses = [
    'acbacbaca', 'cbdbaceabc', 'bfeadcbdfca', 'edfgbcadgbcf', 'gfdehgcbdeghca', 'hgefhgdcbfghecdj'
  ];
  const maxTicks = 60*300;
  const speed = level => 1.8 * (1 + (level-1)/10);
  function create(level, seed=0) {
    const layout = courses[level-1];
    const s = {level, tick:0, keys:0, coins:[], foes:[], ledges:[], traps:[], shots:[],
      peak:38, x:38, y:0, vx:speed(level), vy:0, face:1, hp:3, grace:0, ground:5, buffer:0, reload:0,
      collected:0, beaten:0, checkpoint:38, end:192+layout.length*224, events:[]};
    function floor(x,w,y=0){s.ledges.push({x,w,y})}
    function line(x,y,n){for(let j=0;j<n;j++)s.coins.push({x:x+j*17,y})}
    function bug(x,w,fly=false){
      const speed=.48+level*.105;
      s.foes.push({x:x+(seed%11),left:x,right:x+w,v:speed,y:fly?-45:0,fly});
    }
    floor(-50,194); line(78,-15,3);
    for(let [i,c] of [...layout].entries()){
      const x=144+i*224;
      const gap=({b:42,d:52,f:56,g:62,h:67,j:74})[c]||0;
      if(gap){floor(x,92);floor(x+92+gap,132-gap)}
      else floor(x,224);
      if('ace'.includes(c)){
        floor(x+32,54,-40);floor(x+111,60,-77);
        line(x+41,-55,3);line(x+123,-92,3);
        bug(x+87,90);
        if(c==='e')bug(x+82,90,true);
        if(c==='c')s.traps.push(x+46);
      }else{
        line(x+26,-15,3);line(x+98,-53,3);
        if('dfgj'.includes(c))bug(x+16,38,c==='f');
        if('ghj'.includes(c))bug(x+135,57,true);
        if('fhj'.includes(c))s.traps.push(x+208);
        if('hj'.includes(c))floor(x+36,42,-42);
      }
    }
    floor(s.end-48,200);line(s.end-34,-16,2);
    return s;
  }
  function tick(s,k){
    if(s.done)return;
    s.events.length=0;
    const emit=(kind,x,y,sound=kind)=>s.events.push({kind,x,y,sound});
    if(s.grace)s.grace--;
    if(s.reload)s.reload--;
    if(k&4 && !(s.keys&4))s.buffer=7;
    if(s.buffer && s.ground){
      s.vy=-6.35;s.ground=s.buffer=0;emit('jump',s.x,s.y);
    }
    if(s.buffer)s.buffer--;
    if(s.ground)s.ground--;
    if(k&8 && !s.reload){
      s.shots.push({x:s.x,y:s.y-13,v:4*s.face});
      s.reload=36;
    }
    s.keys=k;
    const last=s.y;
    s.x=Math.max(10,s.x+s.vx);
    s.vy=Math.min(s.vy+.29,9);
    s.y+=s.vy;
    for(const p of s.ledges){
      if(s.x>=p.x-3&&s.x<=p.x+p.w+3&&last<=p.y&&s.y>=p.y){
        s.y=p.y;s.vy=0;s.ground=5;
      }
    }
    if(s.y===0 && s.x>=144+224*Math.floor((s.end-192)/448))s.checkpoint=144+224*Math.floor((s.end-192)/448);
    function hurt(fall,sound='hit'){
      if(!fall && s.grace)return;
      s.hp--;s.grace=95;s.vy=-4;s.ground=0;
      if(fall){s.x=s.checkpoint;s.y=-32;s.vy=0}
      emit('hit',s.x,s.y-14,sound);
    }
    s.peak=Math.max(s.peak,s.x);
    if(s.y>58)hurt(true,'fall');
    for(const x of s.traps)if(Math.abs(x-s.x)<12&&s.y>-9&&s.y<12)hurt(false,'spike');
    for(const a of s.shots)a.x+=a.v;
    for(const e of s.foes){
      if(e.dead)continue;
      e.x+=e.v;
      if(e.x<e.left||e.x>e.right)e.v*=-1;
      if(e.fly)e.y=-35+Math.abs(s.tick%100-50)*.48;
      const hit=s.shots.find(a=>!a.used&&Math.abs(a.x-e.x)<12&&Math.abs(a.y-e.y+8)<12);
      const near=Math.abs(s.x-e.x)<14 && s.y>e.y-15 && s.y<e.y+24;
      if(hit || (near && last<=e.y-10 && s.vy>0)){
        if(hit)hit.used=true;
        else {s.vy=-5.3;s.ground=0}
        e.dead=true;s.beaten++;emit('foe',e.x,e.y-8,hit?'flourHit':'stomp');
      }else if(near)hurt(false);
    }
    s.shots=s.shots.filter(a=>!a.used&&Math.abs(a.x-s.x)<155);
    for(const c of s.coins){
      if(!c.taken && Math.abs(s.x-c.x)<12 && Math.abs(s.y-12-c.y)<19){
        c.taken=true;s.collected++;emit('coin',c.x,c.y);
      }
    }
    s.tick++;
    if(!s.hp||s.tick>=maxTicks)s.done='lost';
    else if(s.x>=s.end)s.done='won';
  }
  function replay(level,seed,log,elapsed,carry){
    if(!Array.isArray(log)||log.length>1600)return;
    const s=create(level,seed);
    if(carry) s.hp=carry.hp;
    const limit=carry?.stopAt??maxTicks;
    if(!Number.isInteger(limit)||limit<1||limit>maxTicks)return;
    let prev=-1;
    for(const code of log){
      if(!Number.isInteger(code)||code<0||code>=16*maxTicks)return;
      const t=code>>4;
      if(t>=limit||t<=prev||t*1000/60>elapsed+500)return;
      while(s.tick<t&&!s.done)tick(s,s.keys);
      if(s.done)return;
      tick(s,code&15);prev=t;
    }
    while(!s.done && s.tick<limit && s.tick*1000/60<=elapsed+500)tick(s,s.keys);
    if(carry) {
      carry.hp=s.hp;carry.ticks=s.tick;
      carry.distance=s.peak-38;
      carry.picked=s.coins.flatMap((c,i)=>c.taken?[i]:[]);
      carry.bonus=15+s.beaten*4;
      carry.ended=s.done==='lost'||(!s.done&&s.tick===limit&&carry.stopAt!=null);
    }
    if(s.done==='won')return Math.min(150,15+s.collected*3+s.beaten*4);
  }
  return {speed,create,tick,replay,count:courses.length,maxTicks};
})();
if(typeof module!=='undefined')module.exports=BakeryRun;



