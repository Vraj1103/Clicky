// The Mac card and the offline tour run the same drawings, with no third-party
// scripts or network access. All rendering uses a 1000 × 500 logical page.
(() => {
  "use strict";
  const colors = {
    blue: "#2365cd", teal: "#017e82", amber: "#b35a0a", rose: "#c43e55",
    purple: "#7554be", slate: "#41516b", green: "#298047",
  };
  const ink = "#1a314c", tau = Math.PI * 2;
  const clamp = (v, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, v));
  const ease = v => { const u = clamp(v); return u * u * (3 - 2 * u); };
  const mix = (a, b, t) => a + (b - a) * t;
  const font = (size, weight = 650) => weight + " " + size +
    'px -apple-system,BlinkMacSystemFont,"Segoe UI",Arial,sans-serif';
  const pigment = name => colors[name] || colors.blue;

  function path(ctx, points, close = false) {
    ctx.beginPath();
    ctx.moveTo(...points[0]);
    for (let i = 1; i < points.length; i++) ctx.lineTo(...points[i]);
    if (close) ctx.closePath();
  }

  // Cumulative lengths keep the tip moving evenly around bends.
  function route(points) {
    const distances = [0];
    for (let i = 1; i < points.length; i++) {
      const [x, y] = points[i], [a, b] = points[i - 1];
      distances.push(distances[i - 1] + Math.hypot(x - a, y - b));
    }
    const length = distances[distances.length - 1];
    function sample(fraction, draw) {
      const s = clamp(fraction) * length;
      let i = 1;
      if (draw) { draw.beginPath(); draw.moveTo(...points[0]); }
      while (i < points.length - 1 && distances[i] < s) {
        if (draw) draw.lineTo(...points[i]);
        i++;
      }
      const t = (s - distances[i - 1]) / Math.max(0.000001, distances[i] - distances[i - 1]);
      const [a, b] = points[i - 1], [x, y] = points[i];
      const tip = [mix(a, x, t), mix(b, y, t)];
      if (draw) draw.lineTo(...tip);
      return tip;
    }
    return { sample, length };
  }

  function arrowhead(ctx, a, b, color, size = 16) {
    ctx.save();
    ctx.translate(...b);
    ctx.rotate(Math.atan2(b[1] - a[1], b[0] - a[0]));
    path(ctx, [[-size, -size * 0.6], [0, 0], [-size, size * 0.6]]);
    ctx.strokeStyle = color;
    ctx.stroke();
    ctx.restore();
  }

  function dot(ctx, [x, y], color, r, edge = 0) {
    ctx.beginPath(); ctx.arc(x, y, r, 0, tau);
    ctx.fillStyle = color; ctx.fill();
    if (edge) { ctx.lineWidth = edge; ctx.strokeStyle = "#fff"; ctx.stroke(); }
  }

  function line(ctx, points, color, width = 4, arrow = false, progress = 1) {
    if (progress <= 0) return;
    const trail = route(points);
    const tip = trail.sample(progress, ctx);
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.stroke();
    if (arrow && progress > 0.04) {
      arrowhead(ctx, trail.sample(progress - 0.02), tip, color, clamp(width * 3, 12, 26));
    }
  }

  function flow(ctx, points, color, t, count = 4, speed = 0.30, r = 6, end = 1) {
    const trail = route(points);
    ctx.save();
    const base = ctx.globalAlpha;
    for (let i = 0; i < count; i++) {
      const u = (t * speed + i / count) % 1;
      if (u > end) continue;
      ctx.globalAlpha = base * clamp(Math.min(u, 1 - u) * 10);
      dot(ctx, trail.sample(u), color, r, 1.8);
    }
    ctx.restore();
  }

  function paper(ctx) {
    ctx.save();
    const wash = ctx.createLinearGradient(200, 0, 750, 500);
    wash.addColorStop(0, "#f9fbff"); wash.addColorStop(0.65, "#f1f6fc"); wash.addColorStop(1, "#e8f0fa");
    ctx.fillStyle = wash; ctx.fillRect(0, 0, 1000, 500);
    ctx.fillStyle = "rgba(50,94,141,0.14)";
    for (let y = 10; y < 500; y += 32) {
      for (let x = 20; x < 1000; x += 32) ctx.fillRect(x, y, 2.4, 2.4);
    }
    ctx.restore();
  }

  function tag(ctx, label, x, y, color, active = false, cap = 300) {
    ctx.save();
    ctx.font = font(25);
    const w = Math.min(cap, Math.ceil(ctx.measureText(label).width) + 34);
    const h = 47;
    x = clamp(x, 14 + w / 2, 986 - w / 2);
    y = clamp(y, 13 + h / 2, 487 - h / 2);
    ctx.translate(x, y);
    ctx.beginPath(); ctx.roundRect(-w/2,-h/2,w,h,11);
    ctx.shadowColor = "#16366920"; ctx.shadowBlur = 6; ctx.shadowOffsetY = 2;
    ctx.fillStyle = active ? color : "#ffffff";
    ctx.fill(); ctx.shadowColor = "transparent";
    ctx.strokeStyle = active ? color : color + "92"; ctx.lineWidth = 2; ctx.stroke();
    ctx.fillStyle = active ? "#fff" : color;
    ctx.textAlign = "center"; ctx.textBaseline = "middle";
    ctx.fillText(label, 0, 1, w - 22);
    ctx.restore();
    return [x - w/2, y - h/2, w, h];
  }

  function leader(ctx, point, end, color, active) {
    const [x,y] = end;
    const path = [point, [point[0], mix(point[1], y, 0.7)], [x,y]];
    line(ctx, path, "#ffffffd9", active ? 8 : 6);
    line(ctx, path, color, active ? 4 : 2.6);
    dot(ctx, point, color, active ? 9 : 6, 2.8);
  }

  function ellipse(x,y,w,h,offset = 0) {
    return Array.from({length: 81}, (_, i) => {
      const a = tau * i / 80 + offset;
      return [x + w*Math.cos(a), y + h*Math.sin(a)];
    });
  }

  window.CuefinInk = {
    colors, ink, tau, clamp, ease, mix, font, pigment, path, route, arrowhead,
    dot, line, flow, paper, tag, leader, ellipse,
  };
})();
