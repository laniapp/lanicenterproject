import { TOTP, Secret } from 'otpauth';
import { ENV } from '../config/env.js';

export const generateTotpSecret = () => new Secret({ size: 20 }).base32;

export const buildTotp = (secretBase32: string, label: string) =>
  new TOTP({
    issuer: ENV.OTP_BRAND_NAME || 'Lani Center',
    label: label || 'staff',
    algorithm: 'SHA1',
    digits: 6,
    period: 30,
    secret: Secret.fromBase32(secretBase32)
  });

export const totpUri = (secretBase32: string, label: string) =>
  buildTotp(secretBase32, label).toString();

export const verifyTotpCode = (secretBase32: string, code: string) => {
  if (!secretBase32 || !code) return false;
  try {
    const delta = buildTotp(secretBase32, 'staff').validate({
      token: String(code).replace(/\s+/g, ''),
      window: 1
    });
    return delta !== null;
  } catch {
    return false;
  }
};
