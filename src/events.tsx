import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { useFocusEffect } from 'expo-router';
import { Image, Pressable, ScrollView, StyleSheet, Text, View, useWindowDimensions, type NativeScrollEvent, type NativeSyntheticEvent } from 'react-native';
import { C, R, SP, T, display, numeral } from './theme';
import { Icon } from './icons';
import { calendarUrl, challengeFits, countdown, dateLabel, eventState, goingKey, open, repeatLabel, upcoming, useRsvp, useStore, type EventItem } from './store';
import { parseDay } from './when';
import { audienceLabel, Card, Chips, Empty, EventCard, SaveHeart } from './ui';
import { FitImage } from './trim';
import { BrushTag, ErrorState, GalleryBars, SkeletonList, StatusChip, Hairline, Label, Photo, Slab, eventPicture, pictureFallback, showsWhole, useAspect, whenTag } from './look';
import { NameGate } from './rewards';
import { InviteCards } from './invites';

// ───────────────────────── Events ─────────────────────────
const EVENT_FILTERS = ['All', 'Great Neck', 'Saved'] as const;

export function Events() {
  const { saved, content, fits, age, markEventsSeen, gender, leader, setAdminOpen, setAdminTask, online, refresh } = useStore();
  const notForMe = content.challenges.filter((c) => c.active && !challengeFits(c, gender));
  useFocusEffect(useCallback(() => { markEventsSeen(); }, [markEventsSeen]));
  const [f, setF] = useState<(typeof EVENT_FILTERS)[number]>('All');
  // Featured (priority) events first, then by date.
  const dayKey = new Date().toDateString();
  // computed again only when the data, the viewer, the filter or the day changes (so the cards below can skip redraws)
  const allUp = useMemo(() => upcoming(content.events).filter(fits), [content.events, gender, age, dayKey]);
  const list = useMemo(() => allUp.filter((e) => (f === 'All' ? true : f === 'Saved' ? saved.includes(e.id) : f === 'Great Neck' ? e.scope === 'gn' : e.scope === 'intl')).sort((a, b) => (b.priority ? 1 : 0) - (a.priority ? 1 : 0)), [allUp, f, saved]);
  return (
    <>
      <View style={st.head}>
        <Text style={[T.h1, { flexShrink: 1 }]}>Events</Text>
        {leader ? <Slab kind="orange" size="md" icon="plus" label="New event" onPress={() => { setAdminTask('event'); setAdminOpen(true); }} accessibilityLabel="New event: open the event form" /> : null}
      </View>
      <Text style={[T.small, { marginTop: 4, marginBottom: 12 }]}>{(() => { const all = allUp; const gn = all.filter((e) => e.scope === 'gn').length; return all.length ? `${all.length} coming up${gn ? ` · ${gn} in Great Neck` : ''}` : "What's coming up in Great Neck and around CTeen"; })()}</Text>
      <InviteCards eventOnly />
      <Chips tabs options={EVENT_FILTERS} value={f} onChange={setF} />
      <View style={{ marginTop: 16 }}>
        {list.map((e, i) => (
          <View key={e.id}>
            {i > 0 ? <Hairline strong style={{ marginTop: 24, marginBottom: 24 }} /> : null}
            <EventCard e={e} />
          </View>
        ))}
      </View>
      {f === 'All' && notForMe.length ? (
        <View style={{ marginTop: 32, gap: 12 }}>
          {notForMe.map((c) => (
            <View key={c.id} style={st.notApplicable} accessibilityLabel={`${c.title}. For boys, not applicable.`}>
              <View style={st.naIcon}><Icon name="tefillin" size={22} color={C.faint} stroke={2} /></View>
              <View style={{ flex: 1 }}>
                <Text style={[T.h3, { color: C.sub }]}>{c.title}</Text>
                <Text style={T.small}>For boys</Text>
              </View>
              <View style={st.naPill}><Text style={st.naText}>Not applicable</Text></View>
            </View>
          ))}
        </View>
      ) : null}
      {list.length === 0 && online === null && !content.events.length ? <SkeletonList rows={2} tall /> : null}
      {list.length === 0 && online === false && !content.events.length ? <ErrorState title="Can't load events" body="You seem to be offline. Your events will show up once you are back online." onRetry={() => refresh(true)} /> : null}
      {list.length === 0 && !(online === null && !content.events.length) && !(online === false && !content.events.length) ? (
        <Empty icon={f === 'Saved' ? 'heart' : 'calendar'} title={f === 'Saved' ? 'No saved events yet' : 'Nothing here right now'} body={f === 'Saved' ? 'Tap the heart on an event to keep it here.' : 'New events are on the way. Check the feed.'} />
      ) : null}
    </>
  );
}

