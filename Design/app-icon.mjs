// Retro / vaporwave stopwatch icon candidates, 1024 x 1024 full bleed (iOS applies its own mask)
import fs from 'node:fs';
const W = 1024, horizon = 700;
// perspective grid on the floor: horizontal lines bunch up toward the horizon, verticals fan out from a vanishing point
function grid(color, width, opacity = 1) {
  let g = '';
  for (let i = 1; i <= 7; i++) { const y = horizon + (W - horizon) * Math.pow(i / 7, 1.8); g += `<line x1="0" y1="${y.toFixed(1)}" x2="${W}" y2="${y.toFixed(1)}"/>`; }
  for (let i = -9; i <= 9; i++) g += `<line x1="${512 + i * 26}" y1="${horizon}" x2="${512 + i * 190}" y2="${W}"/>`;
  return `<g stroke="${color}" stroke-width="${width}" opacity="${opacity}" fill="none">${g}</g>`;
}
// a sun with the classic horizontal cut-outs in its lower half
function sun(cx, cy, r, id) {
  let cuts = '';
  for (let i = 0; i < 6; i++) { const y = cy + r * 0.08 + i * r * 0.17; const h = 6 + i * 5; cuts += `<rect x="${cx - r}" y="${y}" width="${2 * r}" height="${h}" fill="black"/>`; }
  return `<mask id="m${id}"><rect width="${W}" height="${W}" fill="white"/>${cuts}</mask>
    <circle cx="${cx}" cy="${cy}" r="${r}" fill="url(#sun${id})" mask="url(#m${id})"/>`;
}
const defs = (id) => `
  <linearGradient id="sky${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1b0b3a"/><stop offset="0.45" stop-color="#5a1a7a"/><stop offset="0.75" stop-color="#d13f8f"/><stop offset="1" stop-color="#ff8a4c"/></linearGradient>
  <linearGradient id="sun${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe45c"/><stop offset="0.55" stop-color="#ff8f3c"/><stop offset="1" stop-color="#ff3d8b"/></linearGradient>
  <linearGradient id="floor${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a0a4a"/><stop offset="1" stop-color="#0d0420"/></linearGradient>
  <filter id="glow${id}" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="10" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>`;
