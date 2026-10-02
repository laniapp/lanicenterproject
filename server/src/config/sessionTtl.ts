/**
 * Shared login session lifetimes for buyer / seller / platform.
 *
 * Stay signed in while the user opens the app at least once every
 * SESSION_IDLE_DAYS. Absolute cap is one year so stolen tokens do not last forever.
 */
export const SESSION_IDLE_DAYS = 90;
export const SESSION_ABSOLUTE_DAYS = 365;

export const SESSION_IDLE_MS = SESSION_IDLE_DAYS * 24 * 60 * 60 * 1000;
export const SESSION_ABSOLUTE_MS = SESSION_ABSOLUTE_DAYS * 24 * 60 * 60 * 1000;
export const SESSION_COOKIE_SEC = SESSION_IDLE_DAYS * 24 * 60 * 60;
export const SESSION_JWT_TTL = `${SESSION_IDLE_DAYS}d`;

/** Short-lived access JWT; refresh token is the long session. */
export const BUYER_ACCESS_TTL = '7d';
export const BUYER_ACCESS_TTL_SEC = 7 * 24 * 60 * 60;
export const BUYER_REFRESH_DAYS = SESSION_IDLE_DAYS;
