// The counts the backend pushes to the iPhone's Lock Screen activity
// (convex/glance.ts), which must match the phone's own count of the same
// rows: both run shared/cases/queue-counts.json.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { glanceOf, sameGlance, STILL_MAX, type GlanceRow } from '../../../convex/glance.ts';

const REPO = path.resolve(import.meta.dirname, '..', '..', '..');
type Case = { name: string; input: { threads: GlanceRow[] }; expect: { waiting: number; forLaptop: number; working: number; still: string[] } };
const file = JSON.parse(fs.readFileSync(path.join(REPO, 'shared/cases/queue-counts.json'), 'utf8')) as { now: string; cases: Case[] };

test('the shared cases: the backend counts the queue as the phone does', () => {
  assert.ok(file.cases.length >= 15);
  for (const c of file.cases) {
    assert.deepEqual(glanceOf(c.input.threads, Date.parse(file.now)), { ...c.expect, still: [...c.expect.still].sort() }, c.name);
  }
});

test('a push names at most STILL_MAX open asks, and still counts them all', () => {
  const rows = Array.from({ length: STILL_MAX + 5 }, (_, i) => ({ threadId: `t${i}`, status: 'waiting', pendingApproval: { approvalId: `a${i}` } }));
  const g = glanceOf(rows, 0);
  assert.equal(g.waiting, STILL_MAX + 5);
  assert.equal(g.still.length, STILL_MAX);
});

test('what was sent is compared whole: a count or an open ask changing is a change', () => {
  const a = { waiting: 1, forLaptop: 0, working: 2, still: ['t|a'] };
  assert.equal(sameGlance(a, { ...a, still: ['t|a'] }), true);
  assert.equal(sameGlance(a, { ...a, working: 3 }), false);
  assert.equal(sameGlance(a, { ...a, still: ['t|b'] }), false);
});

// ---------------------------------------------------------------- the backend's side
// A phone registers its activity's token, a thread write that moves the
// counts books one push, and what was sent is remembered (glancePush.ts).
import { call, load, memoryBackend, outcome, THREAD_BASICS } from '../helpers/convex-memory.ts';
import { activityPush, glanceMoved, STILL_KEY } from '../../../convex/glance.ts';

const sync = load('sync');
const phone = load('phone');
const glancePush = load('glancePush');
const { sha256 } = load('lib') as { sha256: (s: string) => Promise<string> };
const OWNER = 'owner-key';
const TOKEN = 'phone-token';
const DAY = 24 * 60 * 60_000;
const APNS = 'ab'.repeat(32);
const ACTIVITY = 'cd'.repeat(80);

async function setup() {
  process.env.RUNNER_KEY = OWNER;
  const b = memoryBackend();
  const now = Date.now();
  const tokenId = await b.ctx.db.insert('tokens', { hash: await sha256(TOKEN), name: 'iphone', kind: 'phone', expiresAt: now + 100 * DAY, createdAt: now });
  await b.ctx.db.insert('tokens', { hash: await sha256('other'), name: 'ipad', kind: 'phone', expiresAt: now + 100 * DAY, createdAt: now });
  await b.ctx.db.insert('backendMarks', { name: 'limits-2026-11-07' });
  await b.ctx.db.insert('backendMarks', { name: 'limits-2026-11-07-done' });
  await call(b.ctx, phone.registerDevice, { token: TOKEN, apnsToken: APNS, environment: 'production' });
  return Object.assign(b, { tokenId });
}
const booked = (b: ReturnType<typeof memoryBackend>) => (b.scheduled as { fn: unknown }[]).filter((s) => String(s.fn).endsWith('push.glance')).length;
const write = (b: ReturnType<typeof memoryBackend>, id: string, extra: Record<string, unknown>) =>
  call(b.ctx, sync.upsertThreads, { key: OWNER, threads: [{ threadId: id, runnerId: 'mac1', ...THREAD_BASICS, title: id, view: 'inbox', needsYou: false, ...extra }] });
const card = (id: string) => ({ needsYou: true, status: 'waiting', pendingApproval: { approvalId: id, kind: 'approval', name: 'Bash', title: 'Run a command', options: ['allow', 'deny'] } });

test('a phone registers its activity on its own registration, and takes it away', async () => {
  const b = await setup();
  await call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: ACTIVITY.toUpperCase() });
  assert.equal(b.rows('devices')[0].activity.token, ACTIVITY, 'in lower case, one spelling');
  assert.equal(b.rows('glanceWatch').length, 1);
  assert.equal(await outcome(call(b.ctx, phone.registerActivity, { token: 'other', apnsToken: APNS, activityToken: ACTIVITY })), 'notFound', "not on another pairing's phone");
  assert.equal(await outcome(call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: 'not hex at all' })), 'invalid');
  assert.equal(await outcome(call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: 'a'.repeat(5000) })), 'invalid');
  await call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: null });
  assert.equal(b.rows('devices')[0].activity, undefined);
});

test('with no activity registered, thread writes book nothing', async () => {
  const b = await setup();
  await write(b, 'T', card('ap1'));
  assert.equal(booked(b), 0);
  assert.equal(b.rows('glanceWatch').length, 0);
});

