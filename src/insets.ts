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
 * The top bar is a black shape that drops from the Dynamic Island: it starts 11 pt from the top on an island iPhone
 * (safe-area top 47 or more) and is 112 pt tall (room for a two-line title), so the status bar and the island sit inside it and the working row is
 * under them. Without an island it starts at the safe-area top as a plain 70 pt bar.
 */
export function headerMetrics(insets: { top: number }): { shapeTop: number; shapeH: number; bottom: number; rowH: number } {
  const island = insets.top >= 47;
  const shapeTop = island ? 11 : insets.top;
  const shapeH = island ? 112 : 70;
  return { shapeTop, shapeH, bottom: shapeTop + shapeH, rowH: 64 };
}
