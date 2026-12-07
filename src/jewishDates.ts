// Shabbat and holiday times for the calendar, from Hebcal for the chapter's zip code. Saved on the phone
// so a month that was seen once still shows without a connection.
import { useEffect, useState } from 'react';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { sunTimes, nyTime } from './zmanim';

type Item = { date: string; category: string; subcat?: string; title: string; memo?: string; yomtov?: boolean };

/** One line of a day: "Shabbat starts  4:09 PM". */
export type DayTime = { label: string; time: string };
/** A Shabbat or a holiday: the days it covers (YYYY-MM-DD) and when it starts and ends. */
export type Span = { name: string; from: string; to: string; starts: string; ends: string; startDay: string; shabbat: boolean };
export type JewishMonth = { days: Record<string, DayTime[]>; holidayDays: Record<string, true>; spans: Span[] };

const EMPTY: JewishMonth = { days: {}, holidayDays: {}, spans: [] };
const SKIP = /Chag HaBanot|LaBehemot|Selichot|Katan|Pesach Sheni|Rosh Chodesh/i;

const shift = (ymd: string, n: number) => new Date(Date.parse(ymd + 'T12:00:00Z') + n * 864e5).toISOString().slice(0, 10);
const dow = (ymd: string) => new Date(ymd + 'T12:00:00Z').getUTCDay();
const day = (i: Item) => i.date.slice(0, 10);
const clock = (i?: Item) => (i && i.date.length > 10 ? nyTime(Date.parse(i.date)) : '');
const sunset = (ymd: string) => nyTime(sunTimes(ymd).set);
// "Chanukah: 3 Candles", "Pesach IV (CH''M)", "Erev Pesach" all belong to one holiday
const holidayName = (t: string) => t.replace(/^Erev /, '').replace(/: .*$/, '').replace(/ [IVX]+( \(.*\))?$/, '').replace(/ \d{4}$/, '');

export function readJewish(items: Item[]): JewishMonth {
  const days: JewishMonth['days'] = {};
  const holidayDays: JewishMonth['holidayDays'] = {};
  const add = (d: string, label: string, time: string) => { (days[d] ??= []).push({ label, time }); };
  const candles: Record<string, Item> = {};
  const havdalah: Record<string, Item> = {};
  const fasts: Record<string, { begins?: Item; ends?: Item }> = {};
  for (const i of items) {
    if (i.category === 'candles') candles[day(i)] = i;
    if (i.category === 'havdalah') havdalah[day(i)] = i;
    if (i.title === 'Fast begins') (fasts[day(i)] ??= {}).begins = i;
    if (i.title === 'Fast ends') (fasts[day(i)] ??= {}).ends = i;
  }
  const holidays = items.filter((i) => i.category === 'holiday' && !SKIP.test(i.title));

  for (const [d, i] of Object.entries(candles)) add(d, dow(d) === 5 ? 'Shabbat starts' : 'Candle lighting', clock(i));
  for (const [d, i] of Object.entries(havdalah)) add(d, dow(d) === 6 ? 'Shabbat ends' : 'Holiday ends', clock(i));
  for (const h of holidays) {
    const d = day(h);
    holidayDays[d] = true;
    const f = fasts[d];
    if (h.subcat === 'fast' && f) add(d, h.title, [clock(f.begins), clock(f.ends)].filter(Boolean).join(' to '));
    else if (h.date.length > 10) add(d, h.title, clock(h));
    else add(d, h.title, '');
  }

  // group the days of each holiday
  const groups: { name: string; list: Item[] }[] = [];
  for (const h of holidays.filter((x) => !/^Erev /.test(x.title))) {
    const name = holidayName(h.title);
    const g = groups.find((x) => x.name === name && day(h) <= shift(day(x.list[x.list.length - 1]), 2));
    if (g) g.list.push(h); else groups.push({ name, list: [h] });
  }
  const spans: Span[] = groups.map(({ name, list }) => {
    const first = list[0], last = list[list.length - 1];
    const from = day(first), to = day(last);
    const f = fasts[from];
    // a fast has its own times; a holiday with a time on it (Chanukah) starts that evening; the rest start the evening before
    if (first.subcat === 'fast' && f) return { name, from, to, startDay: from, starts: clock(f.begins), ends: clock(fasts[to]?.ends), shabbat: false };
    const startDay = first.date.length > 10 ? from : shift(from, -1);
    const starts = first.date.length > 10 ? clock(first) : candles[startDay] ? clock(candles[startDay]) : sunset(startDay);
    const ends = havdalah[to] ? clock(havdalah[to]) : sunset(to);
    return { name, from, to, startDay, starts, ends, shabbat: false };
  });
  for (const [d, i] of Object.entries(candles)) {
    if (dow(d) !== 5) continue;
    const sat = shift(d, 1);
    // when a holiday begins on Saturday night there is no havdalah: Shabbat ends at that candle lighting
    spans.push({ name: 'Shabbat', from: d, to: sat, startDay: d, starts: clock(i), ends: clock(havdalah[sat] || candles[sat]), shabbat: true });
  }
  spans.sort((a, b) => a.startDay.localeCompare(b.startDay) || Number(a.shabbat) - Number(b.shabbat));
  return { days, holidayDays, spans };
}

const memory: Record<string, Item[]> = {};

/** The Shabbat and holiday times around month `m` (0-11) of year `y`. */
export function useJewishMonth(zip: string, y: number, m: number): JewishMonth {
  const from = new Date(Date.UTC(y, m, -9)).toISOString().slice(0, 10);
  const to = new Date(Date.UTC(y, m + 1, 10)).toISOString().slice(0, 10);
  const key = `cteengn.jewish.${zip}.${from}`;
  const [items, setItems] = useState<{ key: string; list: Item[] } | null>(null);
  useEffect(() => {
    let alive = true;
    const show = (list: Item[]) => { if (alive) setItems({ key, list }); };
    if (memory[key]) { show(memory[key]); return () => { alive = false; }; }
    AsyncStorage.getItem(key).then((s) => { if (s && !memory[key]) show(JSON.parse(s)); }).catch(() => {});
    fetch(`https://www.hebcal.com/hebcal?v=1&cfg=json&maj=on&min=on&mf=on&c=on&M=on&geo=zip&zip=${zip}&start=${from}&end=${to}`)
      .then((r) => r.json())
      .then((j) => {
        const list: Item[] = (j.items ?? []).map((i: Item) => ({ date: i.date, category: i.category, subcat: i.subcat, title: i.title, yomtov: i.yomtov }));
        if (!list.length) return;
        memory[key] = list;
        show(list);
        AsyncStorage.setItem(key, JSON.stringify(list)).catch(() => {});
      })
      .catch(() => {});
    return () => { alive = false; };
  }, [key]);
  return items && items.key === key ? readJewish(items.list) : EMPTY;
}
