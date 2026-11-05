import 'package:flutter/widgets.dart';

/// Ocean blue from the customer L logo — brand SoT for all Lani apps.
abstract final class LaniOcean {
  static const Color primary = Color(0xFF2563EB);
  static const Color primaryDeep = Color(0xFF1D4ED8);
  static const Color primaryPressed = Color(0xFF1E40AF);
  static const Color primarySoft = Color(0xFFEFF6FF);
  static const Color primarySoft2 = Color(0xFFDBEAFE);
  static const Color onPrimary = Color(0xFFFFFFFF);

  static const Color sky = Color(0xFF0EA5E9);

  static const Color ink = Color(0xFF000000);
  static const Color ink2 = Color(0xFF3C3C43);
  static const Color muted = Color(0x993C3C43); // ~60% Apple secondary
  static const Color mutedSoft = Color(0x4D3C3C43); // ~30% tertiary
  static const Color line = Color(0x4A3C3C43); // ~29% separator
  static const Color lineStrong = Color(0xFFC6C6C8);
  // Surface nesting: child fill lighter than parent (see DESIGN_PACK § nesting).
  static const Color canvas = Color(0xFFF2F2F7); // page — darkest neutral
  static const Color surface = Color(0xFFFFFFFF); // cards — lighter than canvas
  static const Color surface2 = Color(0xFFF2F2F7);
  /// Fields / search / chips — white, lighter than [canvas]. On white cards
  /// use the same fill + soft shadow only (never a darker recessed grey).
  static const Color fieldFill = Color(0xFFFFFFFF);
  static const Color fieldFillDisabled = Color(0xB3FFFFFF);
  /// Skeleton shimmer base — visible on [canvas], softer than [fieldFill].
  static const Color shimmer = Color(0xFFD8D8DE);

  static const Color success = Color(0xFF059669);
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);
  static const Color info = primaryDeep;

  /// Rating / CSAT stars (shared with review sheet).
  static const Color star = Color(0xFFF5A524);
  /// Presence “online” green (support header).
  static const Color online = Color(0xFF22C55E);
  /// Slate body / captions on white cards.
  static const Color slate = Color(0xFF64748B);
  /// Hairline on white (chat bubbles / headers) — soft, not a hard outline CTA.
  static const Color slateLine = Color(0xFFE2E8F0);
  static const Color warningSoft = Color(0xFFFFF7ED);
  static const Color warningDeep = Color(0xFFC2410C);
  static const Color warningInk = Color(0xFF9A3412);
  /// Mid blue used in promo gradients (between primary and soft).
  static const Color primaryMid = Color(0xFF3B82F6);

  static const Color railBg = Color(0xFF0F172A);
  static const Color railHover = Color(0xFF1E293B);
  static const Color railActive = Color(0xFF1E3A5F);
  static const Color railText = Color(0xFFF1F5F9);
  static const Color railTextMuted = Color(0xFF94A3B8);

  static const Color darkCanvas = Color(0xFF0B1220);
  static const Color darkSurface = Color(0xFF111827);
  static const Color darkSurface2 = Color(0xFF1A2332);
  static const Color darkLine = Color(0xFF1F2937);
  static const Color darkLineStrong = Color(0xFF374151);
  static const Color darkInk = Color(0xFFF8FAFC);
  static const Color darkInk2 = Color(0xFFE2E8F0);
  static const Color darkMuted = Color(0xFF94A3B8);
  static const Color darkMutedSoft = Color(0xFF64748B);
  static const Color darkFieldFill = Color(0xFF1F2937);
  static const Color darkFieldFillDisabled = Color(0xB31F2937);
  static const Color darkShimmer = Color(0xFF243044);
  static const Color darkPrimarySoft = Color(0xFF1E3A5F);
  static const Color darkPrimarySoft2 = Color(0xFF172554);
}

/// Support desk brand — slate blue (distinct from buyer Ocean / staff rose).
abstract final class LaniSupport {
  static const Color primary = Color(0xFF0369A1);
  static const Color primaryDeep = Color(0xFF0284C7);
  static const Color primaryPressed = Color(0xFF075985);
  static const Color primarySoft = Color(0xFFF0F9FF);
  static const Color primarySoft2 = Color(0xFFE0F2FE);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFF38BDF8);
  static const Color darkPrimary = Color(0xFF7DD3FC);
  static const Color railActive = Color(0xFF0C4A6E);
}