// Event details, shown in a slide-up sheet (app/event/[id].tsx). One column on the 18 pt gutter:
// the picture whole, when it is, what it is, the facts, how to join, about, and the extras.
// `onSite` shows a website inside the pop-up this page is already in, so booking never opens a second window.
export function EventDetails({ e, onSite }: { e: EventItem; onSite?: (url: string) => void }) {
  const when = (repeatLabel(e) || dateLabel(e)) + (e.time ? ` · ${e.time}` : '');
  const facts: { label: string; value: string }[] = [
    { label: 'When', value: when },
    ...(e.place ? [{ label: 'Where', value: e.place }] : []),
    ...(e.price ? [{ label: 'Price', value: e.price }] : []),
    ...(audienceLabel(e) ? [{ label: 'For', value: audienceLabel(e) }] : []),
    { label: e.repeat === 'weekly' ? 'Next' : 'Starts', value: e.repeat === 'weekly' ? `${dateLabel(e)} · ${countdown(e)}` : countdown(e) },
  ];
  return (
    <View style={st.page}>
      <EventPicture e={e} />
      <View style={st.tagRow}>
        <BrushTag label={whenTag(e)} style={st.tag} />
        <SaveHeart id={e.id} />
      </View>
      {eventState(e) ? <StatusChip state={eventState(e)!} style={{ marginTop: 12 }} /> : null}
      <Text style={st.title} accessibilityRole="header">{e.title}</Text>
      <Text style={st.scope}>{e.scope === 'gn' ? 'Great Neck' : 'International'}</Text>

      <View style={st.facts}>
        {facts.map((f, i) => (
          <View key={f.label} style={[st.fact, i < facts.length - 1 && st.rule]}>
            <Text style={st.factLabel}>{f.label}</Text>
            <Text style={st.factValue}>{f.value}</Text>
          </View>
        ))}
      </View>

      <View style={st.block}>{e.signup === 'app' ? <InAppSignup e={e} /> : <WebsiteSignup e={e} onSite={onSite} />}</View>

      {e.who ? <Para title="Who it's for" body={e.who} /> : null}
      {e.about ? <Para title="About" body={e.about} /> : null}

      <View style={st.block}>
        <Action icon="calendar" label="Add to Apple Calendar" onPress={() => open(calendarUrl(e))} />
        {e.place ? <Action icon="pin" label="Get directions" onPress={() => open('https://maps.apple.com/?q=' + encodeURIComponent(e.place!))} last={!(e.signup === 'app' && e.payUrl)} /> : null}
        {e.signup === 'app' && e.payUrl ? <TicketAction e={e} onSite={onSite} /> : null}
      </View>
    </View>
  );
}

// The picture area: one picture shown whole (a poster at its own shape on a flat panel, a photograph
// full width, or the date), or, when the event has more photos, a gallery you swipe through with the
// cover or poster first and slanted bars under it.
// The tear-off overlay (ticketRip.tsx) listens here for the rectangle of the picture on the event page.
export const pictureSlot: { report: ((r: { x: number; y: number; w: number; h: number }) => void) | null } = { report: null };

