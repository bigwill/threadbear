// What the iPhone's Lock Screen activity is sent while its app is closed
// (docs/convex-backend.md, "The queue on the Lock Screen"): how many threads
// are waiting on him, how many are for the laptop and how many are working,
// and which asks are still open. Numbers and ids only, never a title or a
// command: a Live Activity push can't be sealed to the phone's key, so
// whatever it carries crosses Apple, and the relay, in the clear.
//
// The phone counts its own inbox the same way (ios/ThreadbearKit:
// DecisionQueue, AskSize, QueueGlance), and both run
// shared/cases/queue-counts.json, so the numbers don't jump when the app opens.

export type GlanceRow = {
  threadId: string;
  // A stored row's list: only the inbox's rows count, as on the phone.
  view?: string;
  status: string;
  needs?: string;
  working?: string;
  pendingReviews?: number;
  pendingApproval?: { approvalId?: string; kind?: string; planSeq?: number } | null;
  asks?: { ticked?: boolean; size?: string }[];
  asksSeq?: number;
  forLaptopAt?: string;
  archivedAt?: string;
  snoozedUntil?: string;
  snoozedUntilRestart?: boolean;
};

export type Glance = { waiting: number; forLaptop: number; working: number; still: string[] };

// The most open asks a push names. Past it the phone's kept ask may go
// blank until the app next runs, and the payload stays well inside Apple's 4 KB.
export const STILL_MAX = 20;
// An open ask's name, "<thread id>|<ask id>": ids only. A runner writes a
// card's id, so one that isn't shaped like an id is left out, and nobody's
// words can ride a push in the clear as an "id". The relay checks the same.
export const STILL_KEY = /^[A-Za-z0-9_.:-]{1,120}\|[A-Za-z0-9_.:-]{0,160}$/;

const busy = (t: GlanceRow) => t.status === 'running' || t.status === 'starting';

// 'ask' when it waits on him here, 'laptop' when it waits but belongs on the
// laptop, 'working', or nothing (AskSize.of(thread), DecisionQueue.build).
function place(t: GlanceRow, nowMs: number): 'ask' | 'laptop' | 'working' | undefined {
  if (t.view !== undefined && t.view !== 'inbox') return undefined;
  if (t.archivedAt !== undefined) return undefined;
  if (t.snoozedUntilRestart === true) return undefined;
  if (t.snoozedUntil !== undefined && Date.parse(t.snoozedUntil) > nowMs) return undefined;
  let deep: boolean | undefined;
  const card = t.pendingApproval;
  if (card) {
    // A plan wants reading; a kind the phone doesn't know is answered on the Mac.
    const kind = card.kind ?? 'approval';
    deep = kind === 'approval' ? card.planSeq !== undefined : kind !== 'question' && kind !== 'secret';
  } else if ((t.pendingReviews ?? 0) > 0 && !busy(t) && t.working === undefined) {
    deep = true;
  } else if (t.needs === 'you' && !busy(t)) {
    const asks = t.asks ?? [];
    const open = asks.filter((a) => a.ticked !== true);
    if (asks.length === 0 || open.length > 0) deep = open.some((a) => a.size === 'deep');
  }
  if (deep === undefined) return busy(t) || t.working !== undefined ? 'working' : undefined;
  return deep || t.forLaptopAt !== undefined ? 'laptop' : 'ask';
}

// What names the ask a thread is on: its card's id, or its card of asks by
// sequence (QueueGlance.askId).
function askId(t: GlanceRow): string {
  if (t.pendingApproval) return t.pendingApproval.approvalId ?? '';
  if ((t.asks?.length ?? 0) > 0 && t.asksSeq !== undefined) return `asks:${Math.trunc(t.asksSeq)}`;
  return '';
}

export function glanceOf(rows: Iterable<GlanceRow>, nowMs: number): Glance {
  const out: Glance = { waiting: 0, forLaptop: 0, working: 0, still: [] };
  for (const t of rows) {
    const where = place(t, nowMs);
    if (where === 'ask') {
      out.waiting++;
      const key = `${t.threadId}|${askId(t)}`;
      if (out.still.length < STILL_MAX && STILL_KEY.test(key)) out.still.push(key);
    } else if (where === 'laptop') out.forLaptop++;
    else if (where === 'working') out.working++;
  }
  out.still.sort();
  return out;
}

export const sameGlance = (a: Glance, b: Glance): boolean =>
  a.waiting === b.waiting && a.forLaptop === b.forLaptop && a.working === b.working && a.still.length === b.still.length && a.still.every((k, i) => k === b.still[i]);

// Whether a write to a thread changes what a push would say: where it's
// counted, or which ask it's on. Most writes (a status line, a preview) don't.
export function glanceMoved(before: GlanceRow | null | undefined, after: GlanceRow, nowMs: number): boolean {
  const said = (t: GlanceRow | null | undefined) => {
    const where = t ? place(t, nowMs) : undefined;
    return where ? `${where}|${askId(t!)}` : '';
  };
  return said(before) !== said(after);
}

// The Live Activity push for these counts, as Apple wants it. The activity
// ends when nothing is waiting or working, as the app ends it itself
// (QueueGlancing.swift). urgent (Apple's priority 10, which it budgets): only
// when more is waiting on him than last time; the rest can take their time.
export function activityPush(g: Glance, last: Glance | undefined, nowMs: number): { event: 'update' | 'end'; urgent: boolean; payload: string } {
  const timestamp = Math.floor(nowMs / 1000);
  const event = g.waiting === 0 && g.working === 0 ? 'end' : 'update';
  const state = { waiting: g.waiting, forLaptop: g.forLaptop, working: g.working, still: g.still };
  const aps = { timestamp, event, 'content-state': state, ...(event === 'end' ? { 'dismissal-date': timestamp } : {}) };
  return { event, urgent: event === 'update' && g.waiting > (last?.waiting ?? 0), payload: JSON.stringify({ aps }) };
}
