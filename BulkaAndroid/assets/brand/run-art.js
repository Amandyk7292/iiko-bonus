// All coordinates in world pixels. A separate parallax camera keeps input deterministic.
function runCoastPhase(meters){
 const segment=Math.floor(meters/500),index=segment%5;
 // At running speed, 30 metres takes about 1.1–1.7 s.
 const u=segment===0?1:Math.min(1,(meters-segment*500)/30);
 return {index,blend:u*u*(3-2*u)};
}
function runPainter(canvas,n){
 let c=canvas.getContext('2d'),blendCanvas;
 const W=canvas.width,H=canvas.height,grass='#78cd49',leaf='#248550';
 const round=Math.round;
 function r(x,y,w,h,k){c.fillStyle=k;c.fillRect(round(x),round(y),round(w),round(h))}
 function oval(x,y,w,h,k){
   for(let i=-h;i<=h;i++){const d=round(w*Math.sqrt(1-i*i/(h*h)));r(x-d,y+i,2*d+1,1,k)}
 }
 const ink='#452134',white='#fffcdf';
function enemyPixels(fly,t){
 const dark='#321a32',white='#fffde5', [lit,mid,low]=(fly?'fff795 ffc420 e67219':'ffae65 ff4939 b31942').split(' ').map(v=>'#'+v);
 let pixels=new Map(),wave=Math.sin(t*.24),step=Math.round(wave*1.5),bob=+(wave>0),blink=t%145>139;
 function box(x,y,w,h,k){for(let a=0;a<w;a++)for(let b=0;b<h;b++)pixels.set((y+b+30)*100+x+a+40,k)}
 function pair(x,y,w,h,k){box(x,y,w,h,k);box(-x-w,y,w,h,k)}
 if(fly){
 let up=Math.round(3*Math.sin(t*.58));
 pair(5,-13+up,6,4,'#a8e7fb');pair(7,-14+up,4,3,white);pair(5,-11,3,3,white)}
 if(!fly)for(let d of [-1,1])box(d*4-2+step,-3-(d*step>0?1:0),4,2,dark)
 const y=-8-bob;
 if(!fly){
 pair(6,y,3,2,low);pair(8,y-3-step,4,5,mid);pair(8,y-4-step,1,3,lit);pair(11,y-5-step-bob,1,3,lit);pair(9,y-2-step,3,1,low)
 }
 const widths=fly?[4,6,7,7,7,7,7,6,4]:[5,6,7,7,7,7,7,6,4];
 widths.forEach((w,j)=>box(-w,y-4+j,w*2,1,j===0?lit:j>=7?low:mid))
 if(!fly)pair(3,y-6,2,3,mid)
 if(fly){box(-6,y+2,12,2,dark);pair(3,y-6,1,2,dark);pair(4,y-7,2,2,mid)}
 box(-4,y-3,2,1,lit)
 if(!blink){pair(1,y-1,4,3,white);box(-4,y-1,2,3,dark);box(1,y-1,2,3,dark)}
 else pair(1,y,4,1,dark)
 pair(1,y-2,2,1,dark);pair(3,y-3,2,1,dark)
 box(-2,y+2,4,1,dark);if(!fly)box(-2,y+3,1,1,white)
 const out=new Map()
 for(let p of pixels.keys())for(let d of [1,-1,100,-100])if(!pixels.has(p+d))out.set(p+d,dark)
 for(let [p,k] of pixels)out.set(p,k)
 return Array.from(out,([p,k])=>[p%100-40,Math.floor(p/100)-30,k])
}
 const fx=[];
 // Split the enemy sprite once. Particle positions follow the simulation clock.
 const frames=new Map();
 function foeFrame(fly,t){
  const frame=reduced?0:Math.floor(t)%145;
  const key=frame+(fly?145:0);
  if(!frames.has(key))frames.set(key,enemyPixels(fly,frame));
  return frames.get(key);
 }
 const flourColors=['#efac6a','#fffdf2','#fff6d7','#ffffff'];
 const reduced=window.matchMedia('(prefers-reduced-motion: reduce)').matches;
 const fragments=[false,true].map(fly=>foeFrame(fly,0).map(([u,y,color],j)=>{
  const v=y+8,q=(j*37%101)/101,angle=Math.atan2(v,u)+.75*(q-.5),speed=13+34*q;
  return {u,v,j,q,vx:Math.cos(angle)*speed,vy:Math.sin(angle)*speed,color};
 }));
 function scatterFoe(f,age,cam,base){
  const x=f.x-cam,y=base+f.y,t=age/49,flour=f.sound==='flourHit';
  if(x< -64||x>W+64)return;
  const ease=1-(1-t)**3;
  function dot(dx,dy,w,color){r(x+dx-w/2,y+dy-w/2,w,w,color)}
  c.save();
  if(t<.095){
   for(const d of [-8,8]){dot(d,0,8,'#fff2ab');dot(0,d,8,'#fff2ab')}
   dot(0,0,8,'white');
  }
  if(flour){
   c.globalAlpha=Math.max(0,1-t*1.5);
   for(let j=0;j<40;j++){
    const angle=j*Math.PI/20;
    dot(37*ease*Math.cos(angle),27.75*ease*Math.sin(angle),2,'#fff7c6');
   }
  }
  for(const {u,v,j,q,vx,vy,color} of fragments[f.y< -8?1:0]){
   let dx=u+vx*ease,dy=v+vy*ease,size=j%3?2:3,tint=color;
   c.globalAlpha=Math.min(1,Math.max(0,(1-t)*4-q*.85));
   if(flour){
    dx=u+vx*ease*.94+11*t;dy=v+vy*ease*.78-24*t;
    tint=flourColors[j%5]||tint;
    if(j%7===0&&t<.65){size=4;dot(dx,dy,6,'#efcf9d')}
   }else{
    dy+=60*t*t-44*t;
    if(j%9===0)tint='#fffab0';
   }
   const floor=-f.y-1;
   if(dy>floor)dy=floor-(dy-floor)*.47;
   dot(dx,dy,t>.63?1:size,tint);
  }
  c.restore();
 }

 const starRows=['0001000','0011100','1111111','0111110','0011100','0110110','0100010'];
 const starWidths=[0,1,2,3,7,6,5,4,4,4,4];
 function star(x,y,clock,age=-1){
  const edge='#542043',shadow='#b55214',orange='#ff8a05',gold='#ffd733',shine='#fff8a5';
  c.save();c.translate(round(x),round(y));
  function flash(u,v,color,l){
   r(u-l,v,2*l+1,1,color);r(u,v-l,1,2*l+1,color);r(u,v,1,1,'#fff');
  }
  if(age>=0){
   const u=age/34,ease=1-(1-u)**3;
   c.globalAlpha=Math.min(1,3*(1-u));
   if(u<.18)flash(0,0,'#ffffde',round(8*(1-u*5)));
   for(let j=0;j<10;j++){
    const angle=j*Math.PI/5+2*u,radius=4+ease*(9+j%3*3);
    flash(Math.cos(angle)*radius,Math.sin(angle)*radius-7*u,j%3?gold:'#fff',j%3===0?2:0);
   }
   for(const dy of [1,0])starRows.forEach((row,j)=>{
    for(let i=0;i<7;i++)if(row[i]==='1')r(i-3,j-3-16*ease+dy,1,1,dy?edge:'#fffbce');
   });
   c.restore();return;
  }
  const angle=clock*.093,cos=Math.abs(Math.cos(angle)),q=.14+.86*cos;
  const thick=round((1-q)*2),offset=Math.sin(angle*2)>0?thick:-thick;
  for(let j=-7;j<=3;j++){
   const w=round(starWidths[j+7]*q);
   r(-w+offset,j,2*w+1,1,thick&&Math.abs(j)<6?(j%2?shadow:orange):edge);
   r(-w,j,2*w+1,1,edge);
   if(j===3){
    r(-w+1,j,w-1,1,orange);r(1,j,w-1,1,orange);continue;
   }
   if(w&&j>-7)r(-w+1,j,2*w-1,1,j<0?shine:shadow);
   if(w>1&&j>-6)r(-w+2,j,2*w-3,1,j<1?gold:orange);
   if(w>2&&j<2)r(-w+2,j,1,1,shine);
  }
  for(let j=4;j<=7;j++)for(const side of [-1,1]){
   const k=side*round((j-2)*q),w=round((7-j)*q*.7);
   r(k-w,j,2*w+1,1,edge);
   if(w)r(k-w+1,j,2*w-1,1,orange);
  }
  if(q>.56){r(-2,-1,1,3,edge);r(1,-1,1,3,edge);r(-1,2,2,1,shine)}
  if(cos>.97)flash(-4,-5,'#fff',2);
  c.restore();
 }
 function baker(x,y,s,time,z){
  const dark='#341a2b',gold='#ffbf28',purple='#9543c8',cream='#fff5c7';
  const air=!s.ground, fire=s.reload?36-s.reload:100;
  const t=reduced?0:time, stride=Math.sin(t*.32);
  const bob=air?0:round(Math.abs(stride)), kick=fire<10?round(3*(1-fire/10)):0;
  function box(x,y,w,h,color){
   r(x-1,y,w+2,h,dark);r(x,y-1,w,h+2,dark);r(x,y,w,h,color);
  }
  c.save();c.translate(round(x),round(y));c.scale(z*s.face,z);
  for(const d of [-1,1]){
   const u=air?d*5:round(stride*d*4);
   const lift=air?(d===1?(s.vy<0?5:2):1):Math.max(0,round(3*Math.cos(t*.32)*d));
   for(let j=0;j<4;j++)r(u*j/4-1,-6-bob+(4+bob-lift)*j/4,3,3,dark);
   box(u-1,-3-lift,4,2,d===1?'#c05a22':'#813124');r(u+1,-3-lift,2,1,cream);
  }
  c.translate(-kick,-5-bob+(air&&s.vy>0?1:0));
  // Cape
  for(let j=9;j>=0;j--){
   const dy=-7+round(1.3*Math.sin(t*.32+j*.48))+Math.floor(j*.45);
   r(-6-j,dy-1,2,8,dark);r(-6-j,dy,2,6,purple);r(-6-j,dy,1,1,'#fa9cfd');
  }
  box(-6,-17,12,17,'#c05a22');
  r(-5,-17,10,15,'#ffad44');r(-4,-16,8,13,'#ffda81');r(-5,-15,1,11,cream);
  for(let j=0;j<3;j++)r(j*2-3,-14-j,3,1,'#c05a22');
  for(const d of [-1,1]){
   r(d*3,-11,2,t%133>127?1:3,dark);r(d*3-1,-8,2,1,'#ff8356');
  }
  r(0,-8,2,fire<10?2:1,dark);
  if(fire>=10){r(-1,-9,1,1,dark);r(2,-9,1,1,dark)}
  r(-6,-5,12,5,gold);r(-6,-5,12,1,purple);r(-6,-1,12,1,'#ec7715');
  r(-1,-4,3,3,dark);r(0,-3,2,1,gold);
  // Crown
  c.save();c.translate(air&&s.vy<0?-2:0,-17-(air&&s.vy>0?2:0));
  box(-6,-3,12,4,gold);
  for(const j of [-5,0,5]){box(j-1,j?-6:-8,2,j?4:6,gold);r(j-1,j?-6:-8,2,1,'#fffefa')}
  r(-1,-3,3,3,purple);r(0,-3,1,1,'#fffefa');c.restore();
  if(!reduced&&fire<13)for(let j=0;j<13;j++){
   const a=j*2.4,d=fire*.62,size=fire<6?2:1;
   r(6+fire*.9+Math.cos(a)*d,-8+Math.sin(a)*d,size,size,j%3?'#fffefa':cream);
  }
  c.restore();
 }
 function bakery(x,y){
  r(x-27,y-44,54,44,ink);r(x-25,y-42,50,42,'#ffc273');
  r(x-16,y-67,7,23,ink);r(x-16,y-66,5,20,'#d56a40');
  for(let j=0;j<12;j++)r(x-31+j*2,y-42-j*2,62-j*4,3,j%2?'#ae3442':'#e45638');
  r(x-17,y-54,34,12,ink);c.font='bold 10px Georgia';c.fillStyle=white;c.fillText('Bulka',x-14,y-45);
  for(let j=-1;j<2;j++){r(x+j*16-6,y-28,13,j?18:28,ink);r(x+j*16-4,y-26,9,12,'#ffb52d');r(x+j*16-4,y-26,3,12,'#ffee98')}
  for(let j=0;j<10;j++){r(x-30+j*6,y-39,6,9,j%2?'#ff5443':white);r(x-29+j*6,y-30,4,2,j%2?'#ba3240':'#efc0a4')}
 }
 function coast(z,t,cam,base){
  const night=z===4,even=z===3;
  const [top,mid,low,sea,deep,farCity,lit,shade,treeA,treeB,treeC]=[
  ['#398cf0','#71cafa','#ffefce','#3189b9','#83ddd8','#83b4ca','#fff3db','#a1bcc5','#246960','#46a976','#abe582'],
  ['#157fcc','#53d6f1','#fffcdd','#04a6c6','#b1f8de','#81cdd0','#fffbe6','#92c7cf','#15866a','#38b982','#cced6e'],
  ['#718eda','#a5cbf4','#ffe7b6','#428cb1','#8ed5cf','#bc998a','#ffe0ad','#c78467','#4d7870','#86ae72','#e4d67a'],
  ['#654694','#ef7998','#ffd484','#a6699f','#f6a385','#9e6687','#ffbf84','#a45a68','#5b4567','#995773','#f28c69'],
  ['#12163d','#343b8e','#9272bb','#414493','#255582','#534780','#9880c2','#3c3769','#24375b','#285779','#45859a']
  ][z];
  const horizonY=round(H*.44),road=base-9;
  const sc=Math.min(1,H/310),mod=(x,m)=>(x%m+m)%m;
  function grad(y,h,a,b,d){const g=c.createLinearGradient(0,y,0,y+h);g.addColorStop(0,a);if(d)g.addColorStop(.62,b);g.addColorStop(1,d||b);r(0,y,W,h,g)}
  function line(x,y,u,v,color,w=1){const len=Math.max(Math.abs(u-x),Math.abs(v-y),1);for(let m=0;m<=len;m++)r(x+m*(u-x)/len,y+m*(v-y)/len,w,w,color)}
  grad(0,horizonY+1,top,mid,low);
  const sunX=round(W*[.71,.29,.67,W>365?.19:.33,.73][z]-Math.sin(cam*.00045)*9),sunY=round(horizonY*[.73,.69,.68,.91,.61][z]),rad=round((even?31:night?18:15)*sc);
  if(night)for(let j=1;j<110;j++)r((j*293)%W,j*j*17%horizonY,1+(j%11===0),1,Math.sin(t*2+j)>.3?'#fffedf':'#a9adff');
  for(let q=3;q>0;q--)oval(sunX,sunY,rad+q*7,rad+q*7,night?'#bcdaff10':'#fffabb20');
  oval(sunX,sunY,rad,rad,night?'#fffde6':'#ffffc7');
  if(night){oval(sunX+5,sunY-6,4,3,'#ebdfca');oval(sunX-6,sunY+7,3,2,'#ebdfca')}
  for(let j=0;j<Math.ceil(W/65)+3;j++){
   const x=mod(j*109-cam*.09-t*(2+j%3)-30,W+130)-65,y=round(horizonY*(.31+(j*7%11)*.054)),l=round((7+j%3*4)*sc);
   const a=night?'#6765aa':even?'#f497a2':'#c8e7fa',b=night?'#776fc4':even?'#ffceae':'#fffdf3';
   r(x-3*l,y,6*l,3,a);r(x-4*l,y+5,l*2,2,a);
   for(let k=-2;k<3;k++){const h=round(l*(1.3-Math.abs(k)*.37));r(x+k*l,y-h,l+2,h,a);r(x+k*l,y-h,l+2,Math.max(2,h-4),b);r(x+k*l+2,y-h-2,l-2,2,b)}
  }
  if(!night)for(let j=0;j<4;j++){
   let x=mod(t*10+j*17+24-cam*.16,W+90)-15,y=horizonY*.68+Math.sin(j*2)*7+Math.cos(t+j)*2;
   for(let dir of [-1,1])line(x,y,x+dir*4,y+Math.sin(t*5+j)*2-1,'#4e6074')
  }
  const h=horizonY;
  grad(h,road-h+1,sea,deep);
  for(let j=0;j<Math.ceil(W/6);j++){
   let x=j*6,b=round(Math.sin(j*.08+cam*.002)*3+4);
   r(x,h-b,6,b,farCity);r(x,h,6,1,'#ffffff88')
  }
  function tower(x,y,w,hue,side,height){
   const a=y-height;r(x,a,w,height,hue);r(x+w*.68,a,w*.32,height,side);r(x+2,a-2,w-4,2,side);
   for(let k=3;k<height-2;k+=5)for(let f=2;f<w-2;f+=4)r(x+f,a+k,2,2,night&&((f*k+height)%7<3)?'#ffda8d':night?'#6661ac':'#57859e88')
  }
  function city(x){
   const y=h+2;
   for(let j=0;j<10;j++)tower(x+j*16,y,15,night?'#383469':even?'#a36483':'#b2cbd7',night?'#262753':farCity,round(sc*(10+j*17%33)));
   r(x-12,y,184,3,shade);
   if(night)for(let j=0;j<30;j++){r(x+j*5,y,2,1,'#ffcc83');r(x+j*5,y+5,2,3+j*7%27,'#ffad643d')}
  }
  const span=Math.max(340,W+165);
  for(let q=-1;q<=2;q++){
   let x=q*span-mod(cam*.17,span);
   if(z===0||night)city(x-20);
   if(even)city(x+141);
   if(z===0){
    const l=x+26,Ht=round(46*sc),a=h-Ht;
    tower(l,h+4,35,lit,shade,Ht+4);
    for(let k=5;k<Ht;k+=6)r(l-1,a+k,25,1,'#fff7e9');
    r(l+7,a-9,18,9,'#505572');r(l+7,a-6,18,3,'#f1cf98');r(l+9,a-22,14,13,'#e95439');
    r(l+9,a-17,14,4,'#ffe9cf');r(l+6,a-23,20,2,'#3c4654');r(l+11,a-30,10,7,'#ee6442');r(l+12,a-28,8,4,'#fff9ab');
    r(l+8,a-31,16,2,'#793f39');r(l+15,a-37,2,6,'#984936');
   }
   if(z===2){
    for(let u=-20;u<128;u+=3){let height=round(sc*(22+Math.sin(u*.08)*8+(u<38?28:u<72?10:0)+Math.sin(u*2)*2));
     r(x+u,h-height,3,height+8,shade);r(x+u,h-height,3,height*(.4+.3*Math.sin(u*.7)),lit);r(x+u,h-height,3,3,'#fff0c5');r(x+u,h-height+12,3,2,'#a46558aa')}
    for(let k=0;k<13;k++)oval(x+k*11,h+6,10,3+k%4,'#a67564')
   }
   if(even){
    let u=x+186,R=round(36*sc),v=h-R-4;
    for(let dir of [-1,1])line(u,v,u+dir*13,h,'#673957',3);
    for(let j=0;j<16;j++){
     const a=j*Math.PI/8+t*.11,X=u+Math.cos(a)*R,Y=v+Math.sin(a)*R;
     line(u,v,X,Y,'#934761');line(X,Y,u+Math.cos(a+.393)*R,v+Math.sin(a+.393)*R,'#693959',2);
     r(X-2,Y,5,5,'#632c54');r(X-1,Y+1,3,2,'#ffdb7e')
    }oval(u,v,4,4,'#ffe091')
   }
   if(night){
    for(let k=0;k<3;k++)tower(x+10+k*28,h,23,shade,'#222553',round((60-k*14)*sc));
    r(x+21,h-60*sc-13,1,14,'#28255a');r(x+20,h-60*sc-14,3,2,'#ff8892')
   }
  }
  for(let j=0;j<Math.ceil(W*.7);j++){
   const k=mod(j*47,round(H*.72)-h-15)+5,u=mod(j*73+t*(3+j%4)-cam*(.12+k*.001),W);
   r(u,h+k,2+j%10,1,j%3?'#ffffff48':'#15598430');
   if(j<65){const spread=(7+k*.27)*Math.sin(j*47+t*.87);r(sunX+spread,h+k,3+j%13,1,night?'#e4edff99':even?'#ffe6a8ce':'#fffed3aa')}
  }
  for(let j=0;j<Math.ceil(W/185)+1;j++){
   let x=mod(172+j*185+t*1.6-cam*.29,Math.ceil(W/185)*185+185)-20,y=h+round((road-h)*(.31+.13*(j%2)))+Math.sin(t*2+j),size=round(sc*(z===1?36:21));
   r(x-16,y+5,33,1,'#fff9d88a');r(x-13,y,26,2,night?'#23274b':'#845053');r(x-10,y+2,19,2,'#415474');r(x,y-size,1,size,'#414568');
   for(let k=2;k<size-1;k++){let w=round(k*.48);r(x-w-1,y-size+k,w,1,night?'#b3abd5':'#fff6db');r(x+2,y-size+k,round(w*.7),1,even?'#fc977a':z===1?'#ff7962':'#cadeed')}
  }
  for(let j=0;j<Math.ceil(W/14)+2;j++){
   let x=j*14-mod(cam*.48,14),y=road-6+Math.sin(t*2+j+Math.floor(cam*.48/14))*1.5;
   r(x,y,14,3,'#fffbed9c');r(x+3,y-3,6,1,'#ffffff90')
  }
  r(0,road,W,10,night?'#67608c':even?'#d69178':'#d6b999');r(0,road,W,2,lit);
  grad(road+10,H-road,shade,deep);
  for(let j=0;j<W/20+1;j++)r(j*20-mod(cam*.59,20),road+2,1,6,'#60423844');
  const rail=night?'#443960':even?'#8e5360':'#72989b';
  for(let j=0;j<W/25+2;j++)r(j*25-mod(cam*.59,25),road-10,2,11,rail);
  r(0,road-10,W,2,rail);r(0,road-11,W,1,lit);r(0,road-5,W,1,rail);
  for(let j=0;j<W/173+2;j++){
   let x=j*173+12-mod(cam*.59,173),y=road+4;
   if(x>W+30)continue;
   const sway=Math.round(Math.sin(t*2)*2);
   r(x-13,y-1,29,2,'#52394244');r(x-2,y-31,5,28,'#83534a');r(x-1,y-28,2,25,'#b97551');
   line(x,y-13,x-9+sway,y-27,'#83534a',2);
   for(let k=-1;k<2;k++){
    const X=x+sway+k*9,Y=y-40+Math.abs(k)*9;
    oval(X,Y,11,14,treeA);oval(X-2,Y-3,10,11,treeB);
    for(let f=0;f<13;f++){let a=X-9+f*13%15,b=Y-10+f*31%17;
     r(a,b,3,2,f%3?treeC:treeA)}
   }
   r(x-10,y-6,21,6,shade);r(x-12,y-8,25,3,lit);r(x-8,y-4,12,3,lit);
   let L=x+101;r(L,y-34,2,34,rail);r(L-2,y-3,6,3,rail);r(L-4,y-37,10,3,rail);r(L-2,y-44,6,7,'#ffedae');r(L-4,y-45,10,2,rail);r(L,y-48,2,3,rail);
   if(night||even)oval(L+1,y-40,12,12,'#ffbf593a')
  }



 }
 function draw(s,time,preview=false,meters=0,elapsed=time){
  const cam=preview?0:Math.max(0,Math.min(s.end-W+83,round(s.x-W*.3))),base=round(H*(preview?.81:.72))+ (preview?0:round(Math.max(0,-s.y-55)*.57));

  const {index,blend}=runCoastPhase(meters);
  const scroll=preview?0:meters*10,seconds=elapsed/60;
  if(blend===1)coast(index,seconds,scroll,base);
  else{
   coast((index+4)%5,seconds,scroll,base);
   if(!blendCanvas){
    blendCanvas=document.createElement('canvas');
    blendCanvas.width=W;blendCanvas.height=H;
   }
   const screen=c;
   c=blendCanvas.getContext('2d');
   try{coast(index,seconds,scroll,base)}finally{c=screen}
   c.save();c.globalAlpha=blend;c.drawImage(blendCanvas,0,0);c.restore();
  }
  for(const p of s.ledges){
   const x=p.x-cam,y=base+p.y;
   if(x>W||x+p.w<0)continue;
   c.save();c.beginPath();c.rect(x,y,p.w,p.y?12:H);c.clip();
   r(x,y,p.w,H,'#843a32');
   for(let j=0;j<(p.y?1:H/30);j++)for(let i=-1;i<p.w/17;i++){
    let bx=x+i*17+j%2*8,by=y+6+j*10;
    r(bx,by,16,9,'#c36136');r(bx,by,15,6,'#e9904b');r(bx+2,by+1,6,1,'#ffbe66');
   }
   r(x,y,p.w,6,leaf);r(x,y,p.w,3,grass);r(x,y,p.w,1,'#ffed90');c.restore();
   if(!p.y)for(let a=8;a<p.w;a+=43){
    r(x+a,y-5,2,5,leaf);r(x+a-1,y-6,4,3,white);r(x+a,y-6,2,2,'#ffac26');
   }
  }
  const flag=144+224*Math.floor((s.end-192)/448)-cam;
  r(flag,base-45,2,45,ink);r(flag+2,base-44,19,12,s.checkpoint>38?'#30be76':'#ff664b');r(flag+10,base-42,3,8,white);r(flag+7,base-39,9,2,white);
  if(s.end-cam<W+30)bakery(s.end-cam+15,base);
  if(preview)bakery(W-48,base);
  for(const a of s.traps)for(let j=-1;j<=1;j++)for(let i=0;i<5;i++)r(a-cam+j*7-i,base-10+i*2,1+i*2,2,i<2?white:'#b72c45');
  for(const a of s.coins)if((!preview||a.x<145)&&!a.taken&&a.x>cam-8&&a.x<cam+W+8){
   const clock=reduced?0:time+a.x*.18;
   star(a.x-cam,base+a.y+Math.sin(clock*.1)*1.4,clock);
  }
  for(const e of s.foes)if(!e.dead&&e.x>cam-16&&e.x<W+cam+16){
   const x=e.x-cam,y=base+e.y;
   for(const [u,v,col] of foeFrame(e.fly,time))r(x+u,y+v,1,1,col);
  }
  for(const a of s.shots){oval(a.x-cam,base+a.y,4,4,white);r(a.x-cam-a.v*2,base+a.y,3,2,white)}
  if(preview)baker(48,base-Math.max(0,Math.sin(time*.06))*10,{face:1,vx:1,ground:Math.sin(time*.06)<=0},time,2);
  else if(s.grace%6<4)baker(s.x-cam,base+s.y,s,time,1);
  for(let i=fx.length-1;i>=0;i--){
   const f=fx[i],age=time-f.t;
   if(f.kind==='coin'){
    if(age>=34)fx.splice(i,1);
    else if(!reduced)star(f.x-cam,base+f.y,0,age);
    else r(f.x-cam,base+f.y,3,3,white);
    continue;
   }
   if(f.kind==='foe'&&!reduced){
    if(age>=49)fx.splice(i,1);
    else scatterFoe(f,age,cam,base);
    continue;
   }
   if(age>25){fx.splice(i,1);continue}
   for(let j=0;j<8;j++)r(f.x-cam+Math.sin(j*3)*age*.8,base+f.y+Math.cos(j*3)*age*.8-age*.4,2,2,j%2?white:f.kind==='hit'?'#ee3046':'#ffbf00');
  }
 }
 return {draw,burst:(e,t)=>fx.push({...e,t})};
}

