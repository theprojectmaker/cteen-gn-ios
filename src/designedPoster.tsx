// A poster drawn by the app from an event's own data (no uploaded image): used for events without a picture, and
// for any event the leader sets to "Designed" (its `image` field is 'design:type' or 'design:blocks').
//
//   <DesignedPoster event variant width height? />   2:3 portrait. Every size is a multiple of u = width / 360, so it is crisp
//                                                    at a 150 pt thumbnail and at full size.
//
// Only facts the event has are shown: title, time (or date), repeat/day, place, audience, price, who, and the first
// short sentence of `about`. Nothing is invented.
import React from 'react';
import { Image, StyleSheet, Text, View } from 'react-native';
import Svg, { LinearGradient, Path, Defs, Stop, Rect } from 'react-native-svg';
import { brushPath } from './brush';
import { Icon } from './icons';
import { C, F, R } from './theme';
import { capsWidth } from './look';
import { clockOf, dateRange, parseDay, prettyTime } from './when';
import { repeatLabel, type EventItem } from './store';

export type PosterVariant = 'type' | 'blocks';

/** Which designed poster an event shows, or null when it shows its picture. 'design:...' always wins; an event with no picture gets 'type'. */
export function designOf(e: Pick<EventItem, 'image' | 'poster' | 'cover' | 'fullPoster'>, hasPicture: boolean): PosterVariant | null {
  const m = /^design:(type|blocks)$/.exec((e.image || '').trim());
  if (m) return m[1] as PosterVariant;
  return hasPicture ? null : 'type';
}

function audienceLabel(e: EventItem) {
  const who = e.gender === 'girls' ? 'Girls only' : e.gender === 'boys' ? 'Boys only' : '';
  const ages = e.minAge != null && e.maxAge != null ? `Ages ${e.minAge}-${e.maxAge}` : e.minAge != null ? `Ages ${e.minAge}+` : e.maxAge != null ? `Up to age ${e.maxAge}` : '';
  return [who, ages].filter(Boolean).join(' · ');
}

const WEEKDAYS = ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'];
const MONTHS = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

/** The one short line under it all: the first sentence of the description, only when it is short enough to read at a glance. */
function tagline(about?: string): string {
  const first = (about || '').trim().split(/(?<=[.!?])\s/)[0] || '';
  if (!first) return '';
  if (first.length <= 60) return first;
  const cut = first.slice(0, 58).replace(/\s+\S*$/, '');
  return cut.length > 20 ? cut + '...' : '';
}

/** Greedy wrap of capitals into lines that each fit `width` at `size`; null when one word alone is too wide. */
function wrap(text: string, size: number, width: number): string[] | null {
  const space = capsWidth(' ', size, 0.2);
  const lines: string[] = [];
  let line = '';
  for (const word of text.trim().toUpperCase().split(/\s+/)) {
    const w = capsWidth(word, size, 0.2);
    if (w > width) return null;
    const next = line ? line + ' ' + word : word;
    if (line && capsWidth(next, size, 0.2) > width) { lines.push(line); line = word; } else line = next;
  }
  if (line) lines.push(line);
  return lines;
}

/** The biggest size (from `max` down to `min`) at which the title fits `width` x `height` in at most `maxLines` lines. */
function fitTitle(title: string, width: number, height: number, max: number, min: number, maxLines: number): { size: number; lines: string[] } {
  for (let s = max; s >= min; s -= 2) {
    const lines = wrap(title, s, width - Math.ceil(s * 0.12));
    if (lines && lines.length <= maxLines && lines.length * Math.ceil(s * 0.96) <= height) return { size: s, lines };
  }
  return { size: min, lines: wrap(title, min, 1e6) ?? [title.toUpperCase()] };
}

type Facts = {
  title: string; big: string; small: string; day: string; place: string; chips: string[]; line: string;
};
function factsOf(e: EventItem): Facts {
  const clock = clockOf(e.time);
  const d = parseDay(e.start);
  const dayWord = WEEKDAYS[d.getDay()];
  let big = '', small = '';
  if (clock) {
    const t = prettyTime(e.time); // "10:15 AM"
    const m = /^(.*?)\s*(AM|PM)$/i.exec(t);
    big = m ? m[1] : t; small = m ? m[2].toUpperCase() : '';
  } else if ((e.time || '').trim()) {
    big = (e.time || '').trim().toUpperCase();
  } else {
    big = `${MONTHS[d.getMonth()]} ${d.getDate()}`;
  }
  const day = e.repeat === 'weekly' ? repeatLabel(e).toUpperCase() : `${dayWord}, ${dateRange(e)}`;
  const chips = [audienceLabel(e), (e.who || '').trim(), (e.price || '').trim()].filter(Boolean).map((x) => x.toUpperCase());
  return { title: e.title, big, small, day, place: (e.place || '').trim(), chips, line: tagline(e.about) };
}