function EventPicture({ e }: { e: EventItem }) {
  const win = useWindowDimensions();
  const picture = eventPicture(e);
  const ratio = useAspect(picture?.source, pictureFallback(picture?.kind));
  const whole = !!picture && showsWhole(picture.kind, ratio);
  const col = Math.min(win.width, 600) - SP.gutter * 2;
  const extra = e.photos ?? [];
  const [page, setPage] = useState(0);
  // the height of every page: what the main picture needs
  let h = 0;
  let main: React.ReactNode;
  let mainW = col;
  if (picture && !whole) {
    h = Math.round(col / 1.6);
    main = <Image source={picture.source} style={{ width: col, height: h, borderRadius: R.photo }} resizeMode="cover" accessibilityLabel={e.title} />;
  } else if (picture) {
    // a flyer is shown whole at its own shape (no panel, no bands): as wide as the column allows, as tall as 62% of the screen
    const maxH = Math.round(win.height * 0.62);
    const pw = Math.round(Math.min(col, maxH * ratio)), ph = Math.round(pw / ratio);
    h = ph;
    mainW = pw;
    main = <FitImage source={picture.source} style={{ width: pw, height: ph, borderRadius: R.photo, overflow: 'hidden' }} resizeMode="contain" accessibilityLabel={e.title} />;
  } else if (!extra.length) {
    const d = parseDay(e.start);
    return (
      <View style={[st.panel, st.dateBox]} accessible accessibilityLabel={dateLabel(e)}>
        <Label tone="blue" size={13}>{['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'][d.getDay()]} · {['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'][d.getMonth()]}</Label>
        <Text style={st.dateNum}>{d.getDate()}</Text>
      </View>
    );
  } else {
    h = Math.round(col / 1.6);
  }
  // report where the first picture sits in the window (the tear-off lands its picture piece exactly there)
  const slot = React.useRef<View>(null);
  const placed = main ? <View style={{ width: col, alignItems: 'center' }}><View ref={slot} collapsable={false} style={{ width: mainW }} onLayout={() => slot.current?.measureInWindow((x, y, w, h) => pictureSlot.report?.({ x, y, w, h }))}>{main}</View></View> : main;
  if (!extra.length) return <View>{placed}</View>;
  const pages = [...(placed ? [placed] : []), ...extra.map((uri, i) => (
    <View key={uri + i} style={[st.panel, { width: col, height: h }]}>
      <Image source={{ uri }} style={{ width: col, height: h }} resizeMode="contain" accessibilityLabel={`${e.title}, photo ${(main ? 2 : 1) + i}`} />
    </View>
  ))];
  const onScroll = (ev: NativeSyntheticEvent<NativeScrollEvent>) => {
    const i = Math.max(0, Math.min(pages.length - 1, Math.round(ev.nativeEvent.contentOffset.x / col)));
    if (i !== page) setPage(i);
  };
  return (
    <View>
      <ScrollView horizontal pagingEnabled showsHorizontalScrollIndicator={false} scrollEventThrottle={16} onScroll={onScroll} style={{ width: col }} accessibilityLabel="Photo gallery. Swipe for more.">
        {pages.map((p, i) => <View key={i} style={{ width: col }}>{p}</View>)}
      </ScrollView>
      <GalleryBars count={pages.length} index={page} style={{ marginTop: 12 }} />
    </View>
  );
}

