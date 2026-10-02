#!/usr/bin/env python3
"""Build Badini (bad.json) l10n from Sorani (ckb.json) for Lani Center apps.

Buyer: start from full ckb, apply Sorani→Badini phrase replacements + key overrides,
and ensure softMin keys exist in ckb/bad/ar/en.

Supplier & admin: create bad.json from their ckb.json with the same map + common overrides.

Preserves ckb key order. Writes UTF-8 JSON (ensure_ascii=False, indent=2, trailing newline).
"""

from __future__ import annotations

import json
import re
from collections import OrderedDict
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]

BUYER_L10N = ROOT / "lanicenter" / "assets" / "l10n"
SUPPLIER_L10N = ROOT / "lanicenter_supplier" / "assets" / "l10n"
ADMIN_L10N = ROOT / "lanicenter_admin" / "assets" / "l10n"

# Longer phrases first so multi-word forms win over short fragments.
SORANI_TO_BADINI: list[tuple[str, str]] = [
    # High-visibility phrases
    ("چوونەژوورەوە", "چوونە ژوورێ"),
    ("چوونەدەرەوە", "چوونە دەرێ"),
    ("بچۆ ژوورەوە", "بچە ژوورێ"),
    ("بچیتە دەرەوە", "بچە دەرێ"),
    ("دەچیتە دەرەوە", "دچیە دەرێ"),
    ("بەخێربێیت", "بخێرهاتن"),
    ("بەخێربێن", "بخێرهاتن"),
    # Verbs / actions
    ("دروستکردن", "دروستکرن"),
    ("دروستبکە", "دروست بکە"),
    ("زیادکردن", "زێدەکرن"),
    ("زیادکرا", "زێدەکر"),
    ("زیاد بکە", "زێدە بکە"),
    ("زیاترکردن", "زێدەکرن"),
    ("سڕینەوە", "ژێبەرن"),
    ("بسڕیتەوە", "بژێبەرە"),
    ("سڕایەوە", "ژێبەری"),
    ("پاشەکەوتکردن", "پاشەکەوتکرن"),
    ("پاشەکەوت کرا", "پاشەکەوت کر"),
    ("پاشەکەوت نەبوو", "پاشەکەوت نەبوو"),
    ("پاشەکەوتکراو", "پاشەکەوتکری"),
    ("هەڵوەشاندنەوە", "هەڵوەشاندن"),
    ("هەڵوەشێنرایەوە", "هەڵوەشا"),
    ("هەڵوەشاوەکان", "هەڵوەشای"),
    ("پاککردنەوە", "پاککرن"),
    ("پاکبکرێنەوە", "پاک بکرن"),
    ("پاکبکرێتەوە", "پاک بکرێ"),
    ("نوێکردنەوە", "نوێکرن"),
    ("گۆڕین", "گوهۆڕین"),
    ("گۆڕینی", "گوهۆڕینا"),
    ("بیگۆڕیت", "بگوهۆڕی"),
    ("ناچالاککردن", "ناچالاککرن"),
    ("چالاککردن", "چالاککرن"),
    ("چالاک کرا", "چالاک کر"),
    ("تۆمار بکەیتەوە", "تۆمار بکیڤە"),
    ("تۆمارکردن", "تۆمارکرن"),
    ("دابەزاندن", "داگرتن"),
    ("داگیراو", "داگرتی"),
    ("ناردن", "هنارتن"),
    ("بنێرە", "بەهنێرە"),
    ("دەنێرین", "دهنێرین"),
    ("لابردن", "ژێبەرن"),
    ("لادەبرێت", "دێتە ژێبەرن"),
    ("لاببرێت", "بێتە ژێبەرن"),
    ("پیشاندانی", "نیشاندانە"),
    ("پیشاندان", "نیشاندان"),
    ("دۆزینەوە", "دیتن"),
    ("بدۆزیتەوە", "ببیبی"),
    ("نەدۆزرایەوە", "نەهاتە دیتن"),
    ("شوێنکەوتن", "شوێنکەڤتن"),
    ("هاوکاتکردن", "هاوکاتکرن"),
    ("بەراوردکردن", "بەراوردکرن"),
    ("پشتڕاستکردنەوە", "پشتڕاستکرن"),
    ("جێبەجێکردن", "جێبەجێکرن"),
    ("جێبەجێ دەبێت", "جێبەجێ دبێ"),
    ("تەواوکردنی", "تەواوکرنا"),
    ("تەواوکردن", "تەواوکرن"),
    ("تەواو بکە", "تەواو بکە"),
    ("کردنەوەی", "ڤەکرنا"),
    ("کردنەوە", "ڤەکرن"),
    ("بکەرەوە", "بکەڤە"),
    ("هەوڵبدەرەوە", "هەول بدەڤە"),
    ("هەوڵبدە", "هەول بدە"),
    ("دووبارە", "ژنوو"),
    ("گەڕانەوە", "زڤڕین"),
    ("بگەڕێیت", "بگەڕێ"),
    ("بگەڕێ", "بگەڕێ"),
    ("گەڕان", "گەڕیان"),
    # Nouns / UI terms
    ("داواکارییەکانم", "داخوازیێن من"),
    ("داواکارییەکانت", "داخوازیێن تە"),
    ("داواکارییەکان", "داخوازی"),
    ("داواکارییەک", "داخوازیەک"),
    ("داواکارییەکت", "داخوازیەکا تە"),
    ("داواکاری", "داخوازی"),
    ("سەبەتەکەت", "سەبەتا تە"),
    ("سەبەتەکەم", "سەبەتا من"),
    ("سەبەتە", "سەبەت"),
    ("هەژمارەکەت", "هەژمارا تە"),
    ("هەژمار", "هەژمار"),
    ("پڕۆفایل", "پرۆفایل"),
    ("ڕێکخستنەکان", "ڕێکخستن"),
    ("بەرهەمەکان", "بەرهەم"),
    ("بەرهەمەک", "بەرهەمەک"),
    ("بەرهەم", "بەرهەم"),
    ("فرۆشیاران", "فرۆشیار"),
    ("فرۆشیار", "فرۆشیار"),
    ("ناونیشان", "ناڤنیشان"),
    ("وشەی نهێنی", "پەسۆرد"),
    ("پارەدان", "پارەدان"),
    ("کاش", "کاش"),
    ("جزدان", "جزدان"),
    ("داشکاندنەکان", "داشکاندن"),
    ("داشکاندن", "داشکاندن"),
    ("داشکان", "داشکاندن"),
    ("ئۆفەرەکان", "ئۆفەر"),
    ("ئۆفەر", "ئۆفەر"),
    ("پۆلەکان", "پۆل"),
    ("جۆرەکان", "جۆر"),
    ("جۆرە باوەکان", "جۆرێن باو"),
    ("دڵخوازەکان", "دلخواز"),
    ("لیستی دڵخوازەکان", "لیستا دلخواز"),
    ("لیستی دڵخواز", "لیستا دلخواز"),
    ("لیستی ئارەزوو", "لیستا ئارەزوو"),
    ("یاریدەدەری زیرەک", "یاریدەدەرێ زیرەک"),
    ("یارمەتیت بدەم", "یارمەتیا تە بدەم"),
    ("پشتگیری مرۆیی", "پشتگیرییا مرۆڤی"),
    ("پشتگیری", "پشتگیری"),
    ("ئاگادارییەکان", "ئاگاداری"),
    ("چالاکییەکانت", "چالاکیێن تە"),
    ("هەڵبژاردەکان", "هەڵبژاردە"),
    ("هەڵبژاردەی", "هەڵبژاردا"),
    ("هەڵبژێرە", "هەڵبژێرە"),
    ("بەردەوامبوون", "بەردەوامبوون"),
    ("بەردەوامبە", "بەردەوامبە"),
    ("بەتاڵە", "بەتاڵە"),
    ("بەتاڵی", "بەتاڵی"),
    ("بەتاڵکردنی", "بەتاڵکرنا"),
    ("سەرەکیترین", "سەرەکیترین"),
    ("سەرەکی", "سەرەکی"),
    ("سەرەتا", "سەرەتا"),
    ("میوان", "میڤان"),
    ("خەڵات", "خەلات"),
    ("خاڵ", "خاڵ"),
    ("ئاست", "ئاست"),
    ("نرخ", "نرخ"),
    ("کۆگا", "کۆگا"),
    ("کۆد", "کۆد"),
    ("براندەکان", "براند"),
    ("براند", "براند"),
    ("کەتەلۆگدا", "کەتەلۆگێ دا"),
    ("کەتەلۆگ", "کەتەلۆگ"),
    ("کاتالۆگی", "کەتەلۆگێ"),
    ("فرۆشگاکان", "فرۆشگا"),
    ("موڵکەکەت", "موڵکا تە"),
    ("بفرۆشە", "بفرۆشە"),
    ("دەست بکە بە", "دەست پێ بکە ب"),
    ("دەستپێکردن", "دەستپێکرن"),
    ("دڵنیایت لە", "دڵنیای ژ"),
    ("دڵنیایت", "دڵنیای"),
    ("ئارەزوومەندانە", "ئارەزوومەند"),
    ("هۆکاری", "هۆکارێ"),
    ("هۆکار", "هۆکار"),
    ("پوختە", "پوختە"),
    ("پێشنیار دەکەین", "پێشنیار دکەین"),
    ("پێشنیارەکان", "پێشنیار"),
    ("هاوتای تەواو", "هاوتایێ تەواو"),
    ("هاوشێوەکان", "هاوشێوە"),
    ("هاوشێوانەت", "هاوشێوێن تە"),
    ("کلیلەوشە", "کلیلەوشە"),
    ("ئەنجامێک", "ئەنجامەک"),
    ("ئەنجام", "ئەنجام"),
    ("بەردەست نییە", "بەردەست نینە"),
    ("بەردەست", "بەردەست"),
    ("سبەینێ", "سوبەی"),
    ("ئەمڕۆ", "ئەڤرۆ"),
    ("ئێستا", "نوکە"),
    ("دواتر", "پاشێ"),
    ("پێشوو", "بەرێ"),
    ("هیتر", "یێن دی"),
    ("هەموو ببینە", "هەمی ببینە"),
    ("هەموو", "هەمی"),
    ("هیچ", "هیچ"),
    ("باشە", "باشە"),
    ("باشترین", "باشترین"),
    ("سڵاو", "سلاڤ"),
    ("سوپاس", "سوپاس"),
    ("تکایە", "هیڤی دکەم"),
    # Pronouns / auxiliaries (phrase-friendly; applied after longer forms)
    ("لەگەڵ", "دگەل"),
    ("پێویستە", "پێدڤیە"),
    ("پێویستیت", "پێدڤیا تە"),
    ("ناتوانم", "نەشێم"),
    ("نەمتوانی", "نەشێم"),
    ("نەتوانرا", "نەشێت"),
    ("دەتوانیت", "دشێی"),
    ("دەتوانم", "دشێم"),
    ("دەکەم", "دکەم"),
    ("دەکات", "دکەت"),
    ("دەکرێتەوە", "دێتە کرن"),
    ("دەکرێت", "دێتە کرن"),
    ("دەبێت", "دبێ"),
    ("دەبێ", "دبێ"),
    ("دەگات", "دگەهێتە"),
    ("دەردەکەون", "دێنە دیتن"),
    ("دەپارێزێت", "دپارێزیت"),
    ("دەستی پێنەکرد", "دەست پێ نەکر"),
    ("بۆ یاریدەدەر", "بو یاریدەدەر"),
    ("بۆ بەدەستهێنان", "بو ب دەستڤەئینان"),
    ("بۆ هاوکات", "بو هاوکات"),
    ("بۆ بینین", "بو دیتن"),
    ("بۆ فرۆشتن", "بو فرۆشتن"),
    ("بۆ بازاڕ", "بو باژێڕ"),
    ("بۆ سەبەت", "بو سەبەت"),
    ("بۆ تەواو", "بو تەواو"),
    ("بۆ نووسین", "بو نووسین"),
    ("بۆ داواکاری", "بو داخوازی"),
    ("بۆ خەڵات", "بو خەلات"),
    ("بۆ فۆڵۆو", "بو فۆڵۆو"),
    ("بۆ پاشەکەوت", "بو پاشەکەوت"),
    ("بۆ بەردەوام", "بو بەردەوام"),
    ("بۆ چاتی", "بو چاتێ"),
    ("بۆ کڕین", "بو کڕین"),
    ("بۆ گەڕان", "بو گەڕیان"),
    ("بۆ :", "بو:"),
    (" بۆ ", " بو "),
    ("بۆ{", "بو{"),
    ("لە کاتی", "د کاتێ"),
    ("لە ڕێگەی", "ژ ڕێکا"),
    ("لە ژێر", "د بن"),
    ("لە کوێن", "ل کوێ نە"),
    ("لەم ", "ژ ڤی "),
    ("لە ئەم", "ژ ڤێ"),
    ("لە ", "ژ "),
    ("ئەم داواکاری", "ئەڤ داخوازی"),
    ("ئەم بەرهەم", "ئەڤ بەرهەم"),
    ("ئەم وەشانە", "ئەڤ وەشانە"),
    ("ئەم بەشە", "ئەڤ بەشە"),
    ("ئەم ", "ئەڤ "),
    ("ئەو ", "ئەو "),
    ("من ", "ئەز "),
    (" تۆ ", " تە "),
    ("داواکارییەکانم", "داخوازیێن من"),
    ("سەبەتەکەم", "سەبەتا من"),
]

