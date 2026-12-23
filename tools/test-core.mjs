// Runs App/JS/model.js + activity-core.js + activity.js the way the iPhone app does (plain scripts in one shared context,
// like JavaScriptCore) and checks activityState() against the web app's own results.
//   node tools/test-core.mjs <live file or replay URL> [car number]
//     e.g. node tools/test-core.mjs http://localhost:8799/live/event1.json 24
//   node tools/test-core.mjs --check <live file or URL>   every car vs. model.js run directly (exits 1 on a mismatch)
import fs from 'node:fs';
import vm from 'node:vm';

const here = new URL('../App/JS/', import.meta.url);
const ctx = vm.createContext({ console });
for (const f of ['model.js', 'activity-core.js', 'activity.js']) vm.runInContext(fs.readFileSync(new URL(f, here), 'utf8'), ctx, { filename: f });

const args = process.argv.slice(2);
const check = args[0] === '--check';
if (check) args.shift();
const src = args[0];
if (!src) { console.error('usage: node tools/test-core.mjs [--check] <live file or URL> [car]'); process.exit(1); }
const read = async (s) => (/^https?:/.test(s) ? (await fetch(s)).text() : fs.readFileSync(s, 'utf8'));
const live = await read(src);
let uids = null;
// names: /data/uidsSmall.json on the same server (graveltimes.com and the replay server both have it)
if (/^https?:/.test(src)) try { uids = await read(new URL('/data/uidsSmall.json', src).href); } catch { /* names as #uid */ }

const state = (car) => JSON.parse(ctx.activityState(live, uids, car));
if (!check) {
  const car = args[1] || JSON.parse(live).entries[0].number;
  console.log(JSON.stringify(state(car), null, 2));
  process.exit(0);
}

// --check: same answers as running model.js directly (the web app's team page logic)
const raw = JSON.parse(live);
const r = ctx.prepareRally(raw, uids ? JSON.parse(uids) : [], { live: true });
let bad = 0;
for (const e of r.entries) {
  const s = state(e.number);
  const inc = ctx.categoryInclude(e);
  let row = r.lastStageWithTimes >= 0 ? ctx.standings(r, { include: inc }).find((x) => x.e === e) : null;
  // the Live Activity's own rules for a car still waiting for its time on the latest stage (activity.js):
  // its standing after its own last stage, or none before its first stage time
  if (row && row.status === 'pending') {
    let last = -1;
    e.times.forEach((t, i) => { if (t) last = i; });
    const mine = last >= 0 ? ctx.standings(r, { include: inc, through: last }).find((x) => x.e === e) : null;
    row = last < 0 ? null : mine && mine.status === 'ok' ? { ...mine, status: 'pending' } : row;
  }
  const want = row ? [row.pos, row.classPos, row.status] : null;
  const got = s.state.overall ? [s.state.overall.pos, s.state.overall.classPos, s.state.overall.status] : null;
  if (JSON.stringify(want) !== JSON.stringify(got) || !s.ok) { bad++; console.log('mismatch', e.number, want, got); }
}
console.log(`${r.entries.length} cars, ${bad} mismatches, ${JSON.stringify(state(r.entries[0].number)).length} bytes of state for one car`);
process.exit(bad ? 1 : 0);
