// The Live Activity's view of one car, worked out with the web app's own model.js (loaded into the same
// JavaScriptCore context first, see CoreModel.swift), so positions match the web app's team page exactly.
// Plain script, no modules. Tested with Node: tools/test-core.mjs.
//
//   activityState(liveFileText, uidsSmallText | null, carNumber) -> JSON string, see ActivitySnapshot (Swift)
//   rallySummary(liveFileText, uidsSmallText | null) -> JSON string: {title, slug, cars:[...]} or null (empty slot)

// positions among the car's own category pool (Regional / National), as the web app's team page and the
// push notifications do (same as worker/src/changes.js)
function gtCategoryInclude(e) {
  const reg = (c) => c === 'Regional' || c === 'Dual';
  const nat = (c) => c === 'National' || c === 'Dual';
  const myReg = reg(e.category);
  const myNat = nat(e.category);
  return myReg || myNat ? (x) => (myReg && reg(x.category)) || (myNat && nat(x.category)) : () => true;
}

function activityState(liveText, uidsText, carNumber) {
  let raw = null;
  try { raw = JSON.parse(liveText); } catch (e) { /* not JSON */ }
  if (!raw || !Array.isArray(raw.entries)) return JSON.stringify({ ok: false, reason: 'no-rally' });
  let uids = [];
  try { uids = uidsText ? JSON.parse(uidsText) : []; } catch (e) { /* names stay as #uid */ }
  const r = prepareRally(raw, uids, { live: true });
  const rally = { title: r.title, slug: r.slug || '', startDate: r.startDate || '', stageCount: r.stages.length };
  const e = r.entries.find((x) => String(x.number) === String(carNumber));
  if (!e) return JSON.stringify({ ok: false, reason: 'no-car', rally });
  const inc = gtCategoryInclude(e);
  const pool = e.category === 'National' || e.category === 'Regional' ? e.category : '';

  let last = -1;
  e.times.forEach((t, i) => { if (t) last = i; });
  let lastStage = null;
  if (last >= 0) {
    const st = r.stages[last];
    const row = stageResults(r, last, inc).find((x) => x.e === e);
    lastStage = {
      num: st.num, name: st.name, time: fmtTime(e.times[last], r.precision),
      pos: row ? row.pos : null, classPos: row ? row.classPos : null, red: e.colors[last] === 'red',
    };
  }

  let overall = null;
  if (r.lastStageWithTimes >= 0) {
    const row = standings(r, { include: inc }).find((x) => x.e === e);
    if (row) {
      overall = {
        pos: row.pos, classPos: row.classPos, status: row.status,
        total: row.total ? fmtTime(row.total, r.precision) : null,
        gapLeader: row.gapLeader ? fmtTime(row.gapLeader, r.precision, { sign: true }) : null,
        through: r.lastStageWithTimes + 1,
      };
    }
  }

  const retired = e.retirements.find((x) => x.status === 'Permanent') || null;
  const m = r.onStage.find((x) => String(x.number) === String(e.number));
  const onStage = m && r.stages[m.stage] ? {
    num: r.stages[m.stage].num, name: r.stages[m.stage].name, length: r.stages[m.stage].length,
    startedAt: m.start && !isNaN(m.start) ? m.start.toISOString() : null, mi: typeof m.mi === 'number' ? m.mi : null,
  } : null;
  let next = null;
  if (!retired && !onStage) {
    const st = r.stages.find((s) => s.idx > last && s.status !== 'Completed' && !e.times[s.idx]);
    if (st) next = { num: st.num, name: st.name, firstCar: st.firstCar || null };
  }

  return JSON.stringify({
    ok: true,
    rally,
    car: { number: String(e.number), driver: e.driver, codriver: e.codriver, carClass: e.carClass, carModel: e.carModel, pool },
    state: {
      lastStage, overall, onStage, next,
      retired: retired ? { stage: retired.stage + 1, reason: retired.reason || '' } : null,
      stagesDone: e.times.filter(Boolean).length,
      updatedAt: new Date().toISOString(), // the app replaces this with the file's Last-Modified
    },
  });
}

// the car picker: every entry in a live slot, in car-number order
function rallySummary(liveText, uidsText) {
  let raw = null;
  try { raw = JSON.parse(liveText); } catch (e) { /* not JSON */ }
  if (!raw || !Array.isArray(raw.entries)) return JSON.stringify(null);
  let uids = [];
  try { uids = uidsText ? JSON.parse(uidsText) : []; } catch (e) { /* names stay as #uid */ }
  const r = prepareRally(raw, uids, { live: true });
  const cars = r.entries
    .map((e) => ({ number: String(e.number), driver: e.driver, codriver: e.codriver, carClass: e.carClass }))
    .sort((a, b) => (parseInt(a.number, 10) || 0) - (parseInt(b.number, 10) || 0) || a.number.localeCompare(b.number));
  return JSON.stringify({ title: r.title, slug: r.slug || '', cars });
}