# Soft-min keys for buyer home/search chrome (added if missing).
SOFT_MIN: dict[str, dict[str, str]] = {
    "search_trending": {
        "en": "Trending",
        "ar": "الأكثر رواجًا",
        "ckb": "باوترین گەڕانەکان",
        "bad": "باوترین گەڕیان",
    },
    "section_popular_products": {
        "en": "Popular products",
        "ar": "المنتجات الشائعة",
        "ckb": "بەرهەمە باوەکان",
        "bad": "بەرهەمێن باو",
    },
    "nav_messages": {
        "en": "Messages",
        "ar": "الرسائل",
        "ckb": "نامەکان",
        "bad": "پەیام",
    },
    "search_type_prefix": {
        "en": "Search for ",
        "ar": "ابحث عن ",
        "ckb": "بگەڕێ بۆ ",
        "bad": "بگەڕێ بو ",
    },
    "search_type_products": {
        "en": "products, brands…",
        "ar": "منتجات، علامات…",
        "ckb": "بەرهەم، براند…",
        "bad": "بەرهەم، براند…",
    },
    "search_type_phone": {
        "en": "phones & tablets",
        "ar": "هواتف وتابلت",
        "ckb": "مۆبایل و تابلێت",
        "bad": "مۆبایل و تابلێت",
    },
    "search_type_laptop": {
        "en": "laptops",
        "ar": "حواسيب محمولة",
        "ckb": "لابتۆپ",
        "bad": "لابتۆپ",
    },
    "search_type_fashion": {
        "en": "fashion",
        "ar": "أزياء",
        "ckb": "جل و بەرگ",
        "bad": "جل و بەرگ",
    },
    "search_type_home": {
        "en": "home & kitchen",
        "ar": "منزل ومطبخ",
        "ckb": "ماڵ و چێشتخانە",
        "bad": "مال و چێشتخانە",
    },
    "search_type_sku": {
        "en": "SKU or code",
        "ar": "رمز أو SKU",
        "ckb": "SKU یان کۆد",
        "bad": "SKU یان کۆد",
    },
    "section_popular_categories": {
        "en": "Popular categories",
        "ar": "الفئات الشائعة",
        "ckb": "جۆرە باوەکان",
        "bad": "جۆرێن باو",
    },
    "vertical_cars": {
        "en": "Cars",
        "ar": "سيارات",
        "ckb": "ئۆتۆمبێل",
        "bad": "ئۆتۆمبێل",
    },
    "vertical_real_estate": {
        "en": "Real Estate",
        "ar": "عقارات",
        "ckb": "خانووبەرە",
        "bad": "خانووبەرە",
    },
    "vertical_marketplace": {
        "en": "Marketplace",
        "ar": "سوق",
        "ckb": "مارکێت پڵەیس",
        "bad": "مارکێت پڵەیس",
    },
    "vertical_shop": {
        "en": "Lani",
        "ar": "لاني",
        "ckb": "لانی",
        "bad": "لانی",
    },
    "vertical_cars_banner": {
        "en": "Start selling",
        "ar": "ابدأ البيع",
        "ckb": "دەست بکە بە فرۆشتن",
        "bad": "دەست پێ بکە ب فرۆشتن",
    },
    "vertical_re_banner": {
        "en": "Sell your property now",
        "ar": "بع عقارك الآن",
        "ckb": "ئێستا موڵکەکەت بفرۆشە",
        "bad": "نوکە موڵکا تە بفرۆشە",
    },
    "vertical_mkt_banner": {
        "en": "Best offers",
        "ar": "أفضل العروض",
        "ckb": "باشترین ئۆفەرەکان",
        "bad": "باشترین ئۆفەر",
    },
    "chip_home": {
        "en": "Home",
        "ar": "الرئيسية",
        "ckb": "سەرەتا",
        "bad": "سەرەتا",
    },
    "section_flash_deals": {
        "en": "Discounts & limited offers",
        "ar": "خصومات وعروض محدودة",
        "ckb": "داشکان و ئۆفەرە کاتییەکان",
        "bad": "داشکاندن و ئۆفەرێن کاتی",
    },
}