export function DesignedPoster({ event, variant = 'type', width, height }: { event: EventItem; variant?: PosterVariant; width: number; height?: number }) {
  const u = width / 360;
  const h = Math.round(height ?? width * 1.5);
  const f = factsOf(event);
  return variant === 'blocks' ? <Blocks f={f} u={u} w={width} h={h} /> : <Type f={f} u={u} w={width} h={h} seed={event.id.length + 3} />;
}

const MARK = require('../assets/mark.png');

function Chip({ label, u, fill, color, line }: { label: string; u: number; fill?: string; color: string; line?: string }) {
  return (
    <View style={[s.chip, { height: Math.round(28 * u), paddingHorizontal: Math.round(10 * u), borderRadius: Math.round(6 * u), backgroundColor: fill ?? 'transparent', borderWidth: line ? 1.5 : 0, borderColor: line }]}>
      <Text style={{ fontFamily: F.bold, fontSize: Math.round(15 * u), lineHeight: Math.round(20 * u), letterSpacing: 1 * u, color }} numberOfLines={1}>{label}</Text>
    </View>
  );
}

// (A) navy, a brush stroke behind the time, a big slanted title
function Type({ f, u, w, h, seed }: { f: Facts; u: number; w: number; h: number; seed: number }) {
  const pad = Math.round(24 * u);
  const head = Math.round(40 * u);
  const band = Math.round(128 * u);
  const titleH = h - (pad * 2 + head + Math.round(14 * u) + band + Math.round(46 * u) + Math.round(124 * u));
  const t = fitTitle(f.title, w - pad * 2, titleH, Math.round(84 * u), Math.round(34 * u), 3);
  const bigSize = Math.round((f.big.length > 5 ? 82 : 108) * u);
  const bw = w - Math.round(8 * u), bh = band;
  return (
    <View style={[s.poster, { width: w, height: h, borderRadius: Math.round(R.photo * u * 0.9 + 2), backgroundColor: C.card, borderWidth: 1, borderColor: C.printEdge }]}>
      <Svg width={w} height={h} style={StyleSheet.absoluteFill} pointerEvents="none">
        <Defs>
          <LinearGradient id="pt" x1="0" y1="0" x2="0" y2="1">
            <Stop offset="0" stopColor="#FFFFFF" stopOpacity={0.05} />
            <Stop offset="1" stopColor="#FFFFFF" stopOpacity={0} />
          </LinearGradient>
        </Defs>
        <Rect x="0" y="0" width={w} height={h * 0.3} fill="url(#pt)" />
      </Svg>
      <View style={{ padding: pad, flex: 1 }}>
        <View style={[s.row, { height: head }]}>
          <Image source={MARK} style={{ width: head, height: head }} resizeMode="contain" />
          <Text style={{ fontFamily: F.bold, fontSize: Math.round(15 * u), lineHeight: Math.round(20 * u), letterSpacing: 2.4 * u, color: C.sub, marginLeft: Math.round(10 * u) }}>CTEEN GREAT NECK</Text>
        </View>
        <View style={{ width: Math.round(56 * u), height: Math.max(3, Math.round(5 * u)), borderRadius: 1.5, backgroundColor: C.blue, marginTop: Math.round(14 * u), transform: [{ skewX: '-16deg' }] }} />
        <View style={{ height: titleH, justifyContent: 'center' }}>
          {t.lines.map((l, i) => (
            <Text key={i} numberOfLines={1} style={{ fontFamily: F.display, fontSize: t.size, lineHeight: Math.ceil(t.size * 0.96), color: C.ink, paddingRight: Math.ceil(t.size * 0.12), letterSpacing: 0.2 }}>{l}</Text>
          ))}
        </View>
        <View style={{ height: band, marginHorizontal: -pad, justifyContent: 'center' }}>
          <Svg width={bw} height={bh} style={{ position: 'absolute', left: 0, top: 0 }}>
            <Path d={brushPath(bw, bh, seed)} fill={C.orange} />
          </Svg>
          <View style={[s.row, { alignItems: 'baseline', paddingLeft: pad, paddingBottom: Math.round(6 * u) }]}>
            <Text numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.6} style={{ fontFamily: F.num, fontSize: bigSize, lineHeight: Math.ceil(bigSize * 0.93), color: C.onOrange, paddingRight: Math.ceil(bigSize * 0.1) }}>{f.big}</Text>
            {f.small ? <Text style={{ fontFamily: F.display, fontSize: Math.round(40 * u), lineHeight: Math.round(44 * u), color: C.onOrange, marginLeft: Math.round(6 * u), paddingRight: 6 }}>{f.small}</Text> : null}
          </View>
        </View>
        <Text numberOfLines={1} style={{ fontFamily: F.bold, fontSize: Math.round(24 * u), lineHeight: Math.round(30 * u), letterSpacing: 2 * u, color: C.blue, marginTop: Math.round(14 * u) }}>{f.day}</Text>
        <View style={{ flex: 1 }} />
        {f.line ? <Text numberOfLines={1} style={{ fontSize: Math.round(15 * u), lineHeight: Math.round(20 * u), color: C.sub, marginBottom: Math.round(10 * u) }}>{f.line}</Text> : null}
        {f.place ? (
          <View style={[s.row, { marginBottom: Math.round(10 * u) }]}>
            <Icon name="pin" size={Math.round(22 * u)} color={C.orange} />
            <Text numberOfLines={1} style={{ fontFamily: F.bold, fontSize: Math.round(22 * u), lineHeight: Math.round(28 * u), letterSpacing: 0.6, color: C.ink, marginLeft: Math.round(8 * u), flexShrink: 1 }}>{f.place.toUpperCase()}</Text>
          </View>
        ) : null}
        <View style={[s.row, { gap: Math.round(8 * u) }]}>
          {f.chips.slice(0, 3).map((c) => <Chip key={c} label={c} u={u} color={C.blue} line={C.blue} />)}
        </View>
      </View>
    </View>
  );
}

