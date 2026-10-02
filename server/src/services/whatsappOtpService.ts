/**
 * Meta WhatsApp Cloud API OTP delivery (authentication templates).
 * Never routes through OTPIQ.
 */

export type WhatsAppOtpSendResult = {
  ok: boolean;
  messageId?: string;
  error?: string;
  mock?: boolean;
};

/** Same Iraq shape as otpService: 9647XXXXXXXXX */
function toWaPhone(raw: string): string {
  let digits = String(raw || '').replace(/[^\d+]/g, '');
  if (digits.startsWith('+')) digits = digits.slice(1);
  if (digits.startsWith('00')) digits = digits.slice(2);
  if (digits.startsWith('0') && digits.length === 11) digits = `964${digits.slice(1)}`;
  if (digits.startsWith('7') && digits.length === 10) digits = `964${digits}`;
  return digits;
}

export function isWhatsAppOtpConfigured(): boolean {
  return Boolean(
    String(process.env.WHATSAPP_TOKEN || '').trim() &&
      String(process.env.WHATSAPP_PHONE_NUMBER_ID || '').trim(),
  );
}

/**
 * Send OTP via Meta Cloud API template.
 *
 * Env:
 * - WHATSAPP_TOKEN
 * - WHATSAPP_PHONE_NUMBER_ID
 * - WHATSAPP_OTP_TEMPLATE (default: authentication)
 * - WHATSAPP_OTP_TEMPLATE_LANG (default: en)
 * - WHATSAPP_API_VERSION (default: v21.0)
 * - WHATSAPP_OTP_TEMPLATE_BUTTON — "1" include URL/copy-code button param (default)
 */
export async function sendOtpViaWhatsApp(
  phoneRaw: string,
  code: string,
): Promise<WhatsAppOtpSendResult> {
  const phone = toWaPhone(phoneRaw);
  const token = String(process.env.WHATSAPP_TOKEN || '').trim();
  const phoneNumberId = String(process.env.WHATSAPP_PHONE_NUMBER_ID || '').trim();
  const template = String(process.env.WHATSAPP_OTP_TEMPLATE || 'authentication').trim();
  const lang = String(process.env.WHATSAPP_OTP_TEMPLATE_LANG || 'en').trim() || 'en';
  const apiVer = String(process.env.WHATSAPP_API_VERSION || 'v21.0').trim() || 'v21.0';
  const withButton = String(process.env.WHATSAPP_OTP_TEMPLATE_BUTTON || '1').trim() !== '0';
  // Meta auth templates: url (OTP link) or copy-code style via button sub_type
  const buttonSubType = String(process.env.WHATSAPP_OTP_BUTTON_SUBTYPE || 'url')
    .trim()
    .toLowerCase() || 'url';

  if (!token || !phoneNumberId) {
    console.log(`[OTP] WhatsApp Cloud API not configured — mock. Code ${code} → ${phone}`);
    return { ok: false, mock: true, error: 'WHATSAPP_TOKEN / WHATSAPP_PHONE_NUMBER_ID missing' };
  }

  const components: Array<Record<string, unknown>> = [
    {
      type: 'body',
      parameters: [{ type: 'text', text: code }],
    },
  ];
  if (withButton) {
    components.push({
      type: 'button',
      sub_type: buttonSubType === 'copy_code' ? 'url' : buttonSubType,
      index: '0',
      parameters: [{ type: 'text', text: code }],
    });
  }

  const body = {
    messaging_product: 'whatsapp',
    to: phone,
    type: 'template',
    template: {
      name: template,
      language: { code: lang },
      components,
    },
  };

  const url = `https://graph.facebook.com/${apiVer}/${phoneNumberId}/messages`;
  try {
    const res = await fetch(url, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
    });
    const data: any = await res.json().catch(() => ({}));
    if (!res.ok) {
      const errMsg = String(
        data?.error?.message || data?.message || data?.error || `HTTP ${res.status}`,
      );
      console.warn(`[OTP] WhatsApp failed: ${errMsg}`);
      return { ok: false, error: errMsg };
    }
    const messageId = String(data?.messages?.[0]?.id || '');
    console.log(
      `[OTP] Delivered via whatsapp (meta) → ${phone}` + (messageId ? ` id=${messageId}` : ''),
    );
    return { ok: true, messageId };
  } catch (err: any) {
    const msg = err?.message || 'network error';
    console.warn(`[OTP] WhatsApp threw:`, msg);
    return { ok: false, error: msg };
  }
}