# Explicit Badini overrides for high-visibility buyer keys.
BUYER_KEY_OVERRIDES: dict[str, str] = {
    "add_to_cart": "زێدەکرن بو سەبەت",
    "added_to_cart_short": "زێدەکر بو سەبەت",
    "cancel": "هەڵوەشاندن",
    "cancel_order": "هەڵوەشاندنا داخوازیێ",
    "continue": "بەردەوامبە",
    "ok": "باشە",
    "see_all": "هەمی ببینە",
    "search": "گەڕیان",
    "search_page_title": "گەڕیان",
    "search_hint": "سۆفا، مێز، کورسی… بگەڕێ",
    "search_hint_ai": "گەڕیان بو بەرهەم، SKU، براند…",
    "search_hint_products": "بگەڕێ بو بەرهەم، براند…",
    "search_placeholder_short": "بگەڕێ بو…",
    "search_type_prefix": "بگەڕێ بو ",
    "search_clear_recent": "ژێبەرن",
    "search_trending": "باوترین گەڕیان",
    "cart_title": "سەبەت",
    "cart_empty": "سەبەتا تە بەتاڵە",
    "cart_remove": "ژێبەرن",
    "checkout": "تەواوکرنا کڕینێ",
    "checkout_title": "تەواوکرنا کڕینێ",
    "checkout_complete": "تەواوکرنا کڕینێ",
    "checkout_next": "پاشێ",
    "checkout_back": "زڤڕین",
    "checkout_subtitle": "زانیاریێن کڕینا تە تەواو بکە",
    "nav_home": "سەرەکی",
    "nav_home_ib": "سەرەتا",
    "nav_cart": "سەبەت",
    "nav_cart_ib": "سەبەتا من",
    "nav_categories": "پۆل",
    "nav_categories_ib": "جۆر",
    "nav_deals": "داشکاندن",
    "nav_profile": "هەژمار",
    "nav_profile_ib": "پرۆفایل",
    "nav_wishlist": "دلخواز",
    "nav_sell": "فرۆشتن",
    "nav_videos": "ڤیدیۆ",
    "nav_messages": "پەیام",
    "login_failed": "چوونە ژوورێ سەرکەڤتی نەبوو",
    "orders_title": "داخوازیێن من",
    "orders_empty": "هێشتا هیچ داخوازیەکا تە نینە.\nداخوازیەک بهنێرە دا ل ڤێرە ببینی.",
    "orders_filter_all": "هەمی",
    "orders_filter_active": "چالاک",
    "orders_filter_cancelled": "هەڵوەشای",
    "orders_filter_delivered": "گەهشتین",
    "profile_title": "هەژمار",
    "profile_guest_title": "بخێرهاتن، میڤان",
    "profile_guest_hint": "بچە ژوورێ بو هاوکاتکرنا داخوازی و لیستا دلخواز",
    "profile_cancel": "پاشڤەچوون",
    "profile_saved": "پرۆفایل پاشەکەوت کر",
    "profile_stat_cart": "سەبەت",
    "profile_stat_orders": "داخوازی",
    "profile_stat_wishlist": "دلخواز",
    "profile_section_account": "هەژمار",
    "profile_section_more": "زێدەتر",
    "settings_title": "ڕێکخستن",
    "settings_delete_account": "ژێبەرنا هەژمارێ",
    "error_title": "هەڵە",
    "chip_home": "سەرەتا",
    "section_popular_products": "بەرهەمێن باو",
    "section_popular_categories": "جۆرێن باو",
    "section_flash_deals": "داشکاندن و ئۆفەرێن کاتی",
    "section_best_sellers": "باشترین فرۆشراو",
    "section_categories": "پۆل",
    "home_tab_items": "کاڵا",
    "home_tab_discount": "داشکاندن",
    "home_tab_others": "یێن دی",
    "vertical_cars": "ئۆتۆمبێل",
    "vertical_real_estate": "خانووبەرە",
    "vertical_marketplace": "مارکێت پڵەیس",
    "vertical_shop": "لانی",
    "vertical_cars_banner": "دەست پێ بکە ب فرۆشتن",
    "vertical_re_banner": "نوکە موڵکا تە بفرۆشە",
    "vertical_mkt_banner": "باشترین ئۆفەر",
    "vertical_back_shop": "زڤڕین بو باژێڕ",
    "ai_assistant_action_cart": "سەبەت",
    "ai_assistant_action_orders": "داخوازیێن من",
    "ai_assistant_action_search": "ڤەکرنا گەڕیانێ",
    "ai_search_failed": "گەڕیان نوكە بەردەست نینە. هیڤی دکەم ژنوو هەول بدەڤە.",
    "auth_checkout": "بچە ژوورێ بو تەواوکرنا کڕینێ",
    "auth_orders": "بچە ژوورێ بو دیتنا داخوازیێن تە",
    "auth_profile": "بچە ژوورێ بو دیتنا هەژمارا تە",
    "auth_sheet_default": "بچە ژوورێ بو بەردەوامبوون",
    "back": "زڤڕین",
    "all": "هەمی",
}

