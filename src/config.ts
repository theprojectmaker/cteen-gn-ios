// Where the chapter backend lives. LIVE is the deployed Cloudflare address;
// leave LIVE empty to use a local copy (npm run dev in server/).
const LIVE = 'https://cteen-gn.pages.dev';
export const PRIVACY_URL = 'https://cteen-gn.pages.dev/privacy';
export const SUPPORT_URL = 'https://cteen-gn.pages.dev/support';
export const API = (LIVE || 'http://localhost:8789') + '/api';

// The national CTeen "Share the Light" Chanukah contest, for this chapter. Shown on Home through the end of 2026.
export const SHARE_LIGHT_URL = 'https://myportal.cteen.com/contest?chapter=97ff22c9-e354-4a0e-8d95-0e98c2e14f26';
export const SHARE_LIGHT_UNTIL = '2026-12-31';
// The chapter id in that link (?chapter=...). The portal's contest API calls it networkId (a guess until the first real run).
export const SHARE_LIGHT_CHAPTER = '97ff22c9-e354-4a0e-8d95-0e98c2e14f26';
export const PORTAL_ORIGIN = 'https://myportal.cteen.com';
