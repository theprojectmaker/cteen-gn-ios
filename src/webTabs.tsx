import React from 'react';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { Tabs } from 'expo-router/js-tabs';
import { C } from './theme';
import { TAB_CONTENT, homeIndicatorInset, tabBarPad } from './insets';
import { useStore } from './store';

const ITEMS: Record<string, { label: string; icon: React.ReactNode }> = {
  index: { label: 'Home', icon: <Path d="M3.5 10.6 12 3.5l8.5 7.1V19.5a1 1 0 0 1-1 1H15v-6H9v6H4.5a1 1 0 0 1-1-1z" /> },
  events: { label: 'Events', icon: <><Path d="M3 8a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v2.2a1.8 1.8 0 0 0 0 3.6V16a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-2.2a1.8 1.8 0 0 0 0-3.6z" /><Path d="M14.5 6.5v11" strokeDasharray="2 2.4" /></> },
  calendar: { label: 'Calendar', icon: <><Rect x="3.5" y="5.5" width="17" height="15" rx="2.5" /><Path d="M3.5 10.2h17M8 3.5v4M16 3.5v4" /></> },
  feed: { label: 'Feed', icon: <Path d="M20.5 11.8a8.3 8.3 0 0 1-12.2 7.3L3.5 20.5l1.5-4.5a8.3 8.3 0 1 1 15.5-4.2z" /> },
  chapter: { label: 'Chapter', icon: <><Circle cx="9.5" cy="8" r="3.3" /><Path d="M3 19.5v-1a4.5 4.5 0 0 1 4.5-4.5h4a4.5 4.5 0 0 1 4.5 4.5v1M16 4.9a3.3 3.3 0 0 1 0 6.2M21 19.5v-1a4.5 4.5 0 0 0-3-4.2" /></> },
};

type BarProps = { state: { index: number; routes: { key: string; name: string }[] }; navigation: { navigate: (name: string) => void } };
const TAB_H = TAB_CONTENT; // the tabs' own area; only a small strip (tabBarPad) sits under it

function TabIcon({ children, color }: { children: React.ReactNode; color: string }) {
  return (
    <Svg width={26} height={26} viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth={1.8} strokeLinecap="round" strokeLinejoin="round">
      {children}
    </Svg>
  );
}

// The tab bar: one solid full-width bar (no glass, no blur, no capsule), a hairline on top, running down through the
// home-indicator area. Five tabs, icon over label, cyan when selected, orange badges. It is plain JavaScript, so it is
// the same on the phone and in the browser preview and needs nothing native.
function SolidBar({ state, navigation }: BarProps) {
  const { unreadFeed, newEvents } = useStore();
  const insets = useSafeAreaInsets();
  const ind = homeIndicatorInset(insets);
  const routes = state.routes.filter((r) => ITEMS[r.name]);
  return (
    <View style={[st.bar, { height: TAB_H + tabBarPad(ind), paddingBottom: tabBarPad(ind) }]}>
      <View style={st.row}>
        {routes.map((r, i) => {
          const item = ITEMS[r.name];
          const on = state.index === i;
          const badge = r.name === 'feed' ? unreadFeed : r.name === 'events' ? newEvents : 0;
          const tint = on ? C.blue : C.tabIcon;
          return (
            <Pressable key={r.key} onPress={() => navigation.navigate(r.name)} style={({ pressed }) => [st.tab, pressed && { opacity: 0.6 }]} accessibilityRole="tab" accessibilityState={{ selected: on }} accessibilityLabel={badge ? `${item.label}, ${badge} new` : item.label}>
              <View style={{ alignItems: 'center', gap: 2 }}>
                <View style={[st.iconPill, on && st.iconPillOn]}>
                  <TabIcon color={tint}>{item.icon}</TabIcon>
                  {badge ? <View style={st.badge}><Text style={st.badgeText}>{badge > 9 ? '9+' : badge}</Text></View> : null}
                </View>
                <Text style={[st.text, { color: tint }]}>{item.label}</Text>
              </View>
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}

export function WebTabs() {
  return (
    <Tabs screenOptions={{ headerShown: false, animation: 'fade', sceneStyle: { backgroundColor: C.bg } }} tabBar={(p) => <SolidBar {...(p as unknown as BarProps)} />}>
      <Tabs.Screen name="index" />
      <Tabs.Screen name="events" />
      <Tabs.Screen name="calendar" />
      <Tabs.Screen name="feed" />
      <Tabs.Screen name="chapter" />
    </Tabs>
  );
}

const st = StyleSheet.create({
  bar: { position: 'absolute', left: 0, right: 0, bottom: 0, backgroundColor: C.card, borderTopWidth: StyleSheet.hairlineWidth * 2, borderTopColor: C.line },
  row: { flexDirection: 'row', height: TAB_H, alignItems: 'center' },
  tab: { flex: 1, height: TAB_H, alignItems: 'center', justifyContent: 'center' },
  text: { fontSize: 12, lineHeight: 14, fontWeight: '700' },
  iconPill: { width: 56, height: 32, borderRadius: 16, alignItems: 'center', justifyContent: 'center' },
  iconPillOn: { backgroundColor: 'rgba(31,195,240,0.18)' },
  badge: { position: 'absolute', top: 0, right: 6, minWidth: 17, height: 17, borderRadius: 9, backgroundColor: C.orange, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 4, borderWidth: 1.5, borderColor: C.card },
  badgeText: { color: C.onOrange, fontSize: 12, lineHeight: 14, fontWeight: '800' },
});