# Common overrides applied when the key exists (supplier/admin + buyer extras).
COMMON_KEY_OVERRIDES: dict[str, str] = {
    "cancel": "هەڵوەشاندن",
    "continue": "بەردەوامبە",
    "ok": "باشە",
    "save": "پاشەکەوتکرن",
    "delete": "ژێبەرن",
    "search": "گەڕیان",
    "login": "چوونە ژوورێ",
    "logout": "چوونە دەرێ",
    "settings": "ڕێکخستن",
    "error": "هەڵە",
    "home": "سەرەکی",
    "orders": "داخوازی",
    "products": "بەرهەم",
    "add": "زێدەکرن",
    "edit": "دەستکاری",
    "back": "زڤڕین",
    "dashboard": "داشبۆرد",
    "profile": "پرۆفایل",
    "see_all": "هەمی ببینە",
    "add_to_cart": "زێدەکرن بو سەبەت",
    "nav_home": "سەرەکی",
    "nav_orders": "داخوازی",
    "nav_products": "بەرهەم",
    "nav_settings": "ڕێکخستن",
    "nav_profile": "هەژمار",
    "nav_messages": "پەیام",
    "nav_cart": "سەبەت",
    "error_title": "هەڵە",
    "settings_title": "ڕێکخستن",
}


