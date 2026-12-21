// Original chiptune. Schedule against the audio clock, independently of rendering.
const RunAudio = (() => {
  const pref = 'bulka.run.muted';
  let ctx, bus, timer, step, next, muted = false;
  try { muted = localStorage.getItem(pref) === '1'; } catch {}
  function unlock() {
    if (muted) return;
    try {
      ctx ||= new (window.AudioContext || window.webkitAudioContext)();
      if (ctx.state !== 'running') ctx.resume().catch(() => {});
    } catch {} // Play silently in WebViews without audio support.
  }
  function tone(type, hz, at, duration, volume, endHz, output=bus) {
    const osc = ctx.createOscillator(), amp = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(hz, at);
    if (endHz) osc.frequency.exponentialRampToValueAtTime(endHz, at + duration);
    amp.gain.setValueAtTime(0, at);
    amp.gain.linearRampToValueAtTime(volume, at + .004);
    amp.gain.exponentialRampToValueAtTime(.0001, at + duration);
    osc.connect(amp).connect(output);
    osc.start(at);
    osc.stop(at + duration + .005);
  }
  const melody = [
    [76,0,79,81,0,79,76,72], [74,0,76,0,71,74,79,0],
    [72,76,0,79,81,0,84,81], [79,0,76,74,0,72,71,0],
    [69,72,76,0,79,76,72,0], [77,0,81,84,0,81,79,77],
    [76,79,83,0,81,79,76,74], [72,0,67,69,71,0,74,0],
  ];
  const roots = [48,43,45,40,41,38,43,48];
  const hz = note => 440 * 2 ** ((note - 69) / 12);
  function schedule() {
    const now = ctx.currentTime;
    next = Math.max(now, next);
    while (next < now + .14) {
      const bar = (step >> 3) % 8, i = step % 8, note = melody[bar][i];
      const bass = roots[bar] + [0,0,7,12,0,0,7,0][i];
      if (note) tone('square',hz(note),next,.18,.042);
      if (i % 2 === 0 || i === 3) tone('triangle',hz(bass),next,.21,.135);
      if (i % 4 === 0) tone('sine',155,next,.105,.105,46);
      if (i % 2) tone('square',5800,next,.032,.012,1900);
      step++;
      next += .125;
    }
  }
  function pause() {
    clearInterval(timer);
    if (!bus) return;
    const old = bus;
    bus = null;
    old.gain.setTargetAtTime(0,ctx.currentTime,.004);
    setTimeout(() => old.disconnect(),35);
  }
  let counting = true;
  function cue(start) {
    counting = !start;
    if (!bus) return;
    const t = ctx.currentTime;
    if (start) {
      [660, 880, 1320].forEach((hz,i)=>tone('square',hz,t+i*.075,.22,.1));
      next=t+.24;
      schedule();
      timer=setInterval(schedule,50);
    } else tone('square',523,t,.17,.095);
  }
  function sync() {
    if (muted || document.hidden || document.getElementById('exitRound').open) return pause();
    if (!ctx || bus) return;
    bus = ctx.createGain();
    bus.connect(ctx.destination);
    if (counting) return;
    next = ctx.currentTime + .025;
    schedule();
    timer = setInterval(schedule,50);
  }
  // Each note is [wave, frequency, delay, duration, gain, final frequency].
  const sounds = {
    jump: [['square',255,0,.175,.112,1060]],
    coin: [['square',987.77,0,.085,.105],['triangle',1480,.065,.28,.24]],
    stomp: [['triangle',235,0,.15,.32,53],['square',335,.028,.16,.13,112],['square',660,.105,.16,.085,990]],
    flourHit: [['sawtooth',740,0,.095,.135,115],['triangle',220,0,.19,.25,68],
      ...[1300,820,570,315].map((f,i)=>['square',f,.035+i*.037,.085,.08,f*.48])],
    hit: [['square',294,0,.18,.12,108],['sawtooth',201,.065,.22,.13,62],['triangle',135,0,.25,.22,48]],
    spike: [['square',1220,0,.085,.09,1840],['square',1530,.066,.105,.085,780],['sawtooth',530,.115,.22,.14,95]],
    fall: [['square',880,0,.47,.092,83],['triangle',660,.07,.46,.24,65],['triangle',125,.35,.18,.24,42]]
  };
  sounds.foe = sounds.flourHit;
  let tail;
  function clearTail(){
    if(!tail)return;
    tail.disconnect();
    tail=null;
  }
  function effect(kind,terminal=false){
    if(!bus || muted || !Object.prototype.hasOwnProperty.call(sounds,kind))return;
    const t=ctx.currentTime;
    // The round stops its music immediately on defeat. Keep only the last impact.
    if(terminal && !tail){
      const last=tail=ctx.createGain();
      last.connect(ctx.destination);
      setTimeout(()=>{if(tail===last)clearTail()},600);
    }
    for(const [wave,freq,delay,len,gain,end] of sounds[kind])
      tone(wave,freq,t+delay,len,gain,end,terminal?tail:bus);
  }
  function attach(button,signal) {
    clearTail();
    const dialog = document.getElementById('exitRound');
    const paint = () => {
      const label = muted ? tr('Включить звук','Дыбысты қосу') : tr('Выключить звук','Дыбысты өшіру');
      button.title = label;
      button.setAttribute('aria-label',label);
      button.innerHTML = '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 9H7L12 5V19L7 15H3Z" fill="currentColor"/><path d="'+(muted?'M16 9L22 15M16 15L22 9':'M16 9Q19 12 16 15M19 6Q25 12 19 18')+'"/></svg>';
    };
    button.addEventListener('click',() => {
      muted = !muted;
      if(muted)clearTail();
      try { localStorage.setItem(pref, muted ? '1':'0'); } catch {}
      unlock();
      sync();
      paint();
    },{signal});
    document.addEventListener('visibilitychange',sync,{signal});
    document.addEventListener('pointerdown',unlock,{signal});
    window.addEventListener('keydown',unlock,{signal});
    window.addEventListener('pagehide',pause,{signal});
    window.addEventListener('pageshow',sync,{signal});
    dialog.addEventListener('close',sync,{signal});
    signal.addEventListener('abort',pause,{once:true});
    counting = true;
    step = 0;
    paint();
    sync();
  }
  return {cue,unlock,attach,effect,pause};
})();
