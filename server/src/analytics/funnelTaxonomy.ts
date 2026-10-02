/**
 * Funnel event names — keep in sync with docs/FUNNEL_EVENT_TAXONOMY.md
 * and lanicenter/lib/services/funnel_analytics.dart
 */
export const FUNNEL_STEPS = [
  'landing_view',
  'category_click',
  'product_view',
  'add_to_cart',
  'checkout_start',
  'payment_method_select',
  'order_complete',
  'reorder_30d',
] as const;

export type FunnelStep = (typeof FUNNEL_STEPS)[number];

export const FUNNEL_STEP_SET = new Set<string>(FUNNEL_STEPS);

export type FunnelEventProps = {
  session_id?: string;
  source?: string;
  utm_source?: string;
  utm_medium?: string;
  utm_campaign?: string;
  creator_code?: string;
  seller_id?: string;
  product_id?: string;
  category_id?: string;
  payment_method?: string;
  locale?: string;
  platform?: string;
  app_version?: string;
  order_id?: string;
  [key: string]: string | number | boolean | null | undefined;
};

export type IngestFunnelEvent = {
  name: string;
  props?: FunnelEventProps;
  /** ISO timestamp from client; server clamps to now±2d */
  ts?: string;
};
