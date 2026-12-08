import React, { useState } from 'react';
import { Alert, Platform, Pressable, StyleSheet, Text, View } from 'react-native';
import { router } from 'expo-router';
import Constants from 'expo-constants';
import { C, PREFS, T, display } from '../src/theme';
import { Icon } from '../src/icons';
import { writePrefs } from '../src/prefs';
import { open, useStore } from '../src/store';
import { PRIVACY_URL, SUPPORT_URL } from '../src/config';
import { Card, Toggle } from '../src/ui';
import { Avatar, Page } from '../src/look';

// Profile picture -> Settings: your profile, how the app feels, notifications, about.
// (The Flyer look is dark only, so there is no Appearance choice here.)
export default function SettingsRoute() {
  const { name, grade, age, account, push, turnOnPush, setAdminOpen, leader, signOut, deleteAccount, hidden, showHidden, appleReady, signInWithApple, setPhotoAlerts, inboxUnread, shabbatOff, setShabbatReminders } = useStore();
  const [deleting, setDeleting] = useState(false);
  const erase = async () => {
    setDeleting(true);
    const err = await deleteAccount();
    setDeleting(false);
    if (err && Platform.OS !== 'web') Alert.alert("Couldn't delete your account", err);
    else if (!err) router.replace('/');
  };
  const confirmDelete = () => {
    const warn = 'This removes your name, RSVPs, challenge streak, photos and comments. It cannot be undone.';
    if (Platform.OS === 'web') { if (window.confirm(warn)) erase(); return; }
    Alert.alert('Delete your account?', warn, [{ text: 'Cancel', style: 'cancel' }, { text: 'Delete', style: 'destructive', onPress: erase }]);
  };
  const [appleErr, setAppleErr] = React.useState<string | null>(null);
  const [prefs, setPrefs] = useState({ ...PREFS });

  const update = (patch: Partial<typeof prefs>) => {
    const next = { ...prefs, ...patch };
    setPrefs(next);
    Object.assign(PREFS, next); // haptics and motion take effect right away
    writePrefs(next);
  };

  return (
    <Page top={60}>
      <Text style={[T.h1, st.title]}>Settings</Text>

      <Card style={st.profile} onPress={() => router.push('/account')} label="Edit your profile">
        <Avatar name={name} size={48} ring={2} />
        <View style={{ flex: 1 }}>
          <Text style={T.h2} numberOfLines={1}>{name || 'Your profile'}</Text>
          <Text style={T.small}>{[grade ? `Grade ${grade}` : '', age ? `Age ${age}` : '', account?.apple ? 'Apple' : account?.google ? 'Google' : ''].filter(Boolean).join(' · ') || 'Tap to set up'}</Text>
        </View>
        <Icon name="right" size={18} color={C.faint} stroke={2.4} />
      </Card>

      <Text style={st.section}>Feel</Text>
      <Card style={st.group}>
        <Row icon="heart" title="Haptics" sub="Little taps when you press things">
          <Toggle value={prefs.haptics} onChange={(v) => update({ haptics: v })} label="Haptics" />
        </Row>
        <Row icon="sun" title="Opening animation" sub="Plays when the app opens" rule>
          <Toggle value={prefs.intro} onChange={(v) => update({ intro: v })} label="Opening animation" />
        </Row>
        <Row icon="clock" title="Reduce motion" sub="Fewer moving effects" rule>
          <Toggle value={prefs.reduceMotion} onChange={(v) => update({ reduceMotion: v })} label="Reduce motion" />
        </Row>
      </Card>

      <Text style={st.section}>Notifications</Text>
      <Card style={st.group}>
        <Row icon="megaphone" title="Inbox" sub={inboxUnread ? `${inboxUnread} new` : 'Every notification, banner and pop-up'} onPress={() => router.push('/inbox')} chevron />
        <Row rule icon="bell" title="Notifications" sub={push === 'on' ? 'On' : push === 'off' ? 'Off. Tap to turn on.' : push === 'blocked' ? "Off in your phone's Settings" : 'Work in the app on your phone'} onPress={push === 'off' ? turnOnPush : undefined}>
          {push === 'on' ? <Icon name="check" size={20} color={C.blue} /> : null}
        </Row>
        <Row icon="camera" title="Tefillin photo alerts" sub="When someone posts their photo" rule>
          <Toggle value={prefs.photoAlerts !== false} onChange={(v) => { update({ photoAlerts: v }); setPhotoAlerts(v); }} label="Tefillin photo alerts" />
        </Row>
        <Row icon="bell" title="Shabbat reminders" sub="Friday morning, and an hour before candle lighting" rule>
          <Toggle value={!shabbatOff} onChange={(v) => setShabbatReminders(v)} label="Shabbat reminders" />
        </Row>
      </Card>

      {(appleReady && !account?.apple) || leader ? (
        <>
          <Text style={st.section}>Account</Text>
          <Card style={st.group}>
            {appleReady && !account?.apple ? <Row icon="lock" title="Link Apple account" sub="Keep your streak and RSVPs on a new phone" onPress={async () => { const e = await signInWithApple(); if (e) setAppleErr(e); }} chevron /> : null}
            {appleErr ? <Text style={st.err}>{appleErr}</Text> : null}
            {leader ? <Row icon="lock" title="Leader panel" sub="Post, run challenges, send notifications" onPress={() => setAdminOpen(true)} chevron rule={appleReady && !account?.apple} /> : null}
          </Card>
        </>
      ) : null}

      <Text style={st.section}>Help and privacy</Text>
      <Card style={st.group}>
        <Row icon="chat" title="Help and contact" sub="Questions, problems, reporting" onPress={() => open(SUPPORT_URL)} chevron />
        <Row icon="lock" title="Privacy policy" sub="What the app saves, and why" onPress={() => open(PRIVACY_URL)} chevron rule />
        {hidden?.length ? <Row icon="user" title="Hidden people" sub={`${hidden.length} hidden. Tap to show them again.`} onPress={showHidden} rule /> : null}
      </Card>

      {account ? (
        <Pressable onPress={signOut} style={st.signOut} accessibilityRole="button">
          <Text style={st.signOutText}>Sign out on this phone</Text>
        </Pressable>
      ) : null}
      <Pressable onPress={confirmDelete} disabled={deleting} style={st.signOut} accessibilityRole="button">
        <Text style={[st.signOutText, { color: C.red }]}>{deleting ? 'Deleting...' : 'Delete my account'}</Text>
      </Pressable>
      <Text style={st.version}>CTeen GN {Constants.expoConfig?.version ?? ''} · Chabad of Great Neck</Text>
    </Page>
  );
}