// Great Neck events: RSVP right here in one tap (your name comes from your profile); the rabbi
// sees the list, everyone sees how many are going.
function InAppSignup({ e }: { e: EventItem }) {
  const { name } = useStore();
  const r = useRsvp(e);
  const [ask, setAsk] = useState(false);
  useEffect(() => { setAsk(false); }, [e.id]);
  if (ask) return <Card><NameGate title="Who's going?" cta="I'm going" onDone={() => { setAsk(false); r.imInNamed(); }} /></Card>;
  const count = e.showGoing ? r.count : 0;
  const names = e.showGoing ? r.names : [];
  const others = Math.max(0, count - (r.mine ? 1 : 0));
  const note = !e.showGoing
    ? (r.mine ? 'Rabbi Zevy has you on the list. We’ll remind you before it starts.' : r.isOut ? 'Changed your mind? Tap I’m in.' : 'Tap I’m in and Rabbi Zevy saves you a spot.')
    : r.mine ? `Rabbi Zevy has you on the list.${others > 0 ? ` You and ${others} other${others === 1 ? '' : 's'} are going.` : ''}`
    : r.isOut ? 'Changed your mind? Tap I’m in.' : count > 0 ? `${count} from Great Neck ${count === 1 ? 'is' : 'are'} going so far.` : 'Be the first to RSVP.';
  const join = () => (name ? r.imIn() : setAsk(true));
  const closed = r.blocked ? (r.state === 'cancelled' ? 'Cancelled' : r.state === 'past' ? 'This event has passed' : r.state === 'soldout' ? 'Sold out' : 'Full') : null;
  const spots = e.capacity ? `${Math.min(count || r.count, e.capacity)} of ${e.capacity} spots taken` : '';
  // a weekly event: say which week this sign-up is for
  const week = e.repeat === 'weekly' ? parseDay(e.start).toLocaleDateString('en-US', { weekday: 'long', month: 'short', day: 'numeric' }) : '';
  if (closed) {
    return (
      <View>
        <Slab kind="ghost" label={closed} height={56} disabled accessibilityLabel={closed} />
        <Text style={st.note}>{r.state === 'cancelled' ? 'This event was cancelled. Check the Feed for updates.' : r.state === 'past' ? 'See what is coming up on the Events tab.' : 'All the spots are taken. Ask Rabbi Zevy if you would like to be on the waiting list.'}</Text>
      </View>
    );
  }
  return (
    <View>
      {week ? <Text style={st.week}>For {week}</Text> : null}
      <View style={st.btnRow}>
        {r.mine ? (
          <Slab kind="outline" icon="tick" label="You're in" height={56} style={st.btnMain} accessibilityLabel={`You're in: signed up for ${e.title}`} />
        ) : r.isOut ? (
          <Slab kind="ghost" label="You're out" height={56} style={st.btnMain} accessibilityLabel={`You're out of ${e.title}`} />
        ) : (
          <Slab label={r.busy ? 'Saving…' : "I'm in"} height={56} disabled={r.busy} style={st.btnMain} onPress={join} accessibilityLabel={`I'm in: sign up for ${e.title}`} />
        )}
        {r.isOut ? (
          <Slab label="I'm in" height={56} disabled={r.busy} style={st.btnSide} onPress={join} accessibilityLabel={`I'm in after all: sign up for ${e.title}`} />
        ) : (
          <Slab kind="ghost" label="I'm out" height={56} disabled={r.busy} style={st.btnSide} onPress={r.imOut} accessibilityLabel={`I'm out: not coming to ${e.title}`} />
        )}
      </View>
      {names.length ? <Text style={st.names} numberOfLines={2}>{names.slice(0, 4).join(', ')}{names.length > 4 ? ` and ${names.length - 4} more` : ''}</Text> : null}
      <Text style={st.note}>{spots ? `${spots}. ` : ''}{note}</Text>
      {r.err ? <Text style={st.err} accessibilityLiveRegion="polite">{r.err}</Text> : null}
    </View>
  );
}

// International events: registration happens on the CTeen website.
function WebsiteSignup({ e, onSite }: { e: EventItem; onSite?: (url: string) => void }) {
  return (
    <View>
      {e.url ? <Slab label="Register on the CTeen website" icon="external" height={56} onPress={() => (onSite ?? open)(e.url!)} accessibilityLabel="Register on the CTeen website" /> : null}
      <Text style={st.note}>This is an international CTeen event. Registration happens on the CTeen website.</Text>
    </View>
  );
}

