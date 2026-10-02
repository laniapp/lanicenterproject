import type { Request } from 'express';
import {
  generateRegistrationOptions,
  verifyRegistrationResponse,
  generateAuthenticationOptions,
  verifyAuthenticationResponse
} from '@simplewebauthn/server';
import { isoBase64URL } from '@simplewebauthn/server/helpers';
import { prisma } from '../db.js';
import { ENV } from '../config/env.js';
import {
  createAuthChallenge,
  loadAuthChallenge,
  consumeAuthChallenge,
  bumpChallengeAttempt
} from './sellerSecurityService.js';

type RegistrationResponseJSON = any;
type AuthenticationResponseJSON = any;

export type PasskeyAttachment = 'platform' | 'cross-platform';

const cleanHost = (raw: string) =>
  String(raw || '')
    .trim()
    .replace(/^https?:\/\//, '')
    .replace(/\/$/, '')
    .replace(/:\d+$/, '')
    .toLowerCase();

const hostsFromEnv = (...raws: Array<string | undefined>) =>
  raws
    .flatMap((raw) => String(raw || '').split(','))
    .map(cleanHost)
    .filter(Boolean);

export const webauthnConfigFromRequest = (req: Request) => {
  const proto = String(req.headers['x-forwarded-proto'] || req.protocol || 'http').split(',')[0].trim();
  const host = cleanHost(
    String(req.headers['x-forwarded-host'] || req.headers.host || `localhost:${ENV.PORT}`).split(',')[0]
  );
  const requestOrigin = `${proto}://${host}`;
  const sellerHosts = hostsFromEnv(ENV.HOST_SELLERS);
  const rpID =
    cleanHost(ENV.WEBAUTHN_RP_ID || '') ||
    (sellerHosts.includes(host) ? host : '') ||
    sellerHosts[0] ||
    host ||
    'localhost';

  const origins = new Set<string>();
  origins.add(requestOrigin);
  for (const o of ENV.ALLOWED_ORIGINS) origins.add(o);
  for (const h of [...sellerHosts, ...hostsFromEnv(ENV.HOST_API, ENV.HOST_STAFF, ENV.HOST_APP)]) {
    origins.add(`https://${h}`);
  }
  for (const o of ENV.WEBAUTHN_ANDROID_ORIGINS) origins.add(o);

  return {
    rpName: ENV.OTP_BRAND_NAME || 'Lani Center',
    rpID,
    origin: requestOrigin,
    expectedOrigins: [...origins]
  };
};

const fromUint8 = (bytes: Uint8Array) => isoBase64URL.fromBuffer(bytes);

export const beginPasskeyRegistration = async (
  req: Request,
  user: {
    id: string;
    email: string;
    name: string;
  },
  opts?: { authenticatorAttachment?: PasskeyAttachment }
) => {
  const { rpName, rpID } = webauthnConfigFromRequest(req);
  const existing = await prisma.passkey.findMany({
    where: { sellerStaffId: user.id },
    select: { credentialId: true, transports: true }
  });

  const attachment = opts?.authenticatorAttachment;
  const options = await generateRegistrationOptions({
    rpName,
    rpID,
    userName: user.email,
    userDisplayName: user.name || user.email,
    userID: new TextEncoder().encode(user.id),
    attestationType: 'none',
    excludeCredentials: existing.map((p) => ({
      id: p.credentialId,
      type: 'public-key' as const,
      transports: (p.transports || []) as any
    })),
    authenticatorSelection: {
      residentKey: 'preferred',
      userVerification: 'preferred',
      ...(attachment ? { authenticatorAttachment: attachment } : {})
    }
  });

  await createAuthChallenge({
    sellerStaffId: user.id,
    purpose: 'PASSKEY_REG',
    secret: options.challenge,
    ttlMs: 5 * 60_000,
    meta: { challenge: options.challenge }
  });
  // Store lookup by user: also keep challengeKey = user-scoped via secret only.
  // finish looks up latest PASSKEY_REG for user via challenge in clientData.
  return options;
};

export const finishPasskeyRegistration = async (
  req: Request,
  userId: string,
  response: RegistrationResponseJSON,
  label?: string
) => {
  let expectedChallenge = '';
  try {
    expectedChallenge = JSON.parse(
      isoBase64URL.toUTF8String(response.response.clientDataJSON)
    ).challenge;
  } catch {
    throw new Error('Invalid passkey response');
  }

  // Find open PASSKEY_REG challenge for this user matching the secret.
  const open = await (prisma as any).sellerAuthChallenge.findMany({
    where: {
      sellerStaffId: userId,
      purpose: 'PASSKEY_REG',
      consumedAt: null,
      expiresAt: { gt: new Date() }
    },
    orderBy: { createdAt: 'desc' },
    take: 5
  });
  const { sha256 } = await import('./sellerSecurityService.js');
  const match = open.find((r: any) => r.secretHash === sha256(expectedChallenge));
  if (!match) throw new Error('Passkey registration expired. Try again.');

  const consumed = await consumeAuthChallenge(match.challengeKey, expectedChallenge);
  if (!consumed.ok) throw new Error('Passkey registration expired. Try again.');

  const { rpID, expectedOrigins } = webauthnConfigFromRequest(req);
  const verification = await verifyRegistrationResponse({
    response,
    expectedChallenge,
    expectedOrigin: expectedOrigins,
    expectedRPID: rpID
  });

  if (!verification.verified || !verification.registrationInfo) {
    throw new Error('Passkey registration failed');
  }

  const info = verification.registrationInfo;
  const credentialID = info.credential.id;
  const publicKey = fromUint8(info.credential.publicKey);

  await prisma.passkey.create({
    data: {
      sellerStaffId: userId,
      credentialId: credentialID,
      publicKey,
      counter: info.credential.counter ?? 0,
      deviceType: info.credentialDeviceType || null,
      backedUp: !!info.credentialBackedUp,
      transports: (response.response?.transports || []) as string[],
      label: label?.trim() || null
    }
  });

  // Enrollment complete → clear grace deadline.
  await (prisma as any).sellerStaff.update({
    where: { id: userId },
    data: { mfaRequiredAfter: null }
  }).catch(() => null);

  return { status: 'ok' as const };
};

export const beginPasskeyAuthentication = async (req: Request, userId?: string) => {
  const { rpID } = webauthnConfigFromRequest(req);
  let allowCredentials: any[] | undefined;

  if (userId) {
    const keys = await prisma.passkey.findMany({
      where: { sellerStaffId: userId },
      select: { credentialId: true, transports: true }
    });
    if (!keys.length) throw new Error('No passkeys enrolled for this account');
    allowCredentials = keys.map((p) => ({
      id: p.credentialId,
      transports: p.transports || []
    }));
  }

  const options = await generateAuthenticationOptions({
    rpID,
    userVerification: 'preferred',
    allowCredentials
  });

  await createAuthChallenge({
    sellerStaffId: userId || null,
    purpose: 'PASSKEY_AUTH',
    secret: options.challenge,
    ttlMs: 5 * 60_000,
    meta: { userId: userId || null, challenge: options.challenge }
  });
  return options;
};

export const finishPasskeyAuthentication = async (
  req: Request,
  response: AuthenticationResponseJSON
) => {
  const passkey = await prisma.passkey.findUnique({
    where: { credentialId: response.id },
    include: { sellerStaff: true }
  });
  if (!passkey?.sellerStaff) {
    throw new Error('Unknown passkey');
  }

  let expectedChallenge = '';
  try {
    expectedChallenge = JSON.parse(
      isoBase64URL.toUTF8String(response.response.clientDataJSON)
    ).challenge;
  } catch {
    throw new Error('Invalid passkey response');
  }

  const open = await (prisma as any).sellerAuthChallenge.findMany({
    where: {
      purpose: 'PASSKEY_AUTH',
      consumedAt: null,
      expiresAt: { gt: new Date() }
    },
    orderBy: { createdAt: 'desc' },
    take: 20
  });
  const { sha256 } = await import('./sellerSecurityService.js');
  const match = open.find((r: any) => r.secretHash === sha256(expectedChallenge));
  if (!match) throw new Error('Passkey sign-in expired. Try again.');
  const consumed = await consumeAuthChallenge(match.challengeKey, expectedChallenge);
  if (!consumed.ok) {
    await bumpChallengeAttempt(match.challengeKey);
    throw new Error('Passkey sign-in expired. Try again.');
  }

  const { rpID, expectedOrigins } = webauthnConfigFromRequest(req);
  const verification = await verifyAuthenticationResponse({
    response,
    expectedChallenge,
    expectedOrigin: expectedOrigins,
    expectedRPID: rpID,
    credential: {
      id: passkey.credentialId,
      publicKey: isoBase64URL.toBuffer(passkey.publicKey),
      counter: passkey.counter,
      transports: (passkey.transports || []) as any
    }
  });

  if (!verification.verified) {
    throw new Error('Passkey verification failed');
  }

  await prisma.passkey.update({
    where: { id: passkey.id },
    data: {
      counter: verification.authenticationInfo.newCounter,
      lastUsedAt: new Date()
    }
  });

  return passkey.sellerStaff;
};
