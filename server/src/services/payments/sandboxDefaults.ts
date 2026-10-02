// File: server/src/services/payments/sandboxDefaults.ts
/** Official sandbox / UAT endpoints and documented test credentials. */
export const OFFICIAL_SANDBOX = {
  FIB: {
    /** Stage base from FIB / fibpay SDK — https://fib-stage.fib.iq */
    apiBase: 'https://fib-stage.fib.iq',
    /** Issued per merchant — set FIB_CLIENT_ID / FIB_CLIENT_SECRET in server/.env */
    clientId: '',
    clientSecret: ''
  },
  FASTPAY: {
    /** https://developer.fast-pay.iq — staging PGW */
    apiBase: 'https://staging-apigw-merchant.fast-pay.iq',
    /** Official iOS SDK sample: https://fast-pay.iq/integrate-ios */
    storeId: '1953_693',
    storePassword: 'Password100@'
  },
  ASIAPAY: {
    /** https://asiapay.iq/integration */
    apiBase: 'https://apitest.asiapay.iq:5443/apiaccess',
    /** Doc example ids — appKey/appSecret/privateKey from b2bchannel@asiapay.iq */
    appId: '1170344370329602',
    merchCode: '260224',
    appKey: '',
    appSecret: '',
    privateKey: ''
  },
  QI: {
    /** https://developers-gate.qi.iq/docs/api-auth/sandbox-test */
    apiBase: 'https://uat-sandbox-3ds-api.qi.iq/api/v1',
    merchantId: '237984',
    username: 'paymentgatewaytest',
    secret: 'WHaNFE5C3qlChqNbAzH4'
  },
  ZAIN: {
    /** https://docs.zaincash.iq */
    apiBase: 'https://pg-api-uat.zaincash.iq',
    clientId: '758055f4a8044779a35f6ceb69f858b3',
    clientSecret: 'bibLCGTxVAig5To3OLLKPJQMlRR7Pefp'
  }
} as const;
