// tinted version of design 3: grayscale shapes on black (iOS tints by brightness)
import fs from 'node:fs';
const src = fs.readFileSync('R3.svg', 'utf8');
// recolor: sky/floor black, sun mid gray, grid dim gray, stopwatch white/light
let t = src
  .replace(/url\(#sky3\)/g, '#000000').replace(/#120526/g, '#000000')
  .replace(/url\(#sun3\)/g, '#8a8a8a')
  .replace(/stroke="#4ff3ff" stroke-width="4" opacity="0.8"/, 'stroke="#5a5a5a" stroke-width="4" opacity="1"')
  .replace(/#ff4fd8/g, '#ffffff').replace(/#1b0b3a/g, '#000000').replace(/#4ff3ff/g, '#d0d0d0').replace(/#ffe45c/g, '#ffffff');
fs.writeFileSync('R3-tinted.svg', t);
for (const k of ['R3', 'R3-tinted']) fs.writeFileSync(`${k}.html`, `<!doctype html><style>html,body{margin:0;background:#000}img{display:block;width:1024px;height:1024px}</style><img src="${k}.svg">`);
