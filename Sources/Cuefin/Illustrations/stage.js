// One interactive card per instance. The only outbound event is a zero-based
// part number. Geometry is never interpreted as markup or an executable path.
(() => {
  "use strict";
  const G=window.CuefinInk;
  const {clamp, ink, colors, font, tag, leader, paper, ease} = G;
  const contains=([x,y,w,h],px,py)=>px>=x && px<=x+w && py>=y && py<=y+h;
  function layout(ctx,anchors,labels,active,scene) {
    const pins=anchors.map((a,i)=>a && {...a,i,name:labels[i]}).filter(a=>a && a.name);
    // Always include the selected part, even for a dense custom model.
    const visible=pins.sort((a,b)=>Number(b.i===active)-Number(a.i===active)).slice(0,6);
    const upper={carrier:[0,1,4],turbofan:[0,2,3],water:[0]}[scene];
    visible.sort((a,b)=>upper?Number(upper.includes(b.i))-Number(upper.includes(a.i)):a.point[1]-b.point[1]);
    const split=upper?upper.length:Math.ceil(visible.length/2);
    ctx.font=font(25);
    for(const [row,group] of [visible.slice(0,split),visible.slice(split)].entries()) {
      group.sort((a,b)=>a.point[0]-b.point[0]);
      const cap=group.length>2?270:340;
      const y=row===0?44:456;
      let left=25;
      for(const pin of group){
        pin.w=Math.min(cap,Math.ceil(ctx.measureText(pin.name).width)+34);
        pin.end=[Math.max(left+pin.w/2,pin.point[0]),y];
        left=pin.end[0]+pin.w/2+22;
      }
      let right=975;
      for(const pin of group.slice().reverse()) {
        pin.end[0]=Math.min(pin.end[0],right-pin.w/2);
        right=pin.end[0]-pin.w/2-22;
      }
    }
    return visible;
  }
  function castShadow(ctx) {
    ctx.save(); ctx.translate(494,384); ctx.scale(1,0.12);
    const shadow=ctx.createRadialGradient(0,0,0,0,0,350);
    shadow.addColorStop(0,"#22437336");shadow.addColorStop(1,"#25497600");
    ctx.fillStyle=shadow; ctx.fillRect(-350,-350,700,700); ctx.restore();
  }
  class Stage {
    constructor(canvas, pick = ()=>{}) {
      this.canvas=canvas; this.ctx=canvas.getContext("2d"); this.pick=pick;
      this.events=new AbortController();
      this.data=null; this.frame=0; this.elapsed=0; this.drag=null;
      this.regions=[]; this.paused=false; this.reduced=false;
      this.lastTime=0; this.hover=-1; this.selected=-1;
      canvas.style.touchAction="none";
      const on=(key,fn)=>canvas.addEventListener(key,fn.bind(this),{signal:this.events.signal});
      on("pointerdown",this.down); on("pointermove",this.move); on("pointerup",this.up);
      on("pointercancel",this.cancel); on("lostpointercapture",this.cancel);
      on("pointerleave",()=>{if(!this.drag)this.highlight(-1)});
      on("keydown",this.key);
      this.observer=new ResizeObserver(()=>this.resize());
      this.observer.observe(canvas);
    }
    resize() {
      const width=clamp(Math.round(this.canvas.clientWidth*Math.min(3,window.devicePixelRatio||1)),800,1800);
      if(this.canvas.width!==width||this.canvas.height!==Math.round(width/2)) {
        this.canvas.width=width;
        this.canvas.height=Math.round(width/2);
      }
      this.paint();
    }
    show({visual,parts=[],focus=null,reduced=false,paused=false}) {
      const same=this.data && JSON.stringify(visual)===JSON.stringify(this.data.visual);
      this.data={visual,parts,focus};
      if(!same) {
        this.mesh=G.modelFor(visual);
        this.raster=this.mesh?new G.Raster(this.mesh):null;
        this.resetCamera();
      }
      this.selected=-1; this.hover=-1; this.elapsed=0; this.lastTime=0;
      this.reduced=reduced; this.paused=paused;
      this.canvas.style.cursor=this.mesh?"grab":"default";
      this.resize(); this.schedule();
    }
    resetCamera() {
      this.yaw=this.mesh?.yaw||0; this.pitch=this.mesh?.pitch||0;
      this.zoom=1; this.manual=false; this.sway=0;
      this.paint();
    }
    motion(paused,reduced=this.reduced) {
      this.paused=paused; this.reduced=reduced; this.lastTime=0;
      this.paint(); this.schedule();
    }
    schedule() {
      cancelAnimationFrame(this.frame);
      if(this.paused||this.reduced||!this.data)return;
      this.frame=requestAnimationFrame(now=>{
        const dt=this.lastTime?now-this.lastTime:0;
        if(!this.lastTime||dt>=1000/32) {
          this.elapsed+=Math.min(dt,100)/1000;
          this.lastTime=now;
          this.paint();
        }
        this.schedule();
      });
    }
    paint() {
      if(!this.data)return;
      const ctx=this.ctx, {parts,visual,focus}=this.data;
      ctx.setTransform(this.canvas.width/1000,0,0,this.canvas.height/500,0,0);
      ctx.save(); ctx.lineCap="round"; ctx.lineJoin="round";
      paper(ctx); this.regions=[];
      const active=this.hover>=0?this.hover:this.selected>=0?this.selected:(focus||0)-1;
      const t=this.reduced?0:this.elapsed;
      const age=this.reduced||this.paused?9999:this.elapsed;
      if(this.mesh) {
        castShadow(ctx);
        this.sway=this.manual||this.reduced?0:Math.sin(t*0.54)*this.mesh.sway;
        const anchors=this.raster.draw(ctx,this.yaw+this.sway,this.pitch,this.zoom,t,active);
        const pins=layout(ctx,anchors,parts,active,visual.scene);
        const alpha=ctx.globalAlpha;
        for(const pin of pins) {
          ctx.globalAlpha=alpha*ease((age-0.04*pin.i)/0.4);
          leader(ctx,pin.point,pin.end,pin.color,pin.i===active);
        }
        for(const pin of pins) {
          ctx.globalAlpha=alpha*ease((age-0.04*pin.i)/0.4);
          const rect=tag(ctx,pin.name,...pin.end,pin.color,pin.i===active,pin.w);
          this.regions.push({rect,i:pin.i});
        }
      } else {
        const label=(i,x,y,color,cap=290)=>{
          const rect=tag(ctx,parts[i],x,y,color,active===i,cap);
          this.regions.push({rect,i});
        };
        G.draw2D(ctx,visual,{active,age,t,label});
      }
      ctx.restore();
    }
    at(event) {
      const r=this.canvas.getBoundingClientRect();
      return [(event.clientX-r.left)*1000/r.width,(event.clientY-r.top)*500/r.height];
    }
    hit(event) {
      const [x,y]=this.at(event);
      const pin=this.regions.find(p=>contains(p.rect,x,y));
      return pin?pin.i:(this.raster?.pick(x,y)??-1);
    }
    down(event) {
      if(!this.data||event.button!==0||this.drag)return;
      this.drag={x:event.clientX,y:event.clientY,id:event.pointerId,moved:false,
        yaw:this.yaw+this.sway,pitch:this.pitch,hit:this.hit(event)};
      this.canvas.setPointerCapture(event.pointerId);
    }
    move(event) {
      const d=this.drag;
      if(!d) { this.highlight(this.hit(event)); return; }
      if(d.id!==event.pointerId)return;
      const dx=event.clientX-d.x, dy=event.clientY-d.y;
      if(Math.hypot(dx,dy)>4)d.moved=true;
      if(d.moved && this.mesh) {
        this.manual=true; this.hover=-1;
        this.yaw=d.yaw+dx*5/Math.max(140,this.canvas.clientWidth);
        this.pitch=clamp(d.pitch+dy*4/Math.max(140,this.canvas.clientWidth),-1.44,1.44);
        this.canvas.style.cursor="grabbing"; this.paint();
      }
    }
    highlight(i) {
      if(i===this.hover)return;
      this.hover=i;
      this.canvas.style.cursor=i>=0?"pointer":this.mesh?"grab":"default";
      this.paint();
    }
    cancel() { this.drag=null; this.canvas.style.cursor=this.mesh?"grab":"default"; }
    up(event) {
      const d=this.drag;
      if(!d||d.id!==event.pointerId)return;
      this.cancel();
      if(!d.moved && d.hit>=0) this.select(d.hit,true);
    }
    select(index,notify=false) {
      if(!this.data||!Number.isInteger(index)||index<0||index>=this.data.parts.length)return;
      this.selected=index; this.hover=-1;
      if(this.mesh){this.yaw+=this.sway; this.manual=true;}
      this.paint();
      if(notify)this.pick(index);
    }
    turn(dx,dy,zoom=1) {
      if(!this.mesh)return;
      this.manual=true; this.yaw+=this.sway+dx;
      this.pitch=clamp(this.pitch+dy,-1.44,1.44);
      this.zoom=clamp(this.zoom*zoom,0.58,1.68); this.paint();
    }
    key(event) {
      if(!this.data)return;
      const keys={ArrowLeft:[-0.22,0],ArrowRight:[0.22,0],ArrowUp:[0,-0.22],ArrowDown:[0,0.22],
        "+":[0,0,1.12],"=":[0,0,1.12],"-":[0,0,1/1.12]};
      if(this.mesh && Object.hasOwn(keys,event.key))this.turn(...keys[event.key]);
      else if(event.key==="0")this.resetCamera();
      else if(/^[1-9]$/.test(event.key))this.select(Number(event.key)-1,true);
      else return;
      event.preventDefault(); event.stopPropagation();
    }
    destroy() {
      cancelAnimationFrame(this.frame);
      this.data=null; this.raster=null; this.mesh=null;
      this.observer.disconnect(); this.events.abort();
    }
  }
  G.Stage=Stage;
})();
