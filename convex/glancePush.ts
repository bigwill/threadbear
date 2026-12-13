// Keeping the iPhone's Lock Screen activity current while its app is closed
// (docs/convex-backend.md, "The queue on the Lock Screen"). A phone with an
// activity showing registers its push token (phone:registerActivity); a
// thread write that changes the counts (glance.ts glanceMoved) books one
// push:glance, a few seconds on so a burst of writes sends once, and never
// more than one a minute: they share the relay's hourly allowance with the
// notifications, and Apple budgets them too.
import { v } from 'convex/values';
import { internal } from './_generated/api';
import { internalMutation, internalQuery, type MutationCtx, type QueryCtx } from './_generated/server';
import { glanceOf, sameGlance, type Glance } from './glance';
import { hasLiveToken } from './pushTargets';
import type { Id } from './_generated/dataModel';

// How long after a change the push goes, so a turn ending (several writes) sends one.
export const GLANCE_SETTLE_MS = 4_000;
// The least time between two pushes.
export const GLANCE_GAP_MS = 60_000;
// A booked push this late never ran (a failed action): book another.
const GLANCE_LOST_MS = 5 * 60_000;
// The most inbox rows one count reads.
const GLANCE_ROWS_MAX = 2_000;

export const vGlance = v.object({ waiting: v.number(), forLaptop: v.number(), working: v.number(), still: v.array(v.string()) });

async function counted(ctx: QueryCtx, now: number): Promise<Glance> {
  // Newest first, and no more than an inbox could sensibly hold: each
  // runner's is capped (sync.ts CAP.threadsInView).
  const rows = await ctx.db.query('threads').withIndex('by_view_activity', (q) => q.eq('view', 'inbox')).order('desc').take(GLANCE_ROWS_MAX);
  return glanceOf(rows, now);
}

// The row exists only while some phone has an activity registered, so a
// deployment with none pays one empty read per changed thread and no more.
export async function watchGlance(ctx: MutationCtx): Promise<void> {
  if (!(await ctx.db.query('glanceWatch').first())) await ctx.db.insert('glanceWatch', {});
}

async function book(ctx: MutationCtx, watch: { _id: Id<'glanceWatch'>; sentAt?: number }, now: number): Promise<void> {
  const dueAt = Math.max(now + GLANCE_SETTLE_MS, (watch.sentAt ?? 0) + GLANCE_GAP_MS);
  await ctx.db.patch('glanceWatch', watch._id, { dueAt });
  await ctx.scheduler.runAfter(dueAt - now, internal.push.glance, {});
}

// Called by a thread write that moved the counts (sync:upsertThreads).
export async function glanceSoon(ctx: MutationCtx, now: number): Promise<void> {
  const watch = await ctx.db.query('glanceWatch').first();
  if (!watch) return;
  if (watch.dueAt !== undefined && watch.dueAt > now - GLANCE_LOST_MS) return;
  await book(ctx, watch, now);
}

// What push:glance needs: the counts now, the counts last sent, and the
// activities to send to. Only an iPhone whose pairing token is still good.
export const state = internalQuery({
  args: {},
  returns: v.object({
    glance: vGlance,
    last: v.optional(vGlance),
    targets: v.array(v.object({ apnsToken: v.string(), environment: v.union(v.literal('sandbox'), v.literal('production')), activityToken: v.string() })),
  }),
  handler: async (ctx) => {
    const now = Date.now();
    const watch = await ctx.db.query('glanceWatch').first();
    const tokens = await ctx.db.query('tokens').collect();
    const targets = [];
    for await (const d of ctx.db.query('devices')) {
      if (!d.activity || d.platform || !hasLiveToken(d, tokens, now)) continue;
      targets.push({ apnsToken: d.apnsToken, environment: d.environment, activityToken: d.activity.token });
    }
    return { glance: await counted(ctx, now), ...(watch?.last ? { last: watch.last } : {}), targets };
  },
});

// After push:glance: what it sent (nothing when the counts were as last
// sent), and the phones whose activity is over (ended by this push, or a
// token Apple says is gone). A change that landed while it was sending
// books the next one here, as glanceSoon let it pass for the one booked.
export const sent = internalMutation({
  args: { glance: v.optional(vGlance), over: v.array(v.string()) },
  returns: v.null(),
  handler: async (ctx, { glance, over }) => {
    const now = Date.now();
    for (const apnsToken of over) {
      const d = await ctx.db.query('devices').withIndex('by_apnsToken', (q) => q.eq('apnsToken', apnsToken)).unique();
      if (d?.activity) await ctx.db.patch('devices', d._id, { activity: undefined });
    }
    const watch = await ctx.db.query('glanceWatch').first();
    if (!watch) return null;
    let showing = false;
    for await (const d of ctx.db.query('devices')) if (d.activity) showing = true;
    if (!showing) {
      await ctx.db.delete('glanceWatch', watch._id);
      return null;
    }
    const last = glance ?? watch.last;
    const sentAt = glance ? now : watch.sentAt;
    await ctx.db.replace('glanceWatch', watch._id, { ...(last ? { last } : {}), ...(sentAt !== undefined ? { sentAt } : {}) });
    if (!last || !sameGlance(await counted(ctx, now), last)) await book(ctx, { _id: watch._id, sentAt }, now);
    return null;
  },
});