/// Supplier app brand — emerald/teal green (matches launcher `#0F766E`).
abstract final class LaniSupplier {
  static const Color primary = Color(0xFF0F766E);
  static const Color primaryDeep = Color(0xFF0D9488);
  static const Color primaryPressed = Color(0xFF115E59);
  static const Color primarySoft = Color(0xFFF0FDFA);
  static const Color primarySoft2 = Color(0xFFCCFBF1);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFF14B8A6);
  static const Color darkPrimary = Color(0xFF2DD4BF);
  static const Color railActive = Color(0xFF134E4A);
}

/// Platform staff / admin brand — dynamic rose (not Ocean blue, not indigo/purple).
abstract final class LaniStaff {
  static const Color primary = Color(0xFFE11D48);
  static const Color primaryDeep = Color(0xFFBE123C);
  static const Color primaryPressed = Color(0xFF9F1239);
  static const Color primarySoft = Color(0xFFFFF1F2);
  static const Color primarySoft2 = Color(0xFFFFE4E6);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFFFB7185);
  static const Color darkPrimary = Color(0xFFFB7185);
  static const Color railActive = Color(0xFF881337);
}

/// POS / cashier brand — indigo (distinct from buyer Ocean, supplier teal, staff rose).
abstract final class LaniPos {
  static const Color primary = Color(0xFF4F46E5);
  static const Color primaryDeep = Color(0xFF4338CA);
  static const Color primaryPressed = Color(0xFF3730A3);
  static const Color primarySoft = Color(0xFFEEF2FF);
  static const Color primarySoft2 = Color(0xFFE0E7FF);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFF818CF8);
  static const Color darkPrimary = Color(0xFFA5B4FC);
  static const Color railActive = Color(0xFF312E81);
}

/// Buyer storefront accents for iBazzar-style verticals (shop red, etc.).
/// Does not replace [LaniOcean] as buyer Forui primary.
abstract final class LaniStorefront {
  static const Color shop = Color(0xFFE53935);
  static const Color shopDeep = Color(0xFFC62828);
  static const Color shopSoft = Color(0xFFFFEBEE);
  static const Color shopWash = Color(0xFFFFF5F5);
  static const Color cars = Color(0xFF2563EB);
  static const Color carsSoft = Color(0xFFEFF6FF);
  static const Color realEstate = Color(0xFFEA580C);
  static const Color realEstateSoft = Color(0xFFFFF7ED);
  static const Color marketplace = Color(0xFF374151);
  static const Color marketplaceSoft = Color(0xFFF3F4F6);
  static const Color games = Color(0xFF7C3AED);
  static const Color gamesSoft = Color(0xFFF5F3FF);
  static const Color onAccent = Color(0xFFFFFFFF);
}

/// Which Lani Flutter app is running — drives Forui primary + tone helpers.
enum LaniAppBrand { buyer, supplier, staff, pos, support }

/// Resolved brand-primary tokens for the active app.
abstract final class LaniBrandTokens {
  static LaniAppBrand _app = LaniAppBrand.buyer;

  static LaniAppBrand get app => _app;

  static void install(LaniAppBrand app) => _app = app;

  static Color get primary => switch (_app) {
        LaniAppBrand.buyer => LaniOcean.primary,
        LaniAppBrand.supplier => LaniSupplier.primary,
        LaniAppBrand.staff => LaniStaff.primary,
        LaniAppBrand.pos => LaniPos.primary,
        LaniAppBrand.support => LaniSupport.primary,
      };

  static Color get primaryDeep => switch (_app) {
        LaniAppBrand.buyer => LaniOcean.primaryDeep,
        LaniAppBrand.supplier => LaniSupplier.primaryDeep,
        LaniAppBrand.staff => LaniStaff.primaryDeep,
        LaniAppBrand.pos => LaniPos.primaryDeep,
        LaniAppBrand.support => LaniSupport.primaryDeep,
      };

  static Color get primarySoft => switch (_app) {
        LaniAppBrand.buyer => LaniOcean.primarySoft,
        LaniAppBrand.supplier => LaniSupplier.primarySoft,
        LaniAppBrand.staff => LaniStaff.primarySoft,
        LaniAppBrand.pos => LaniPos.primarySoft,
        LaniAppBrand.support => LaniSupport.primarySoft,
      };

  static Color get primarySoft2 => switch (_app) {
        LaniAppBrand.buyer => LaniOcean.primarySoft2,
        LaniAppBrand.supplier => LaniSupplier.primarySoft2,
        LaniAppBrand.staff => LaniStaff.primarySoft2,
        LaniAppBrand.pos => LaniPos.primarySoft2,
        LaniAppBrand.support => LaniSupport.primarySoft2,
      };

