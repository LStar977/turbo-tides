// Which of the Studio windows the MCP server lists to talk to: the one with Turbo Tides open. Windows that
// closed (the two-player test opens extra ones) can stay on the list for a while without answering.
export const PLACE = 104029400096504;
export function pickStudio(text) {
  let list = [];
  try { list = JSON.parse(text || '').studios || []; } catch { /* nothing listed yet */ }
  const live = list.filter((s) => s.responsive !== false);
  return (live.find((s) => s.placeId === PLACE) || live[0])?.id || null;
}