// (B) three flat blocks, like the CTeen mark: cyan title, orange time, navy where and for whom
function Blocks({ f, u, w, h }: { f: Facts; u: number; w: number; h: number }) {
  const pad = Math.round(22 * u);
  const h1 = Math.round(h * 0.4), h2 = Math.round(h * 0.33), h3 = h - h1 - h2;
  const t = fitTitle(f.title, w - pad * 2, h1 - pad * 2 - Math.round(44 * u), Math.round(76 * u), Math.round(32 * u), 3);
  const bigSize = Math.round((f.big.length > 5 ? 76 : 104) * u);
  return (
    <View style={[s.poster, { width: w, height: h, borderRadius: Math.round(R.photo * u * 0.9 + 2), backgroundColor: C.bg }]}>
      <View style={{ height: h1, backgroundColor: C.blue, padding: pad }}>
        <View style={[s.row, { height: Math.round(36 * u) }]}>
          <View style={{ width: Math.round(40 * u), height: Math.round(40 * u), borderRadius: Math.round(8 * u), backgroundColor: C.bg, alignItems: 'center', justifyContent: 'center' }}><Image source={MARK} style={{ width: Math.round(32 * u), height: Math.round(32 * u) }} resizeMode="contain" /></View>
          <Text style={{ fontFamily: F.bold, fontSize: Math.round(15 * u), lineHeight: Math.round(20 * u), letterSpacing: 2.4 * u, color: C.onBlue, marginLeft: Math.round(10 * u) }}>CTEEN GREAT NECK</Text>
        </View>
        <View style={{ flex: 1, justifyContent: 'flex-end' }}>
          {t.lines.map((l, i) => (
            <Text key={i} numberOfLines={1} style={{ fontFamily: F.display, fontSize: t.size, lineHeight: Math.ceil(t.size * 0.96), color: C.onBlue, paddingRight: Math.ceil(t.size * 0.12), letterSpacing: 0.2 }}>{l}</Text>
          ))}
        </View>
      </View>
      <View style={{ height: h2, backgroundColor: C.orange, paddingHorizontal: pad, justifyContent: 'center' }}>
        <Text numberOfLines={1} style={{ fontFamily: F.bold, fontSize: Math.round(22 * u), lineHeight: Math.round(28 * u), letterSpacing: 2 * u, color: C.onOrange }}>{f.day}</Text>
        <View style={[s.row, { alignItems: 'baseline' }]}>
          <Text numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.6} style={{ fontFamily: F.num, fontSize: bigSize, lineHeight: Math.ceil(bigSize * 0.93), color: C.onOrange, paddingRight: Math.ceil(bigSize * 0.1) }}>{f.big}</Text>
          {f.small ? <Text style={{ fontFamily: F.display, fontSize: Math.round(40 * u), lineHeight: Math.round(44 * u), color: C.onOrange, marginLeft: Math.round(6 * u), paddingRight: 6 }}>{f.small}</Text> : null}
        </View>
      </View>
      <View style={{ height: h3, backgroundColor: C.bg, padding: pad, justifyContent: 'center' }}>
        {f.place ? (
          <View style={[s.row, { marginBottom: Math.round(10 * u) }]}>
            <Icon name="pin" size={Math.round(24 * u)} color={C.blue} />
            <Text numberOfLines={2} style={{ fontFamily: F.bold, fontSize: Math.round(24 * u), lineHeight: Math.round(28 * u), letterSpacing: 0.6, color: C.ink, marginLeft: Math.round(8 * u), flexShrink: 1 }}>{f.place.toUpperCase()}</Text>
          </View>
        ) : null}
        {f.line ? <Text numberOfLines={1} style={{ fontSize: Math.round(15 * u), lineHeight: Math.round(20 * u), color: C.sub, marginBottom: Math.round(10 * u) }}>{f.line}</Text> : null}
        <View style={[s.row, { gap: Math.round(8 * u) }]}>
          {f.chips.slice(0, 3).map((c) => <Chip key={c} label={c} u={u} fill={C.blue} color={C.onBlue} />)}
        </View>
      </View>
    </View>
  );
}

const s = StyleSheet.create({
  poster: { overflow: 'hidden' },
  row: { flexDirection: 'row', alignItems: 'center' },
  chip: { alignItems: 'center', justifyContent: 'center' },
});