// the stopwatch: round case, crown + button on top, 12 ticks, one hand at about 7 seconds
function stopwatch({ cx = 512, cy = 520, r = 230, face = '#fff7ec', rim = '#ffffff', ink = '#2a0a4a', hand = '#ff3d8b', glow = '', faceOpacity = 1, stroke = 26 } = {}) {
  let ticks = '';
  for (let i = 0; i < 12; i++) {
    const a = (i / 12) * Math.PI * 2, long = i % 3 === 0;
    const r1 = r - stroke / 2 - 18, r2 = r1 - (long ? 46 : 26);
    ticks += `<line x1="${cx + r1 * Math.sin(a)}" y1="${cy - r1 * Math.cos(a)}" x2="${cx + r2 * Math.sin(a)}" y2="${cy - r2 * Math.cos(a)}" stroke="${ink}" stroke-width="${long ? 14 : 8}" stroke-linecap="round"/>`;
  }
  const ha = (7 / 60) * Math.PI * 2, hl = r - stroke - 40;
  return `<g ${glow}>
    <rect x="${cx - 34}" y="${cy - r - 78}" width="68" height="62" rx="12" fill="${rim}"/>
    <rect x="${cx - 70}" y="${cy - r - 98}" width="140" height="34" rx="17" fill="${rim}"/>
    <rect x="${cx + r * 0.62}" y="${cy - r * 0.95}" width="54" height="40" rx="10" fill="${rim}" transform="rotate(42 ${cx + r * 0.62 + 27} ${cy - r * 0.95 + 20})"/>
    <circle cx="${cx}" cy="${cy}" r="${r}" fill="${face}" fill-opacity="${faceOpacity}" stroke="${rim}" stroke-width="${stroke}"/>
  </g>
  ${ticks}
  <line x1="${cx}" y1="${cy}" x2="${cx + hl * Math.sin(ha)}" y2="${cy - hl * Math.cos(ha)}" stroke="${hand}" stroke-width="18" stroke-linecap="round"/>
  <circle cx="${cx}" cy="${cy}" r="22" fill="${hand}"/>`;
}
const svg = (body) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${W}">${body}</svg>`;
const v = {
  // 1: sunset scene, cream stopwatch in front of the sun
  R1: svg(`<defs>${defs(1)}</defs><rect width="${W}" height="${horizon}" fill="url(#sky1)"/>${sun(512, 600, 330, 1)}
    <rect y="${horizon}" width="${W}" height="${W - horizon}" fill="url(#floor1)"/>${grid('#ff4fd8', 5, 0.9)}
    <line x1="0" y1="${horizon}" x2="${W}" y2="${horizon}" stroke="#ff9ff0" stroke-width="6"/>
    ${stopwatch({ cy: 500, r: 220, glow: 'filter="url(#glow1)"' })}`),
  // 2: the stopwatch face IS the striped sun, neon cyan case, grid below
  R2: svg(`<defs>${defs(2)}<clipPath id="face2"><circle cx="512" cy="520" r="218"/></clipPath></defs>
    <rect width="${W}" height="${W}" fill="#14072e"/>
    <rect y="${horizon}" width="${W}" height="${W - horizon}" fill="url(#floor2)"/>${grid('#ff4fd8', 5, 0.85)}
    <g clip-path="url(#face2)"><rect width="${W}" height="${W}" fill="url(#sky2)"/>${sun(512, 600, 210, 2)}</g>
    ${stopwatch({ cy: 520, r: 230, face: 'none', faceOpacity: 0, rim: '#4ff3ff', ink: '#ffffff', hand: '#ffffff', glow: 'filter="url(#glow2)"' })}`),
  // 3: minimal: dark sky, outlined neon stopwatch, small sun and grid
  R3: svg(`<defs>${defs(3)}</defs><rect width="${W}" height="${W}" fill="url(#sky3)"/>${sun(512, 690, 250, 3)}
    <rect y="${horizon + 40}" width="${W}" height="${W - horizon - 40}" fill="#120526"/>
    <g transform="translate(0,40)">${grid('#4ff3ff', 4, 0.8)}</g>
    ${stopwatch({ cy: 470, r: 210, face: '#1b0b3a', faceOpacity: 0.92, rim: '#ff4fd8', ink: '#4ff3ff', hand: '#ffe45c', glow: 'filter="url(#glow3)"', stroke: 24 })}`),
};
for (const [k, s] of Object.entries(v)) fs.writeFileSync(`${k}.svg`, s);
const cell = (k, label, big = true) => `<div class="c ${big ? '' : 's'}"><div class="i"><img src="${k}.svg"></div><div class="l">${label}</div></div>`;
fs.writeFileSync('retro.html', `<!doctype html><meta charset="utf-8"><style>
body{margin:0;background:linear-gradient(160deg,#2b3a55,#5a4636);font:600 22px -apple-system,system-ui;color:#fff;padding:36px 40px;width:1120px}
.row{display:flex;gap:56px;align-items:flex-start}.c{display:flex;flex-direction:column;align-items:center;gap:10px}
.i{width:240px;height:240px;border-radius:54px;overflow:hidden;box-shadow:0 8px 22px rgba(0,0,0,.4)}.i img{width:100%;height:100%;display:block}
.l{font-size:20px;font-weight:500;opacity:.92}.s .i{width:62px;height:62px;border-radius:14px}.s .l{font-size:13px}
.small{margin-top:40px;display:flex;gap:26px;align-items:flex-end}
</style><div class="row">${cell('R1', '1 · Sunset scene')}${cell('R2', '2 · Sun in the dial')}${cell('R3', '3 · Neon outline')}</div>
<div class="small">${cell('pwa', 'Web app', false)}${cell('R1', '1', false)}${cell('R2', '2', false)}${cell('R3', '3', false)}<div style="font-size:18px;opacity:.75;margin-left:10px">actual Home Screen size, next to the web app</div></div>`);
