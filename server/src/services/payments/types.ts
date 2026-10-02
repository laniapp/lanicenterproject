// File: server/src/services/payments/types.ts
export type PaymentMethodId =
  | 'COD'
  | 'FIB'
  | 'FASTPAY'
  | 'ZAIN'
  | 'QI'
  | 'ASIAPAY';

export type PaymentStatus =
  | 'NOT_REQUIRED'
  | 'PENDING'
  | 'PROCESSING'
  | 'PAID'
  | 'FAILED'
  | 'CANCELLED'
  | 'EXPIRED'
  | 'EXCEPTION';

export type ProviderCredentials = {
  accountId: string;
  apiKey: string;
};

/** Card fields forwarded to Qi create-payment (never persist / never log). */
export type QiCardPaymentData = {
  paymentType: 'CARD';
  pan: string;
  /** Qi format: YYMM */
  expDate: string;
  cvv: string;
  cardHolder: string;
};

export type CreatePaymentInput = {
  orderId: string;
  amountIqd: number;
  description: string;
  callbackUrl: string;
  credentials: ProviderCredentials;
  /** True for buyer app / SuperQi mobile channel (Qi `appChannel`). */
  appChannel?: boolean;
  /**
   * When set, Qi charges the card in the same create call (no hosted formUrl).
   * Used by the native in-app card sheet — server must not store these fields.
   */
  paymentData?: QiCardPaymentData;
  /** Qi 3DS browser fingerprint (all fields required when set). */
  browserInfo?: {
    browserAcceptHeader: string;
    browserIp: string;
    browserJavaEnabled: boolean;
    browserLanguage: string;
    browserColorDepth: string;
    browserScreenWidth: string;
    browserScreenHeight: string;
    browserTZ: string;
    browserUserAgent: string;
  };
};

export type CreatePaymentResult = {
  externalPaymentId: string;
  /** Qi create-payment `requestId` — required by the mobile SDK. */
  requestId?: string | null;
  qrCode?: string | null;
  payUrl?: string | null;
  readableCode?: string | null;
  personalAppLink?: string | null;
  validUntil?: string | null;
  raw?: Record<string, unknown>;
};

export type ProviderStatus = 'PENDING' | 'PAID' | 'FAILED' | 'EXPIRED';

export type PaymentProvider = {
  id: Exclude<PaymentMethodId, 'COD'>;
  createPayment(input: CreatePaymentInput): Promise<CreatePaymentResult>;
  getStatus(
    externalPaymentId: string,
    credentials: ProviderCredentials
  ): Promise<{ status: ProviderStatus; amountIqd?: number }>;
};

export type PublicPaymentMethod = {
  id: PaymentMethodId;
  label: string;
  type: 'cod' | 'wallet';
};