test('a write that moves the counts books one push, and a burst books no more', async () => {
  const b = await setup();
  await call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: ACTIVITY });
  await write(b, 'T', {});
  assert.equal(booked(b), 0, 'a new idle thread changes no count');
  await write(b, 'T', card('ap1'));
  assert.equal(booked(b), 1);
  await write(b, 'T', { ...card('ap1'), preview: 'a new line' });
  await write(b, 'U', card('ap2'));
  await write(b, 'T', { status: 'running' });
  assert.equal(booked(b), 1, 'one is already on its way');
  const s = await call(b.ctx, glancePush.state, {});
  assert.deepEqual(s.glance, { waiting: 1, forLaptop: 0, working: 1, still: ['U|ap2'] });
  assert.deepEqual(s.targets, [{ apnsToken: APNS, environment: 'production', activityToken: ACTIVITY }]);
  assert.equal(s.last, undefined);
});

test('what was sent is remembered, and the next push waits out the gap', async (tc) => {
  let now = Date.parse('2026-12-13T10:00:00Z');
  tc.mock.method(Date, 'now', () => now);
  const b = await setup();
  await call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: ACTIVITY });
  await write(b, 'T', card('ap1'));
  const first = (await call(b.ctx, glancePush.state, {})).glance;
  now += glancePush.GLANCE_SETTLE_MS;
  await call(b.ctx, glancePush.sent, { glance: first, over: [] });
  assert.deepEqual(b.rows('glanceWatch')[0].last, first);
  assert.equal(b.rows('glanceWatch')[0].dueAt, undefined, 'nothing changed while it was sending');
  assert.equal(booked(b), 1);
  now += 1000;
  await write(b, 'T', { status: 'running' });
  assert.equal(booked(b), 2);
  assert.equal(b.rows('glanceWatch')[0].dueAt, now - 1000 + glancePush.GLANCE_GAP_MS, 'a minute after the last one');
});

test('a change that lands while a push is sending books the next', async () => {
  const b = await setup();
  await call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: ACTIVITY });
  await write(b, 'T', card('ap1'));
  const sending = (await call(b.ctx, glancePush.state, {})).glance;
  await write(b, 'U', card('ap2'));
  assert.equal(booked(b), 1, 'let pass, for the one already booked');
  await call(b.ctx, glancePush.sent, { glance: sending, over: [] });
  assert.equal(booked(b), 2);
});

test('a phone whose activity is over is forgotten, and with none left nothing is watched', async () => {
  const b = await setup();
  await call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: ACTIVITY });
  await write(b, 'T', card('ap1'));
  await call(b.ctx, glancePush.sent, { glance: { waiting: 0, forLaptop: 0, working: 0, still: [] }, over: [APNS] });
  assert.equal(b.rows('devices')[0].activity, undefined);
  assert.equal(b.rows('glanceWatch').length, 0);
  await write(b, 'T', { status: 'running' });
  assert.equal(booked(b), 1, 'no more booked');
});

test("a revoked pairing's activity gets no pushes", async () => {
  const b = await setup();
  await call(b.ctx, phone.registerActivity, { token: TOKEN, apnsToken: APNS, activityToken: ACTIVITY });
  await b.ctx.db.patch(b.tokenId, { revokedAt: Date.now() });
  assert.deepEqual((await call(b.ctx, glancePush.state, {})).targets, []);
});

test('only where a thread is counted, or the ask it is on, moves the counts', () => {
  const idle = { threadId: 'T', status: 'idle' };
  const asking = { threadId: 'T', status: 'waiting', pendingApproval: { approvalId: 'a1' } };
  assert.equal(glanceMoved(null, idle, 0), false);
  assert.equal(glanceMoved(null, asking, 0), true);
  assert.equal(glanceMoved(asking, asking, 0), false);
  assert.equal(glanceMoved(asking, { ...asking, pendingApproval: { approvalId: 'a2' } }, 0), true, 'a new ask on the same thread');
  assert.equal(glanceMoved(asking, { ...asking, forLaptopAt: '2026-12-13T09:00:00Z' }, 0), true);
  assert.equal(glanceMoved(asking, { ...asking, view: 'den' }, 0), true, 'archived out of the inbox');
  assert.equal(glanceMoved(idle, { ...idle, status: 'running' }, 0), true);
});

test('the push is counts and ids, an update or an end, and urgent only when more is waiting', () => {
  const now = Date.parse('2026-12-13T10:00:00Z');
  const g = { waiting: 2, forLaptop: 1, working: 0, still: ['a|ap1', 'c|asks:7'] };
  const p = activityPush(g, { waiting: 1, forLaptop: 0, working: 0, still: ['a|ap1'] }, now);
  assert.equal(p.event, 'update');
  assert.equal(p.urgent, true);
  assert.deepEqual(JSON.parse(p.payload), { aps: { timestamp: now / 1000, event: 'update', 'content-state': g } });
  assert.equal(activityPush(g, g, now).urgent, false);
  assert.equal(activityPush({ ...g, waiting: 0, working: 1 }, g, now).event, 'update', 'still working: it stays up');
  const end = activityPush({ waiting: 0, forLaptop: 3, working: 0, still: [] }, g, now);
  assert.equal(end.event, 'end');
  assert.equal(end.urgent, false);
  assert.equal(JSON.parse(end.payload).aps['dismissal-date'], now / 1000);
});

test("a card id that isn't shaped like an id is never named in a push", () => {
  const rows = [
    { threadId: 'T', status: 'waiting', pendingApproval: { approvalId: 'rm -rf / and other words' } },
    { threadId: 'U', status: 'waiting', pendingApproval: { approvalId: 'toolu_01AbC-9.x:y' } },
  ];
  const g = glanceOf(rows, 0);
  assert.equal(g.waiting, 2);
  assert.deepEqual(g.still, ['U|toolu_01AbC-9.x:y']);
  assert.ok(g.still.every((k) => STILL_KEY.test(k)));
});
