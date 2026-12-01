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

/** The top bar: one 44 pt row of floating pieces, 2 pt under the safe-area top. `bottom` is where the page content may start (before its own gap). */
export function headerMetrics(insets: { top: number }): { shapeTop: number; shapeH: number; bottom: number; rowH: number } {
  const shapeTop = insets.top + 2;
  return { shapeTop, shapeH: 44, bottom: shapeTop + 44, rowH: 44 };
}
