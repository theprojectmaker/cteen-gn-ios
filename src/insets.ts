import { Platform } from 'react-native';

/**
 * The height of the home-indicator zone under the tab bar. Inside the native tab bar, the safe-area
 * library's bottom inset can include the tab bar itself (UIKit's safeAreaInsets do), so a formula that adds
 * "inset + bar height" would count the bar twice and leave a dead band. The indicator zone is never taller than
 * 34 pt on an iPhone, so it is capped there; on the web imitation it is a fixed 34 (the photo tool's insets are
 * only for the header side).
 */
export function homeIndicatorInset(insets: { bottom: number }): number {
  if (Platform.OS === 'web') return 34;
  if (Platform.OS === 'ios') return Math.min(insets.bottom, 34);
  return insets.bottom;
}

/**
 * The top bar: one solid full-width bar. It covers the status bar area and a 44 pt row under it. On an island iPhone
 * (safe-area top 47 or more) the row starts 10 pt above the safe-area line, still clear of the island (which ends at
 * about 47), so there is no dead strip of navy under it; elsewhere it starts at the safe-area top.  is where
 * the page content may start (before its own gap).
 */
export function headerMetrics(insets: { top: number }): { shapeTop: number; shapeH: number; bottom: number; rowH: number; topPad: number } {
  const topPad = insets.top >= 47 ? insets.top - 10 : insets.top;
  return { shapeTop: 0, shapeH: topPad + 44, bottom: topPad + 44, rowH: 44, topPad };
}

/**
 * The solid tab bar: its tabs sit in a 60 pt area, with only a small strip under them (about a third of the home-indicator
 * zone, never under 8 pt), so the icons and labels sit near the bottom edge while the bar's fill still runs to the very
 * bottom. The indicator itself (about 5 pt tall, 8 pt up from the edge) stays clear of the labels.
 */
export const TAB_CONTENT = 60;
export const tabBarPad = (inset: number): number => Math.max(Math.round(inset * 0.35), 8);
export const tabBarTotal = (inset: number): number => TAB_CONTENT + tabBarPad(inset);
