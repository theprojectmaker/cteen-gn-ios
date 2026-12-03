// Some uploaded flyers have a black, rounded border baked into the picture itself (a screenshot of a flyer on a dark
// background). Drawn as it is, that looks like a second frame inside our own card. We know the margin of each such
// flyer (measured from the live picture: about 20 px of 1080 on every side) and zoom into the picture by exactly that
// much, so the card's own edge is the only edge. A picture that is not listed is shown untouched.
// Nothing here decodes pixels: the table is keyed by the picture's id (the last part of its address, without an
// extension), so it behaves the same on the phone and on the web.
import React from 'react';
import { Image, StyleSheet, View } from 'react-native';
import type { ImageResizeMode, ImageStyle, StyleProp, ViewStyle } from 'react-native';

export type Trim = { l: number; r: number; t: number; b: number }; // fractions of the picture's width / height to cut off

// Measured margins plus 0.2% so a hair of the border never shows. The picture's own rounded corners (radius about 6% of
// the width) are cut off by the card's 12 to 14 pt corner.
const TRIMS: Record<string, Trim> = {
  // Sunday Teen Minyan cover: 21 / 21 / 18 / 24 px of 1080 x 1440 are black
  mx2gm0rxospaio30: { l: 0.0215, r: 0.0215, t: 0.0155, b: 0.0185 },
};

const idOf = (uri: string) => (uri.split('?')[0].split('/').pop() || '').replace(/\.[a-z0-9]+$/i, '');

export function trimOf(source: unknown): Trim | null {
  let uri: string | undefined;
  if (typeof source === 'string') uri = source;
  else if (source && typeof source === 'object' && !Array.isArray(source)) uri = (source as { uri?: string }).uri;
  if (!uri) return null;
  return TRIMS[idOf(uri)] ?? null;
}

/** The width / height of a picture once its border is cut away. */
export const trimmedRatio = (raw: number, t: Trim | null): number => (t ? raw * (1 - t.l - t.r) / (1 - t.t - t.b) : raw);

/**
 * An Image that fills the box it is given (give it a size or position it absolutely, like any Image). A picture with a
 * baked-in border is drawn a little larger than the box and clipped, so the box shows only the real flyer.
 */
export function FitImage({ source, style, resizeMode = 'contain', accessibilityLabel }: {
  source: React.ComponentProps<typeof Image>['source']; style?: StyleProp<ImageStyle>; resizeMode?: ImageResizeMode; accessibilityLabel?: string;
}) {
  const t = trimOf(source);
  if (!t) return <Image source={source} style={style} resizeMode={resizeMode} accessibilityLabel={accessibilityLabel} />;
  const kw = 1 - t.l - t.r, kh = 1 - t.t - t.b;
  return (
    <View style={[style as StyleProp<ViewStyle>, fit.clip]} accessible={!!accessibilityLabel} accessibilityLabel={accessibilityLabel} accessibilityRole={accessibilityLabel ? 'image' : undefined}>
      <Image source={source} resizeMode={resizeMode === 'contain' ? 'stretch' : resizeMode}
        style={{ position: 'absolute', width: `${100 / kw}%`, height: `${100 / kh}%`, left: `${-100 * t.l / kw}%`, top: `${-100 * t.t / kh}%` }} />
    </View>
  );
}
const fit = StyleSheet.create({ clip: { overflow: 'hidden' } });
