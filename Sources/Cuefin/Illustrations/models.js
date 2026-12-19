// Original teaching models. Dimensions are illustrative, not engineering data.
(() => {
  "use strict";
  const G=window.CuefinInk;
  const {Mesh, tau, colors, clamp, add, rotation} = G;
  const white="#f5f8ff",silver="#bfcede",edge="#8194aa",steel="#617790",navy="#173855";
  const red="#da4555",gold="#ffac36",teal="#2faeb1",blue="#2d72c8";
  const sides=[-1,1];

  // All local x axes run from the nose to the tail.
  function carrier() {
    const m=new Mesh();
    m.center=[0,6,0]; m.scale=10.4; m.yaw=0.31; m.pitch=0.265; m.sway=0.31;
    m.begin(1,[-23,2.7,1.9],colors.blue);
    const stations=[
      [-35,0,0.16,0.23],[-34.4,0,1.0,1.4],[-32.8,0.25,1.95,2.1],
      [-30,0.73,3.18,2.85],[-27,0.79,3.9,3.1],[-23,0.76,4.0,3.28],
      [-18,0.54,3.79,3.32],[-14,0.06,3.32,3.34],[8,0.03,3.27,3.34],
      [17,0.05,3.19,3.16],[22,0.23,2.97,2.95],[27,0.86,2.28,2.36],
      [31,1.52,1.58,1.51],[34.5,1.94,0.52,0.68],[35,1.96,0.25,0.31],
    ];
    m.loft(stations.map(([x,y,a,b])=>[x,y,0,a,b]),white,32);
    for(const s of sides) {
      for(let i=1;i<stations.length;i++) {
        const ribbon = ([x,y,a,b],u)=>[x,y+u*a,s*(b+0.056)*Math.sqrt(1-u*u)];
        const a=stations[i-1],b=stations[i];
        m.face([ribbon(a,-0.19),ribbon(a,0.075),ribbon(b,0.075),ribbon(b,-0.19)],blue);
        m.face([ribbon(a,0.11),ribbon(a,0.148),ribbon(b,0.148),ribbon(b,0.11)],red);
      }
      // Cockpit panes, upper deck and windows.
      m.face([[-33.0,1.32,s*1.7],[-31.32,2.91,s*1.59],[-28.5,3.08,s*2.41],[-30.8,1.82,s*2.69]],navy);
      for(let i=0;i<27;i++) {
        const x=-24+i*1.57;
        m.ball([x,0.83,s*(x>14?3.16:3.33)],[0.25,0.27,0.13],navy,4);
      }
      for(let i=0;i<5;i++)m.ball([-26+i*1.19,2.81,s*2.82],[0.22,0.21,0.14],navy,4);
    }

    m.begin(2,[5,-0.06,18],colors.teal);
    for(const s of sides) {
      // Swept, tapered wings with a small positive dihedral and inset control surfaces.
      const wing=[[-10,-1.1,s*1.6], [12,0.83,s*29.7], [14.3,0.86,s*29.7],
                  [7.2,-0.36,s*13.3],[6,-1.25,s*2]];
      m.slab(wing.slice(0,4),[0,-0.7,0],silver,edge);
      m.slab([wing[0],wing[3],wing[4]],[0,-1.04,0],silver,edge);
      m.face([[8.05,0.05,s*18.2],[12.8,0.92,s*29.6],[14.35,0.92,s*29.6],[9.55,0.14,s*18.2]],edge);
      m.rod(wing[0],wing[1],0.16,white);
      m.ball([13.65,0.78,s*29.4],[0.52,0.27,0.42],s>0?teal:red,5);
    }

    m.begin(3,[-5.85,-4,10.9],colors.amber);
    for(const s of sides) for(const [x,y,z] of [[-5.6,-4.36,10.5],[1.8,-3.53,18.7]]) {
      const root=[x+1,y+3,s*z];
      m.slab([[x-1.1,y+1,s*z-0.24],root,[x+4,y+3.8,s*z-0.24],[x+2.4,y+1,s*z-0.24]],[0,0,0.48],edge);
      const pod=(positions,c,k=20)=>m.loft(positions.map(([d,r])=>[x+d,y,s*z,r,r]),c,k);
      pod([[-2.25,1.48],[-1.66,1.68],[0.4,1.64],[1.4,1.35]],white);
      pod([[-2.34,1.4],[-2.24,1.48]],steel);
      pod([[-2.365,1.17],[-2.34,1.19]],navy);
      pod([[1.28,1.25],[2.78,1.06],[3.47,0.72]],steel);
      pod([[3.49,0.66],[3.85,0.44]],navy);
      m.ball([x-2.41,y,s*z],[0.45,0.35,0.35],silver,6);
    }

    m.begin(4,[28.25,4.27,10.5],colors.purple);
    m.slab([[17.5,2.55,-0.4],[28.2,11.9,-0.4],[32.5,11.8,-0.4],[31.28,2.1,-0.4]],[0,0,0.8],white,silver);
    for(const s of sides) {
      m.face([[23.4,5.4,s*0.415],[29.9,11.85,s*0.415],[32.52,11.85,s*0.415],[31.7,6.57,s*0.415]],blue);
      m.face([[25.96,5.88,s*0.421],[29.98,10.6,s*0.421],[31,10.6,s*0.421],[29.36,6.43,s*0.421]],white);
      m.slab([[22.1,1.92,0],[28.15,3.17,s*10.98],[31.71,3.12,s*10.96],[30.6,1.82,0]],[0,-0.48,0],silver,edge);
      m.slab([[27.8,6.92,s*10.7-0.22],[31.66,6.92,s*10.7-0.22],[31.85,-1.86,s*10.7-0.22],
              [27.89,-1.86,s*10.7-0.22]],[0,0,0.44],white,silver);
    }

    m.begin(0,[-8,10.41,1.25],colors.rose);
    for(const s of sides) m.rod([1.2,2.36,s*1.9],[0.15,6.84,s*2.35],0.24,steel);
    m.rod([-18.6,3.9,0],[-18.2,7.4,0],0.28,steel);
    const orbiter=[[-23.7,7.26,0.35,0.4],[-22.6,7.58,1.03,1.28],[-20.25,8.02,2.12,2.09],
                   [-18.42,8.38,2.55,2.41],[-16.42,8.28,2.47,2.49],[1.32,8.21,2.44,2.56],
                   [5.1,8.33,2.86,3.31],[7.42,8.46,2.73,3.31],[12.52,8.26,1.61,2.06],[15.77,8.09,0.24,0.25]];
    m.loft(orbiter.map(([x,y,a,b])=>[x,y,0,a,b]),white);
    m.loft([[-23.92,7.25,0,0.35,0.34],[-22.48,7.51,0,1.06,1.47]],navy,16);
    for(const s of sides) {
      m.face([[-22.12,8.39,s*1.34],[-20.4,9.94,s*1.43],[-18.87,9.94,s*2.16],[-19.35,8.89,s*2.39]],navy);
      m.rod([-17.65,7.06,s*2.26],[5.84,7.18,s*3.15],0.19,navy);
      m.rod([-16,9.15,s*2.37],[-12,9.12,s*2.4],0.19,edge);
      m.slab([[-13.4,6.97,s*1.16],[-3.5,6.54,s*5.07],[2.8,6.02,s*11.9],[6.36,6.02,s*11.9],
              [5.68,6.47,s*1.02]],[0,-0.51,0],white,navy);
      m.rod([-3.56,6.51,s*5.06],[2.84,6.04,s*11.94],0.16,navy);
      m.face([[3.89,6.5,s*6.74],[5.21,6.11,s*11.8],[6.34,6.11,s*11.8],[6.12,6.5,s*6.74]],edge);
      m.face([[-10,8.35,s*2.55],[-9.87,9.14,s*2.48],[-8.46,9.14,s*2.48],[-8.46,8.35,s*2.57]],red);
    }
    m.slab([[-2.4,10.3,-0.32],[5.81,17.7,-0.32],[8.07,17.61,-0.32],[5.97,10.12,-0.32]],[0,0,0.64],white,edge);
    m.rod([-2.26,10.44,0],[5.8,17.74,0],0.31,navy);
    m.rod([8.03,17.46,0],[6.62,11.64,0],0.24,navy);
    return m;
  }

  function turbofan() {
    const m=new Mesh();
    m.scale=9.3; m.yaw=0.42; m.sway=0.31; m.pitch=0.105;
    const shell=(x0,x1,r0,r1,color)=>{
      // Open a quarter of the casing to expose the core at the initial angle.
      m.surface(1,32,(u,v)=>{
        const a=(v*0.62+0.44)*tau, r=r0+u*(r1-r0);
        return [x0+u*(x1-x0),r*Math.cos(a),r*Math.sin(a)];
      },color);
    };
    function rotor(x,n,inner,r,color,speed) {
      m.spin([x,0,0],"x",speed);
      for(let i=0;i<n;i++){
        const angle=i*tau/n;
        const p=(dx,l,a)=>[x+dx, l*Math.cos(angle+a), l*Math.sin(angle+a)];
        const u=tau/n;
        const root=p(-0.9,inner,0), tip=p(0.7,r,u*0.5);
        m.face([root,p(-0.68,inner,u*0.76),tip],color);
        m.face([tip,p(1.3,r,-u*0.4),root],i%2?silver:color);
      }
      m.motor=0;
    }
    m.begin(0,[-29,7.4,8],colors.blue);
    shell(-35,-31,15.5,16.4,edge); shell(-31,-17,16.4,14.2,silver);
    shell(-17,10,14.2,11.1,white);
    m.loft([[-35.5,0,0,0.6,0.6],[-32,0,0,3.3,3.3],[-27,0,0,4.8,4.8]],steel);
    rotor(-28,23,3.8,15.2,blue,1.3);
    m.begin(1,[-14,5.3,3],colors.teal);
    m.rod([-29,0,0],[27,0,0],1.85,steel);
    m.loft([[-27,0,0,4.6,4.6],[-1,0,0,3.6,3.6]],navy);
    for(let i=0;i<6;i++)rotor(-23+i*3.6,16,3.2,9.0-0.66*i,teal,2.6);
    m.begin(2,[4.2,5,3],colors.rose);
    m.loft([[-2,0,0,3.9,3.9],[1,0,0,5.8,5.8],[8,0,0,5.8,5.8],[10,0,0,4,4]],red);
    for(let i=0;i<12;i++){
      const a=i*tau/12, y=5.3*Math.cos(a), z=5.3*Math.sin(a);
      m.ball([4,y,z],[4.7,1.28,1.28],gold,5);
    }
    m.begin(3,[17,6,0],colors.purple);
    for(let i=0;i<4;i++)rotor(11+3.4*i,15,1.67,6+0.58*i,"#7d6cbd",2.6);
    m.begin(4,[29,2,5],colors.amber);
    m.loft([[21,0,0,4.6,4.6],[28,0,0,4.1,4.1],[38,0,0,0.34,0.34]],steel);
    shell(11,24,10.6,9.4,edge);
    shell(24,33,9.5,7.6,steel);
    return m;
  }

  function water() {
    const m=new Mesh();
    m.scale=6.5; m.yaw=0.18; m.pitch=0.13; m.sway=0.62;
    const a=104.5*Math.PI/360, dx=47*Math.sin(a), dy=47*Math.cos(a);
    const oxygen=[0,12,0];
    m.begin(0,[2,19,13],colors.rose); m.ball(oxygen,[16,16,16],red,26);
    m.begin(1,[dx,12-dy,8],colors.blue);
    for(const sign of sides)m.ball([sign*dx,12-dy,0],[10,10,10],"#e8f3ff",22);
    m.begin(2,[-0.53*dx,12-dy*0.53,2.5],colors.teal);
    for(const sign of sides)m.rod(oxygen,[sign*dx,12-dy,0],3.52,teal,20);
    return m;
  }

  function assembly(parts) {
    const m=new Mesh(), low=[Infinity,Infinity,Infinity], high=low.map(v=>-v);
    m.yaw=0.32; m.pitch=0.21;
    for(const [i,part] of parts.entries()) {
      const turn=rotation(part.angles||[0,0,0]), [x,y,z]=part.size.map(v=>v/2);
      const at=part.at;
      const point=(a,b,c)=>add(at,turn([a*x,b*y,c*z]));
      const color=G.pigment(part.color);
      m.begin(i,at,color);
      if(part.spin)m.spin(at,"y",0.96);
      if(part.shape==="box") {
        m.slab([point(-1,1,-1),point(-1,1,1),point(1,1,1),point(1,1,-1)],turn([0,-2*y,0]),color);
      } else if(part.shape==="sphere") {
        m.surface(14,24,(u,v)=>{
          const a=(u-0.5)*Math.PI, b=v*tau;
          return point(Math.cos(a)*Math.cos(b),Math.sin(a),Math.cos(a)*Math.sin(b));
        },color);
      } else if(part.shape==="ring") {
        m.surface(10,32,(u,v)=>{
          const a=u*tau, b=v*tau, radius=0.86+0.14*Math.cos(a);
          return point(radius*Math.cos(b),Math.sin(a),radius*Math.sin(b));
        },color);
      } else {
        const cone=part.shape==="cone";
        m.surface(1,24,(u,v)=>{
          const r=cone?1-u:1;
          return point(r*Math.cos(v*tau),2*u-1,r*Math.sin(v*tau));
        },color);
        for(const s of cone?[-1]:sides) {
          m.face(Array.from({length:24},(_,j)=>point(Math.cos(j*tau/24),s,Math.sin(j*tau/24))),color);
        }
      }
    }
    for(const v of m.vertices)for(let d=0;d<3;d++){
      low[d]=Math.min(low[d],v[d]); high[d]=Math.max(high[d],v[d]);
    }
    m.center=low.map((l,i)=>(l+high[i])/2);
    const width=Math.hypot(high[0]-low[0],high[2]-low[2]);
    m.scale=Math.min(690/width,330/(high[1]-low[1]+0.23*width));
    return m;
  }

  G.modelFor=visual=>{
    if(visual.model)return assembly(visual.model);
    switch(visual.scene) {
      case "carrier":return carrier();
      case "water":return water();
      case "turbofan":return turbofan();
      default:return null;
    }
  };
})();