function Row({ icon, title, sub, children, onPress, rule, chevron }: { icon: string; title: string; sub?: string; children?: React.ReactNode; onPress?: () => void; rule?: boolean; chevron?: boolean }) {
  return (
    <Pressable onPress={onPress} disabled={!onPress} style={({ pressed }) => [st.row, rule && st.rule, pressed && { backgroundColor: C.raised }]} accessibilityRole={onPress ? 'button' : undefined}>
      <View style={{ flex: 1 }}>
        <Text style={st.rowTitle}>{title}</Text>
        {sub ? <Text style={st.rowSub}>{sub}</Text> : null}
      </View>
      {children}
      {chevron ? <Icon name="right" size={17} color={C.faint} stroke={2.4} /> : null}
    </Pressable>
  );
}

const st = StyleSheet.create({
  title: { marginBottom: 16 },
  profile: { flexDirection: 'row', alignItems: 'center', gap: 16, paddingHorizontal: 0, paddingVertical: 16, backgroundColor: 'transparent', shadowOpacity: 0, elevation: 0, borderRadius: 0, borderBottomWidth: 1, borderBottomColor: C.line },
  section: { ...display(26), marginTop: 32, marginBottom: 4 },
  rowTitle: { fontSize: 17, lineHeight: 22, fontWeight: '600', color: C.ink },
  rowSub: { fontSize: 15, lineHeight: 21, color: C.sub, marginTop: 4 },
  group: { padding: 0, backgroundColor: 'transparent', shadowOpacity: 0, elevation: 0, borderRadius: 0 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingHorizontal: 0, paddingVertical: 16, minHeight: 60 },
  rule: { borderTopWidth: 1, borderTopColor: C.line },
  err: { color: C.red, fontSize: 15, paddingBottom: 12 },
  signOut: { alignSelf: 'flex-start', marginTop: 32, paddingVertical: 12 },
  signOutText: { color: C.red, fontWeight: '700', fontSize: 15 },
  version: { color: C.faint, fontSize: 14, marginTop: 16 },
});
