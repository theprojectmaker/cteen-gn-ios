import React from 'react';
import { WebTabs } from '../../src/webTabs';

// One tab bar for the phone and the browser preview: the solid JavaScript bar in src/webTabs.tsx (no native tab bar).
export default function TabsLayout() {
  return <WebTabs />;
}
