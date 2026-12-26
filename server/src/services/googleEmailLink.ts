/**
 * Google Sign-In may attach to an existing buyer row with the same email
 * only when that row has no password. Register does not prove the inbox,
 * so a password account that claimed the email first must not receive a
 * Google session.
 */
export type GoogleEmailLinkDecision = 'link' | 'reject_password' | 'reject_other_google';

export function decideGoogleEmailLink(
  buyer: { passwordHash?: string | null; googleSub?: string | null },
  googleSub: string
): GoogleEmailLinkDecision {
  const existingSub = String(buyer.googleSub || '').trim();
  const incomingSub = String(googleSub || '').trim();
  if (existingSub && incomingSub && existingSub !== incomingSub) {
    return 'reject_other_google';
  }
  if (String(buyer.passwordHash || '').trim()) {
    return 'reject_password';
  }
  return 'link';
}
