// Bridge between CoreModel.swift and activity-core.js (the web app's public/js/activity.js, synced by
// scripts/sync-model.sh -- the same code the Worker uses for Live Activity pushes, so the app's own updates
// and the pushed ones can't drift apart). Loaded after model.js and activity-core.js into one
// JavaScriptCore context. Plain script, no modules. Tested with Node: tools/test-core.mjs.
//
//   activityState(liveFileText, uidsSmallText | null, carNumber) -> JSON string, see ActivitySnapshot (Swift)
//   rallySummary(liveFileText, uidsSmallText | null) -> JSON string: {title, slug, cars:[...]} or null (empty slot)

function gtParse(text, fallback) {
  try { return text ? JSON.parse(text) : fallback; } catch (e) { return fallback; }
}

function activityState(liveText, uidsText, carNumber) {
  const a = carActivity(gtParse(liveText, null), gtParse(uidsText, []), carNumber);
  // ContentState.updatedAt isn't optional; the app replaces this with the file's Last-Modified
  if (a.ok) a.state.updatedAt = new Date().toISOString();
  return JSON.stringify(a);
}

function rallySummary(liveText, uidsText) {
  return JSON.stringify(rallyCars(gtParse(liveText, null), gtParse(uidsText, [])));
}
