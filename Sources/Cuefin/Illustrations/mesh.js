// Small orthographic triangle renderer. The same depth buffer resolves what
// the user sees and what they pick, including headless Macs without a GPU.
(() => {
  "use strict";
  const G = window.CuefinInk;
  const {tau, clamp} = G;
  const add = (a,b) => [a[0]+b[0],a[1]+b[1],a[2]+b[2]];
  const sub = (a,b) => [a[0]-b[0],a[1]-b[1],a[2]-b[2]];
  const mul = (a,n) => [a[0]*n,a[1]*n,a[2]*n];
  const cross = ([x,y,z],[a,b,c]) => [y*c-z*b,z*a-x*c,x*b-y*a];
  const unit = a => mul(a,1/(Math.hypot(...a)||1));

  function rotation(degrees) {
    const [x,y,z] = degrees.map(a => a * Math.PI/180);
    const sx=Math.sin(x), cx=Math.cos(x), sy=Math.sin(y), cy=Math.cos(y), sz=Math.sin(z), cz=Math.cos(z);
    return ([a,b,c]) => {
      const d = cx*b-sx*c, e = sx*b+cx*c;
      const f = cy*a+sy*e, g = -sy*a+cy*e;
      return [cz*f-sz*d, sz*f+cz*d, g];
    };
  }

  class Mesh {
    constructor() {
      this.vertices = []; this.faces = []; this.motors = [null];
      this.anchors = []; this.part = 0; this.motor = 0;
      this.center = [0,0,0]; this.yaw = 0.36; this.pitch = 0.29;
      this.scale = 1; this.sway = 0.29;
    }
    begin(part, anchor, color) {
      this.part = part;
      this.motor = 0;
      if (anchor) this.anchors[part] = {point:anchor, color};
    }
    spin(at,axis,speed) {
      this.motor = this.motors.push({at,axis,speed})-1;
    }
    vertex(p,n) {
      this.vertices.push([...p,...n,this.motor]);
      return this.vertices.length - 1;
    }
    tri(i,j,k,color) {
      const c = parseInt(color.slice(1),16);
      this.faces.push([i,j,k,c>>16,(c>>8)&255,c&255,this.part]);
    }
    face(points,color) {
      const n=unit(cross(sub(points[1],points[0]), sub(points[2],points[0])));
      const indices = points.map(p=>this.vertex(p,n));
      for(let i=1;i<points.length-1;i++) this.tri(indices[0],indices[i],indices[i+1],color);
    }
    // Parametric shapes are tessellated only once. Smooth normals are measured
    // in world space, so a non-uniformly scaled sphere still lights correctly.
    surface(rows,cols,f,color) {
      const base=this.vertices.length, d=0.0001;
      for(let i=0;i<=rows;i++) for(let j=0;j<=cols;j++) {
        const u=i/rows, v=j/cols;
        const du=sub(f(u+d,v),f(u-d,v)), dv=sub(f(u,v+d),f(u,v-d));
        this.vertex(f(u,v),unit(cross(du,dv)));
        if(i&&j) {
          const k=base+i*(cols+1)+j;
          this.tri(k-cols-2,k-cols-1,k,color);
          this.tri(k,k-1,k-cols-2,color);
        }
      }
    }
    ball(at,r,color,steps=18) {
      this.surface(steps,steps*2,(u,v)=>{
        const a=(u-0.5)*Math.PI, b=v*tau;
        return add(at,[r[0]*Math.cos(a)*Math.cos(b),r[1]*Math.sin(a),r[2]*Math.cos(a)*Math.sin(b)]);
      },color);
    }
    // Axis-independent connecting rod with a circular cross section.
    rod(a,b,r,color,sides=12) {
      const w = unit(sub(b,a));
      const u = unit(cross(w,Math.abs(w[0])<0.9?[1,0,0]:[0,1,0])), v = cross(w,u);
      const ring = (at,angle) => add(at, add(mul(u,r*Math.cos(angle)),mul(v,r*Math.sin(angle))));
      this.surface(1,sides,(s,t)=>ring(add(a,mul(sub(b,a),s)),t*tau),color);
      for(const at of [a,b]) this.face(Array.from({length:sides},(_,i)=>ring(at,i*tau/sides)),color);
    }
    // Loft through [x, centerY, centerZ, vertical radius, horizontal radius] stations.
    loft(stations,color,segments=24,cap=true) {
      const rings = stations.map(([x,y,z,ry,rz],i)=>{
        const left=stations[Math.max(0,i-1)], right=stations[Math.min(stations.length-1,i+1)];
        const ring=[];
        for(let j=0;j<segments;j++){
          const a=j*tau/segments, c=Math.cos(a),s=Math.sin(a);
          const dx=[right[0]-left[0],right[1]-left[1]+(right[3]-left[3])*c,right[2]-left[2]+(right[4]-left[4])*s];
          const tangent=[0,-Math.max(ry,0.01)*s,Math.max(rz,0.01)*c];
          ring.push(this.vertex([x,y+ry*c,z+rz*s],unit(cross(tangent,dx))));
        }
        return ring;
      });
      for(let i=1;i<rings.length;i++) for(let j=0;j<segments;j++){
        const a=rings[i-1],b=rings[i],k=(j+1)%segments;
        this.tri(a[j],a[k],b[k],color); this.tri(b[k],b[j],a[j],color);
      }
      if(cap) for(const ring of [rings[0],rings[rings.length-1]]) {
        this.face(ring.map(i=>this.vertices[i].slice(0,3)),color);
      }
    }
    slab(points,offset,top,edge=top) {
      const bottom=points.map(p=>add(p,offset));
      this.face(points,top);
      this.face(bottom,edge);
      for(let i=0;i<points.length;i++) {
        const j=(i+1)%points.length;
        this.face([points[i],points[j],bottom[j],bottom[i]],edge);
      }
    }
  }

  class Raster {
    constructor(mesh,w=1200) {
      this.mesh=mesh;
      this.w=w; this.h=w>>1;
      this.layer=document.createElement("canvas");
      this.layer.width=this.w; this.layer.height=this.h;
      this.ctx=this.layer.getContext("2d");
      this.image=this.ctx.createImageData(this.w,this.h);
      this.depth=new Float32Array(this.w*this.h);
      this.ids=new Int16Array(this.w*this.h);
      this.projected=new Float32Array(mesh.vertices.length*5);
    }
    pick(x,y) {
      const i=Math.floor(x*this.w/1000),j=Math.floor(y*this.h/500);
      return i>=0 && j>=0 && i<this.w && j<this.h ? this.ids[j*this.w+i] : -1;
    }
    draw(ctx,yaw,pitch,zoom,time,selected) {
      const m=this.mesh, p=this.projected, w=this.w, h=this.h;
      const depth=this.depth, ids=this.ids, rgba=this.image.data;
      rgba.fill(0); depth.fill(-Infinity); ids.fill(-1);
      const cy=Math.cos(yaw), sy=Math.sin(yaw), cx=Math.cos(pitch), sx=Math.sin(pitch);
      const k=m.scale*w/1000, center=m.center;
      let minX=w, maxX=0, minY=h, maxY=0;
      const motors=m.motors.map(motor=>motor && {
        ...motor, c:Math.cos(motor.speed*time), s:Math.sin(motor.speed*time),
      });
      for(let i=0;i<m.vertices.length;i++) {
        const vertex=m.vertices[i];
        let x=vertex[0],y=vertex[1],z=vertex[2],a=vertex[3],b=vertex[4],c=vertex[5];
        if(vertex[6]) {
          const motor=motors[vertex[6]], o=motor.at, u=motor.c, v=motor.s;
          if(motor.axis==="x") {
            const d=y-o[1],e=z-o[2],q=b;
            y=o[1]+d*u-e*v; z=o[2]+d*v+e*u; b=q*u-c*v; c=q*v+c*u;
          } else {
            const d=x-o[0],e=z-o[2],q=a;
            x=o[0]+d*u+e*v; z=o[2]-d*v+e*u; a=q*u+c*v; c=-q*v+c*u;
          }
        }
        x-=center[0]; y-=center[1]; z-=center[2];
        const zz=-sy*x+cy*z, j=i*5;
        p[j]=w/2+(cy*x+sy*z)*k;
        p[j+1]=h/2-(cx*y-sx*zz)*k;
        p[j+2]=sx*y+cx*zz;
        minX=Math.min(minX,p[j]); maxX=Math.max(maxX,p[j]);
        minY=Math.min(minY,p[j+1]); maxY=Math.max(maxY,p[j+1]);
        const nc=-sy*a+cy*c, nz=sx*b+cx*nc, sign=nz<0?-1:1;
        const nx=(cy*a+sy*c)*sign, ny=(cx*b-sx*nc)*sign, facing=Math.abs(nz);
        const light=clamp(0.68+0.34*(-0.44*nx+0.76*ny+0.48*facing)+0.06*ny,0.45,1.01);
        const highlight=Math.pow(clamp(-0.33*nx+0.47*ny+0.818*facing),28);
        p[j+3]=light; p[j+4]=highlight*28+Math.pow(1-facing,4)*12;
      }

      // Fit the rotated silhouette between the label rows before applying
      // intentional user zoom. Reuse the transform for the leader endpoints.
      const fit=Math.min(1,0.95*w/Math.max(1,maxX-minX),0.68*h/Math.max(1,maxY-minY))*zoom;
      const midX=(minX+maxX)/2, midY=(minY+maxY)/2;
      for(let i=0;i<p.length;i+=5) {
        p[i]=w/2+(p[i]-midX)*fit;
        p[i+1]=h/2+(p[i+1]-midY)*fit;
      }

      // Barycentric scan conversion, with interpolated per-vertex lighting.
      for(let f=0;f<m.faces.length;f++) {
        const tri=m.faces[f], a=tri[0]*5, b=tri[1]*5, c=tri[2]*5;
        const x=p[a], y=p[a+1], bx=p[b]-x, by=p[b+1]-y, cx=p[c]-x, sy=p[c+1]-y;
        const det=bx*sy-by*cx;
        if(Math.abs(det)<0.00001) continue;
        const left=Math.max(0,Math.ceil(x+Math.min(0,bx,cx))),right=Math.min(w-1,Math.floor(x+Math.max(0,bx,cx)));
        const top=Math.max(0,Math.ceil(y+Math.min(0,by,sy))),bottom=Math.min(h-1,Math.floor(y+Math.max(0,by,sy)));
        const du=sy/det,dv=-by/det, ru=-cx/det,rv=bx/det;
        const z=p[a+2],dzb=p[b+2]-z,dzc=p[c+2]-z;
        const l=p[a+3],lb=p[b+3]-l,lc=p[c+3]-l;
        const s=p[a+4],sb=p[b+4]-s,sc=p[c+4]-s;
        const active=tri[6]===selected;
        for(let j=top;j<=bottom;j++) {
          let u=(left-x)*du+(j-y)*ru, v=(left-x)*dv+(j-y)*rv;
          let pos=j*w+left;
          for(let i=left;i<=right;i++,u+=du,v+=dv,pos++) {
            if(u< -0.00001||v< -0.00001||u+v>1.00001) continue;
            const d=z+u*dzb+v*dzc;
            if(d<depth[pos]) continue;
            depth[pos]=d; ids[pos]=tri[6];
            const intensity=l+u*lb+v*lc, shine=s+u*sb+v*sc;
            const o=pos*4;
            rgba[o]=tri[3]*intensity+shine;
            rgba[o+1]=tri[4]*intensity+shine+(active?9:0);
            rgba[o+2]=tri[5]*intensity+shine+(active?18:0);
            rgba[o+3]=255;
          }
        }
      }
      this.ctx.putImageData(this.image,0,0);
      ctx.drawImage(this.layer,0,0,1000,500);
      return m.anchors.map((anchor,id)=>{
        if(!anchor) return null;
        const [x,y,z]=sub(anchor.point,center);
        const ax=w/2+(w/2+(cy*x+sy*z)*k-midX)*fit;
        const ay=h/2+(h/2-(cx*y-sx*(-sy*x+cy*z))*k-midY)*fit;
        let bestX=ax,bestY=ay;
        // After orbiting, the opposite engine or wing may be nearer. Keep a
        // leader on the visible surface of the same physical part, if any.
        if(this.pick(ax*1000/w,ay*1000/w)!==id) {
          let distance=Infinity;
          for(let i=2;i<h-2;i+=5)for(let j=2;j<w-2;j+=5){
            if(ids[i*w+j]!==id)continue;
            const d=(i-ay)**2+(j-ax)**2;
            if(d<distance) { distance=d; bestX=j; bestY=i; }
          }
        }
        return {color:anchor.color,point:[clamp(bestX*1000/w,14,986),clamp(bestY*1000/w,70,430)]};
      });
    }
  }

  Object.assign(G,{ Mesh, Raster, rotation, add, sub, mul });
})();
