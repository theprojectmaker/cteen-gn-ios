import { useSyncExternalStore } from 'react';
import { clockOf, clockText, dateRange, daysAway, parseDay, whenWords } from './when';
import type { EventItem } from './store';

// The words that say when an event is. A weekly event whose session is over for now (so its next date is a week away)
// says "NEXT SUNDAY · 10:15 AM" instead of just the date.
export function tagFor(e: EventItem, now: number): string {
  if (e.repeat === 'weekly' && daysAway(e.start, now) >= 6) {
    const d = parseDay(e.start);
    const clock = clockOf(e.time);
    const day = ['SUNDAY', 'MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY'][d.getDay()];
    return `NEXT ${day}${clock ? ' · ' + clockText(clock) : ' · ' + dateRange(e)}`;
  }
  return whenWords(e, now);
}

/** The short first line of the top bar: "TONIGHT · 6:00 PM", "HAPPENING NOW", "SUN · 10:15 AM". */
export function shortWhen(tag: string): string {
  return tag.replace(/\s+AT\s+/i, ' · ').replace(/\bTHIS (\w{3})\w*/i, '$1').replace(/\bNEXT (\w{3})\w*/i, 'NEXT $1');
}

// What the top bar shows while Home is on screen: the event of the carousel page the teen is looking at. Home sets it
// (and clears it when it loses focus); every other tab's bar shows the next event instead.
export type Headline = { id: string; title: string; line: string } | null;
let current: Headline = null;
const subs = new Set<() => void>();
export function setHeadline(h: Headline) {
  if (current === h || (current && h && current.id === h.id && current.line === h.line && current.title === h.title)) return;
  current = h;
  subs.forEach((f) => f());
}
export const useHeadline = (): Headline => useSyncExternalStore((cb) => { subs.add(cb); return () => { subs.delete(cb); }; }, () => current, () => current);