def load_json(path: Path) -> OrderedDict[str, Any]:
    raw = path.read_text(encoding="utf-8")
    data = json.loads(raw, object_pairs_hook=OrderedDict)
    if not isinstance(data, OrderedDict):
        raise SystemExit(f"Expected object JSON in {path}")
    return data


def dump_json(path: Path, data: OrderedDict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    path.write_text(text, encoding="utf-8")


def apply_replacements(text: str) -> str:
    if not isinstance(text, str) or not text:
        return text
    out = text
    for src, dst in SORANI_TO_BADINI:
        if src in out:
            out = out.replace(src, dst)
    # Normalize accidental double spaces from pronoun swaps.
    out = re.sub(r" {2,}", " ", out)
    return out


def build_bad_from_ckb(
    ckb: OrderedDict[str, Any],
    *,
    key_overrides: dict[str, str] | None = None,
) -> OrderedDict[str, Any]:
    overrides = dict(COMMON_KEY_OVERRIDES)
    if key_overrides:
        overrides.update(key_overrides)
    bad: OrderedDict[str, Any] = OrderedDict()
    for key, value in ckb.items():
        if key in overrides:
            bad[key] = overrides[key]
        elif isinstance(value, str):
            bad[key] = apply_replacements(value)
        else:
            bad[key] = value
    return bad


def ensure_soft_min(locale_path: Path, lang: str) -> int:
    """Insert missing softMin keys; preserve existing order, append new at end."""
    data = load_json(locale_path)
    added = 0
    for key, translations in SOFT_MIN.items():
        if key not in data:
            data[key] = translations[lang]
            added += 1
    if added:
        dump_json(locale_path, data)
    return added


def count_diffs(ckb: OrderedDict[str, Any], bad: OrderedDict[str, Any]) -> int:
    n = 0
    for key, cval in ckb.items():
        if bad.get(key) != cval:
            n += 1
    # Keys only in bad (should not happen) also count as differ.
    for key in bad:
        if key not in ckb:
            n += 1
    return n


def process_buyer() -> dict[str, Any]:
    soft_added: dict[str, int] = {}
    for lang in ("ckb", "ar", "en"):
        soft_added[lang] = ensure_soft_min(BUYER_L10N / f"{lang}.json", lang)

    ckb = load_json(BUYER_L10N / "ckb.json")
    # Ensure softMin on ckb again after reload (already done); build bad.
    bad = build_bad_from_ckb(ckb, key_overrides=BUYER_KEY_OVERRIDES)
    # SoftMin bad values (explicit, even if already present via map).
    for key, translations in SOFT_MIN.items():
        if key not in bad:
            bad[key] = translations["bad"]
        elif key in BUYER_KEY_OVERRIDES:
            bad[key] = BUYER_KEY_OVERRIDES[key]
        else:
            # Prefer curated softMin Badini when we just added the ckb key.
            bad[key] = translations["bad"]

    # Re-order bad to match ckb, then append any soft keys missing from ckb order.
    ordered: OrderedDict[str, Any] = OrderedDict()
    for key in ckb:
        ordered[key] = bad.get(key, ckb[key])
    for key in bad:
        if key not in ordered:
            ordered[key] = bad[key]

    dump_json(BUYER_L10N / "bad.json", ordered)
    soft_added["bad"] = sum(1 for k in SOFT_MIN if k in ordered)

    return {
        "app": "buyer",
        "ckb_keys": len(ckb),
        "bad_keys": len(ordered),
        "diff_from_ckb": count_diffs(ckb, ordered),
        "soft_min_added": soft_added,
    }


def process_app(name: str, l10n_dir: Path) -> dict[str, Any]:
    ckb_path = l10n_dir / "ckb.json"
    if not ckb_path.exists():
        raise SystemExit(f"Missing {ckb_path}")
    ckb = load_json(ckb_path)
    bad = build_bad_from_ckb(ckb)
    dump_json(l10n_dir / "bad.json", bad)
    return {
        "app": name,
        "ckb_keys": len(ckb),
        "bad_keys": len(bad),
        "diff_from_ckb": count_diffs(ckb, bad),
    }


def main() -> None:
    results = [
        process_buyer(),
        process_app("supplier", SUPPLIER_L10N),
        process_app("admin", ADMIN_L10N),
    ]

    print("=== Badini l10n build summary ===")
    for r in results:
        print(
            f"{r['app']}: ckb={r['ckb_keys']} keys, bad={r['bad_keys']} keys, "
            f"values differing from ckb={r['diff_from_ckb']}"
        )
        if "soft_min_added" in r:
            sa = r["soft_min_added"]
            print(
                "  softMin keys ensured — "
                f"ckb added {sa.get('ckb', 0)}, ar added {sa.get('ar', 0)}, "
                f"en added {sa.get('en', 0)}; bad has {sa.get('bad', 0)} softMin keys"
            )


if __name__ == "__main__":
    main()