  static Color get accent => switch (_app) {
        LaniAppBrand.buyer => LaniOcean.sky,
        LaniAppBrand.supplier => LaniSupplier.accent,
        LaniAppBrand.staff => LaniStaff.accent,
        LaniAppBrand.pos => LaniPos.accent,
        LaniAppBrand.support => LaniSupport.accent,
      };

  static Color get darkPrimary => switch (_app) {
        LaniAppBrand.buyer => const Color(0xFF3B82F6),
        LaniAppBrand.supplier => LaniSupplier.darkPrimary,
        LaniAppBrand.staff => LaniStaff.darkPrimary,
        LaniAppBrand.pos => LaniPos.darkPrimary,
        LaniAppBrand.support => LaniSupport.darkPrimary,
      };

  static Color get darkSecondaryFg => switch (_app) {
        LaniAppBrand.buyer => const Color(0xFFDBEAFE),
        LaniAppBrand.supplier => LaniSupplier.primarySoft2,
        LaniAppBrand.staff => LaniStaff.primarySoft2,
        LaniAppBrand.pos => LaniPos.primarySoft2,
        LaniAppBrand.support => LaniSupport.primarySoft2,
      };

  static Color get darkSecondaryBg => switch (_app) {
        LaniAppBrand.buyer => const Color(0xFF1E3A5F),
        LaniAppBrand.supplier => LaniSupplier.railActive,
        LaniAppBrand.staff => LaniStaff.railActive,
        LaniAppBrand.pos => LaniPos.railActive,
        LaniAppBrand.support => LaniSupport.railActive,
      };
}

/// Brand + UI colors. Prefer [LaniOcean] / [LaniSupplier] / [LaniStaff] per app.
abstract final class LaniFather {
  static Color get primary => LaniBrandTokens.primary;
  static Color get primaryMid => LaniBrandTokens.primaryDeep;
  static Color get primarySoft => LaniBrandTokens.primarySoft;
  static const Color accent = LaniOcean.sky;
  static const Color accentSoft = LaniOcean.primarySoft2;
  static const Color onPrimary = LaniOcean.onPrimary;

  /// Deprecated name — app brand primary (Ocean / supplier green / staff rose).
  static Color get forest => primary;
  static Color get forestMid => primaryMid;
  static Color get forestSoft => primarySoft;
  /// Deprecated name — now sky accent.
  static const Color gold = accent;
  static const Color goldSoft = accentSoft;

  static const Color ink = LaniOcean.ink;
  static const Color ink2 = LaniOcean.ink2;
  static const Color ink3 = Color(0xFF334155);
  static const Color muted = LaniOcean.muted;
  static const Color line = LaniOcean.line;
  static const Color lineStrong = LaniOcean.lineStrong;
  static const Color canvas = LaniOcean.canvas;
  static const Color surface = LaniOcean.surface;
  static const Color surface2 = LaniOcean.surface2;

  static const Color success = LaniOcean.success;
  static const Color warning = LaniOcean.warning;
  static const Color danger = LaniOcean.danger;
  static const Color info = LaniOcean.info;

  static const Color railBg = LaniOcean.railBg;
  static const Color railHover = LaniOcean.railHover;
  static const Color railActive = LaniOcean.railActive;
  static const Color railText = LaniOcean.railText;
  static const Color railTextMuted = LaniOcean.railTextMuted;

  static const Color darkCanvas = LaniOcean.darkCanvas;
  static const Color darkSurface = LaniOcean.darkSurface;
  static const Color darkSurface2 = LaniOcean.darkSurface2;
  static const Color darkLine = LaniOcean.darkLine;
  static const Color darkInk = LaniOcean.darkInk;
  static const Color darkMuted = LaniOcean.darkMuted;
  static const Color darkFieldFill = LaniOcean.darkFieldFill;

  static const Color background = canvas;
  static const Color text = ink;
  static const Color textSecondary = muted;
  static const Color textMuted = muted;
  static const Color border = line;
  static Color get primaryHover => primaryMid;
  static const Color shadow = Color(0x140F172A);
  static Color get primaryShadow => primary.withValues(alpha: 0.20);
  static Color get focusRing => primary.withValues(alpha: 0.16);
  static const Color washTop = Color(0xFFF8FAFC);
  static Color get washMid => primarySoft;
  static const Color washBottom = LaniOcean.surface2;
  static Color get navIndicator => primary.withValues(alpha: 0.10);
  static const Color discount = warning;
  static const Color secondary = accent;
  static Color get secondaryDeep => LaniBrandTokens.primaryDeep;
  static const Color surfaceMuted = surface2;
  static Color get accentTeal => primaryMid;
}
