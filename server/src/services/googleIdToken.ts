/**
 * Verify Google Sign-In ID tokens (JWT) against Google's JWKS.
 */
import jwt from 'jsonwebtoken';
import jwksClient from 'jwks-rsa';
import { ENV } from '../config/env.js';

const GOOGLE_ISSUERS = ['https://accounts.google.com', 'accounts.google.com'] as const;
const GOOGLE_JWKS_URI = 'https://www.googleapis.com/oauth2/v3/certs';

const client = jwksClient({
  jwksUri: GOOGLE_JWKS_URI,
  cache: true,
  rateLimit: true
});

export type GoogleIdTokenClaims = {
  sub: string;
  email: string;
  name: string | null;
  picture: string | null;
};

function getSigningKey(header: jwt.JwtHeader, callback: jwt.SigningKeyCallback) {
  if (!header.kid) {
    return callback(new Error('Missing kid in Google ID token header'));
  }
  client.getSigningKey(header.kid, (err, key) => {
    if (err) return callback(err);
    callback(null, key?.getPublicKey());
  });
}

/**
 * Verify a Google ID token and return stable identity claims.
 * Throws on invalid/expired token or missing email.
 */
export async function verifyGoogleIdToken(idToken: string): Promise<GoogleIdTokenClaims> {
  const audiences = ENV.GOOGLE_OAUTH_CLIENT_IDS;
  if (!audiences.length) {
    throw new Error('Google OAuth client IDs not configured');
  }

  const raw = String(idToken || '').trim();
  if (!raw) {
    throw new Error('idToken required');
  }

  const decoded = await new Promise<jwt.JwtPayload>((resolve, reject) => {
    jwt.verify(
      raw,
      getSigningKey,
      {
        algorithms: ['RS256'],
        issuer: GOOGLE_ISSUERS as unknown as [string, ...string[]],
        audience: audiences as [string, ...string[]]
      },
      (err: Error | null, payload: string | jwt.JwtPayload | undefined) => {
        if (err) return reject(err);
        if (!payload || typeof payload === 'string') {
          return reject(new Error('Invalid Google ID token payload'));
        }
        resolve(payload);
      }
    );
  });

  const sub = String(decoded.sub || '').trim();
  if (!sub) {
    throw new Error('Google ID token missing sub');
  }

  const email = String(decoded.email || '')
    .trim()
    .toLowerCase();
  if (!email || !email.includes('@')) {
    throw new Error('Google ID token missing email');
  }

  const verified = (decoded as any).email_verified;
  if (verified === false || verified === 'false') {
    throw new Error('Google email is not verified');
  }

  const nameRaw = String(decoded.name || '').trim();
  const pictureRaw = String((decoded as any).picture || '').trim();

  return {
    sub,
    email,
    name: nameRaw || null,
    picture: pictureRaw || null
  };
}