// A plain row with a chevron: calendar, directions, tickets.
function Action({ icon, label, onPress, last }: { icon: string; label: string; onPress: () => void; last?: boolean }) {
  return (
    <Pressable onPress={onPress} style={({ pressed }) => [st.action, !last && st.rule, pressed && { opacity: 0.6 }]} accessibilityRole="button" accessibilityLabel={label}>
      <Icon name={icon} size={20} color={C.blue} stroke={2.1} />
      <Text style={st.actionText}>{label}</Text>
      <Icon name="right" size={16} color={C.faint} stroke={2.4} />
    </Pressable>
  );
}

function TicketAction({ e, onSite }: { e: EventItem; onSite?: (url: string) => void }) {
  const { going } = useStore();
  return <Action icon="ticket" label={going.includes(goingKey(e)) ? 'Next: get your ticket' : 'Ticket info'} onPress={() => (onSite ?? open)(e.payUrl!)} last />;
}

function Para({ title, body }: { title: string; body: string }) {
  return (
    <View style={st.block}>
      <Text style={st.paraHead}>{title}</Text>
      <Text style={st.paraBody}>{body}</Text>
    </View>
  );
}

const st = StyleSheet.create({
  page: { paddingHorizontal: SP.gutter, paddingTop: 58, paddingBottom: 24 },
  panel: { width: '100%', borderRadius: R.photo, backgroundColor: C.raised, borderWidth: 1, borderColor: C.printEdge, alignItems: 'center', justifyContent: 'center' },
  panelBare: { backgroundColor: 'transparent', borderWidth: 0 },
  dateBox: { height: 160, alignItems: 'flex-start', justifyContent: 'center', padding: 16 },
  dateNum: { ...numeral(72), marginLeft: -2, paddingRight: 12 },
  tagRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginTop: 24 },
  tag: { flexShrink: 1 },
  title: { ...T.h1, marginTop: 16 },
  scope: { fontSize: 15, lineHeight: 21, color: C.sub, marginTop: 8 },
  facts: { marginTop: 32 },
  fact: { flexDirection: 'row', alignItems: 'baseline', gap: 16, paddingVertical: 16 },
  rule: { borderBottomWidth: 1, borderBottomColor: C.line },
  factLabel: { width: 72, fontSize: 15, lineHeight: 21, color: C.sub },
  factValue: { flex: 1, fontSize: 17, lineHeight: 23, fontWeight: '600', color: C.ink },
  block: { marginTop: 32 },
  btnRow: { flexDirection: 'row', gap: 12 },
  btnMain: { flex: 1 },
  btnSide: { minWidth: 130 },
  week: { fontSize: 15, lineHeight: 21, fontWeight: '600', color: C.ink, marginBottom: 12 },
  names: { fontSize: 15, lineHeight: 21, fontWeight: '600', color: C.ink, marginTop: 16 },
  note: { fontSize: 15, lineHeight: 21, color: C.sub, marginTop: 12 },
  err: { color: C.red, fontWeight: '700', fontSize: 14, marginTop: 12 },
  paraHead: { ...display(26), marginBottom: 12 },
  paraBody: { fontSize: 16, lineHeight: 24, color: C.ink },
  action: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 16, minHeight: 56 },
  actionText: { flex: 1, fontSize: 17, fontWeight: '600', color: C.ink },
  head: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12 },
  notApplicable: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 12, borderTopWidth: 1, borderTopColor: C.line, opacity: 0.7 },
  naIcon: { width: 42, height: 42, borderRadius: R.chip, borderWidth: 1, borderColor: C.lineStrong, alignItems: 'center', justifyContent: 'center' },
  naPill: { paddingHorizontal: 12, height: 26, borderRadius: R.chip, borderWidth: 1, borderColor: C.lineStrong, justifyContent: 'center' },
  naText: { fontSize: 13, fontWeight: '700', color: C.sub },
});
