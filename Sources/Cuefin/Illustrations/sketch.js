// Parametric diagrams and model-authored vector layers. No SVG or HTML parser.
(() => {
  "use strict";
  const G=window.CuefinInk;
  const {colors,ink,tau,ease,clamp,mix,path,dot,line,flow,pigment,tag,ellipse,font,leader}=G;
  function text(ctx,str,x,y,size=26,color=ink,weight=650) {
    ctx.save();ctx.fillStyle=color;ctx.font=font(size,weight);
    ctx.textAlign="center";ctx.textBaseline="middle";
    ctx.fillText(str,x,y,Math.min(940,2*Math.min(x,1000-x)-10));
    ctx.restore();
  }
  function lift(ctx,{active,age,t,label}) {
    // Qualitative streamlines. No assumption that air on the two sides of the
    // wing has to rejoin at the same time. Both streams leave angled downward.
    const upper=colors.blue, lower=colors.teal;
    for(const side of [-1,1])for(let i=0;i<3;i++){
      const top=side===-1;
      const c=top?upper:lower;
      const points=Array.from({length:101},(_,j)=>{
        const x=38+j*9.25;
        const bend=Math.exp(-Math.pow((x-425)/225,2));
        const turn=92*ease((x-510)/640);
        const y=249+side*(38+i*46)+(top?-85:37)*bend + turn;
        return [x,y];
      });
      const end=ease((age+0.12-i*0.06)/0.86);
      line(ctx,points,c+"65",active===0?4.9:3.2,true,end);
      flow(ctx,points,c,t+i*0.33,6,top?0.254:0.211,active===0?8:6,end);
    }
    // Draw a cambered cross-section with a rounded leading edge and a narrow trailing edge.
    const foil=[];
    for(const side of [-1,1])for(let j=0;j<=68;j++) {
      const u=side<0?j/68:1-j/68;
      const h=0.94*500*(0.2969*Math.sqrt(u)-0.126*u-0.3516*u*u+0.2843*u**3-0.1036*u**4);
      foil.push([241+u*498,247+41*u-24*Math.sin(u*Math.PI)+side*h]);
    }
    path(ctx,foil,true);
    const gradient=ctx.createLinearGradient(360,190,340,312);
    gradient.addColorStop(0,"#ffffff");gradient.addColorStop(0.50,"#d8e5f4");gradient.addColorStop(1,"#91aac6");
    ctx.fillStyle=gradient;ctx.fill();ctx.lineWidth=active===1?6:3.5;ctx.strokeStyle=ink;ctx.stroke();
    line(ctx,[[260,248],[719,286]],"#829bb880",2);
    for(let i=0;i<4;i++)dot(ctx,[303+43*i,253+3*i],"#788da5",3.1);
    leader(ctx,[392,274],[361,425],colors.slate,active===1);
    const arrow=[[505,226],[505,54]];
    const fraction=ease((age-0.14)/0.72);
    line(ctx,arrow,"#ffffffef",16,true,fraction);
    line(ctx,arrow,colors.rose,active===2?11:8,true,fraction);
    const drop=[[763,211],[859,263],[953,329]];
    line(ctx,drop,"#ffffffef",13,true,fraction);
    line(ctx,drop,colors.amber,active===3?9:6,true,fraction);
    label(0,141,59,upper);
    label(1,361,431,colors.slate);
    label(2,597,63,colors.rose);
    label(3,842,435,colors.amber);
  }

  function orbit(ctx,{active,age,t,label}) {
    // Ellipse with one focus at the sun. Solve Kepler's equation for E.
    // In these units orbital period is 12 s. Arrows denote direction.
    const a=288,e=0.34,b=a*Math.sqrt(1-e*e),x0=479,y0=250;
    const mean=0.62+t*tau/12;
    let E=mean;
    for(let j=0;j<5;j++) E-=(E-e*Math.sin(E)-mean)/(1-e*Math.cos(E));
    const planet=[x0+a*Math.cos(E), y0-b*Math.sin(E)*0.6],sun=[x0+a*e,y0];
    const trail=ellipse(x0,y0,a,b*0.6);
    ctx.setLineDash([9,9]);line(ctx,trail,"#819abf",3,false,ease(age/0.75));ctx.setLineDash([]);
    ctx.save();
    const glow=ctx.createRadialGradient(...sun,28,...sun,90);
    glow.addColorStop(0,"#ffc63d8a");glow.addColorStop(1,"#f8b22d00");
    ctx.fillStyle=glow;ctx.fillRect(sun[0]-95,sun[1]-95,190,190);
    ctx.restore();
    const vector=(target,n)=>{
      const dx=target[0]-planet[0],dy=target[1]-planet[1];
      const len=Math.max(1,Math.hypot(dx,dy));
      return [planet[0]+dx*n/len,planet[1]+dy*n/len];
    };
    const v=vector([planet[0]-a*Math.sin(E),planet[1]-b*Math.cos(E)*0.6],88/(1-e*Math.cos(E)));
    const g=vector(sun,Math.min(110,75/(1-e*Math.cos(E))**2));
    line(ctx,[planet,g],colors.purple,active===2?8:5,true,ease(age/0.56));
    line(ctx,[planet,v],colors.teal,active===3?8:5,true,ease(age/0.56));
    dot(ctx,sun,"#eca21a",active===0?39:33,4);
    dot(ctx,[sun[0]-6,sun[1]-7],"#ffcf54",21);
    dot(ctx,planet,colors.blue,active===1?20:15,3);
    dot(ctx,[planet[0]-3,planet[1]-4],"#87d0ff",6);
    label(0,98,43,colors.amber);
    label(1,896,43,colors.blue);
    label(2,121,453,colors.purple);
    label(3,872,453,colors.teal);
    text(ctx,"Projected orbit",500,458,21,colors.slate,500);
  }

  function pythagoras(ctx,{active,age,label}) {
    const a=[256,278], b=[408,278], c=[256,164];
    const stage=active<0?3:active;
    const shapes=[
      [[256,164],[0,114],[-114,0],3,colors.teal],
      [[256,278],[152,0],[0,152],4,colors.blue],
      [[256,164],[152,114],[114,-152],5,colors.purple],
    ];
    for(let i=0;i<stage;i++) {
      const [origin,u,v,n,color]=shapes[i];
      const at=(r,s)=>[origin[0]+u[0]*r+v[0]*s,origin[1]+u[1]*r+v[1]*s];
      const vertices=[origin,at(1,0),at(1,1),at(0,1),origin];
      const elapsed=active<0?age-0.32*i:active===i+1?age:9999;
      line(ctx,vertices,color,4,false,ease(elapsed/0.86));
      for(let j=0;j<n*n;j++) {
        const r=Math.floor(j/n), s=j%n;
        const show=ease((elapsed-0.42-0.032*j)/0.25);
        ctx.save();
        ctx.globalAlpha=show;
        path(ctx,[at(r/n,s/n),at((r+1)/n,s/n),at((r+1)/n,(s+1)/n),at(r/n,(s+1)/n)],true);
        ctx.fillStyle=color+"35";ctx.fill();
        ctx.strokeStyle=color+"ae";ctx.lineWidth=1.7;ctx.stroke();
        dot(ctx,at((r+0.5)/n,(s+0.5)/n),color,3.5);ctx.restore();
      }
    }
    path(ctx,[a,b,c],true);
    ctx.fillStyle="#ffffff";ctx.fill();
    line(ctx,[a,b,c,a],ink,5,false,stage?1:ease(age/0.85));
    line(ctx,[[256,258],[276,258],[276,278]],ink,2.5);
    text(ctx,"3",276,225,23,colors.teal);
    text(ctx,"4",334,258,23,colors.blue);
    text(ctx,"5",313,224,23,colors.purple);
    label(0,308,465,colors.slate);
    const values=[9,16,25];
    text(ctx,"Area in square units",762,79,28,ink);
    for(let i=0;i<3;i++) {
      const y=157+i*89, col=shapes[i][4];
      label(i+1,656,y,col);
      text(ctx,"=",725,y,25,colors.slate);
      const n=stage>i?values[i]:"?";
      text(ctx,String(n),793,y,40,col);
      const w=stage>i?values[i]*4:0;
      if(w) line(ctx,[[853,y],[853+w,y]],col,12);
    }
    line(ctx,[[609,391],[923,391]],"#a3b7d0",2);
    text(ctx,stage===3?"9  +  16  =  25":"a²  +  b²  =  c²",765,441,36,ink);
  }

  function sketch(ctx,strokes,{active,age,t}) {
    const labels=[];
    const interval=Math.min(0.23,1.9/strokes.length);
    for(const [i,s] of strokes.entries()) {
      const p=s.p, points=[];
      for(let n=0;n<p.length;n+=2) points.push([p[n],p[n+1]]);
      const [a,b,c,d]=p, color=pigment(s.color);
      const progress=ease((age-interval*i+0.08)/0.60);
      if(!progress)continue;
      const emphasis=active===i;
      const pulse=s.motion==="pulse"?0.5+0.5*Math.cos(t*4):0;
      ctx.save();
      ctx.globalAlpha=clamp(4*progress)*(s.motion==="pulse"?0.74+0.26*pulse:1);
      let vertices=points, center=points[0], fill=false;
      switch(s.type) {
        case "line":
        case "arrow": center=G.route(points).sample(0.5); break;
        case "dot": dot(ctx,points[0],color,12+5*pulse,3); break;
        case "box":
          vertices=[[a,b],[c,b],[c,d],[a,d],[a,b]];
          center=[(a+c)/2,(b+d)/2];fill=true;break;
        case "oval":
          center=[(a+c)/2,(b+d)/2];
          vertices=ellipse(...center,Math.abs(c-a)/2,Math.abs(d-b)/2,-Math.PI/2);fill=true;break;
        case "polygon":
          vertices=points.concat([points[0]]);
          center=[0,1].map(k=>points.reduce((acc,p)=>acc+p[k],0)/points.length);
          fill=true;break;
      }
      if(fill) {
        ctx.save(); ctx.globalAlpha*=progress;
        path(ctx,vertices,true);
        ctx.fillStyle=color+(emphasis?"35":"18");ctx.fill();ctx.restore();
      }
      if(vertices.length>1) {
        line(ctx,vertices,color,(emphasis?7:4.5)+1.5*pulse,s.type==="arrow",progress);
        if(s.motion==="flow")flow(ctx,vertices,color,t,Math.ceil(G.route(vertices).length/140),0.46,7.5,progress);
      }
      ctx.restore();
      if(s.label) {
        const isText=s.type==="text";
        const y=center[1]-(fill||isText?0:38);
        labels.push({s,color,emphasis,progress,x:center[0],y});
      }
    }
    // Nudge overlapping labels. This is advisory; authored coordinates are
    // otherwise honored, including for diagrams with no template.
    const occupied=[];
    for(const {s,color,x,y,emphasis,progress} of labels) {
      ctx.save();ctx.globalAlpha=progress;
      const w=clamp(s.label.length*14+30,68,325);
      const px=clamp(x,15+w/2,985-w/2);
      let py=clamp(y,37,463);
      for(const dy of [0,-52,52,-104,104]) {
        const candidate=clamp(y+dy,37,463);
        if(!occupied.some(o=>Math.abs(o.y-candidate)<48&&Math.abs(o.x-px)<(o.w+w)/2)) {
          py=candidate; break;
        }
      }
      occupied.push({x:px,y:py,w});
      if(s.type==="text")text(ctx,s.label,px,py,25,color);
      else tag(ctx,s.label,px,py,color,emphasis,w);
      ctx.restore();
    }
  }
  G.draw2D=(ctx,visual,clock)=>{
    if(visual.sketch)return sketch(ctx,visual.sketch,clock);
    switch(visual.scene) {
      case "lift":return lift(ctx,clock);
      case "orbit":return orbit(ctx,clock);
      case "pythagoras":return pythagoras(ctx,clock);
    }
  };
})();
