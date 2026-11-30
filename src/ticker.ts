import { AppState } from 'react-native';

/**
 * setInterval that sleeps while the app is in the background and catches up (one immediate tick) when it comes back.
 * Returns a function that stops it. Use for the clocks and countdowns, which only matter while someone is looking.
 */
export function everyWhileActive(fn: () => void, ms: number): () => void {
  let timer: ReturnType<typeof setInterval> | null = null;
  const start = () => { if (!timer) timer = setInterval(fn, ms); };
  const stop = () => { if (timer) { clearInterval(timer); timer = null; } };
  if (AppState.currentState === 'active') start();
  const sub = AppState.addEventListener('change', (s) => { if (s === 'active') { fn(); start(); } else stop(); });
  return () => { stop(); sub.remove(); };
}
