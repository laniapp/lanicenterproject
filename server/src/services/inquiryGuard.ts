/** Reject buyer→seller questions that leak phone, location, or account identity. */

const LOCATION_WORDS = [
  // Iraq governorates + major cities (EN + common spellings)
  'erbil', 'hawler', 'hewlêr', 'hewler', 'irbil', 'arbil', 'arbaeel',
  'sulaymaniyah', 'sulaimani', 'suleimani', 'slemani', 'silêmanî', 'suli',
  'duhok', 'dahuk', 'dohuk', 'dhok',
  'baghdad', 'bagdad', 'bagdadh',
  'kirkuk', 'karkuk', 'karkook',
  'basra', 'basrah', 'basara',
  'mosul', 'mousil', 'nineveh', 'ninawa', 'ninewa',
  'najaf', 'karbala', 'kerbala', 'anbar', 'nasiriyah', 'nassiriyah',
  'amarah', 'amara', 'diwaniyah', 'diwaniya', 'qadisiyah', 'qadisiyyah',
  'ramadi', 'fallujah', 'falluja', 'tikrit', 'samarra', 'samara',
  'zakho', 'zaxo', 'akre', 'aqrah', 'halabja', 'halabjah',
  'ranya', 'raniye', 'soran', 'shaqlawa', 'koya', 'koysinjaq',
  'iraq', 'iraqi', 'kurdistan', 'kurdistani', 'krg',
  'babylon', 'babil', 'hilla', 'hillah', 'wasit', 'kut', 'al kut',
  'dhi qar', 'thi qar', 'maysan', 'missan', 'muthanna', 'samawah',
  'salahuddin', 'salah al din', 'diyala', 'baqubah', 'baquba',
  'khanaqin', 'mandali', 'kifri', 'kalar', 'chamchamal', 'penjwen',
  'qaladze', 'qaladiza', 'saidsadiq', 'said sadiq', 'darbandikhan',
  'halabja tad', 'sharazur', 'tasluja', 'arbat', 'bazian',
  'amedi', 'amadiya', 'bardarash', 'shekhan', 'semel', 'sumel',
  'makhmur', 'makhmour', 'hawija', 'daquq', 'altun kupri',
  'tuz khurmatu', 'tooz', 'rawanduz', 'rawanduz', 'choman', 'mergasur',
  'taqtaq', 'qushtapa', 'khabat', 'pirmam', 'salahaddin', 'korek',
  'bnaslawa', 'daratu', 'kasnazan', 'khanzad', 'baharka',
  'tanjero', 'qliasan', 'sarchinar', 'goizha',
  // Erbil / Slemani / Duhok neighborhoods & compounds
  'ankawa', 'ainkawa', 'italian city', 'dream city', 'empire city',
  'naz city', 'english village', 'american village', 'gulan', 'gulan street',
  'newroz', 'brayati', 'ronaky', 'ronaki', 'azadi', 'setaqan', 'badawa',
  'zanco', 'minara', 'sharawani', 'bakhtyari', 'bakhtiari', 'hasarost',
  'massif', 'nishtiman', 'majidi', 'family mall', 'family city',
  'raparin', 'salim street', 'malik mahmud', 'malta', 'masike', 'sharia',
  'kurani ainkawa', 'naza city', 'royal city', 'mr5', 'mr4', 'mr7',
  // Nearby / common leak cities
  'istanbul', 'ankara', 'diyarbakir', 'van', 'hakkari', 'sirnak',
  'tehran', 'urmia', 'orumiyeh', 'sanandaj', 'kermanshah', 'mahabad',
  'damascus', 'aleppo', 'qamishli', 'hasakah', 'dubai', 'sharjah',
  'abu dhabi', 'doha', 'kuwait', 'amman', 'beirut', 'riyadh', 'jeddah',
  // Generic location nouns
  'governorate', 'province', 'municipality', 'address', 'location',
  'city', 'town', 'village', 'suburb', 'neighborhood', 'neighbourhood',
  'district', 'quarter', 'compound', 'complex', 'camp', 'camp city',
  'street', 'streets', 'road', 'roads', 'avenue', 'avenues',
  'boulevard', 'blvd', 'lane', 'drive', 'highway', 'freeway',
  'expressway', 'motorway', 'alley', 'alleys', 'roundabout',
  'intersection', 'crossroad', 'bypass', 'flyover', 'overpass',
  'ring road', 'ringroad', 'gps', 'coordinates', 'pin drop', 'plus code',
  'what3words', 'map pin', 'google maps', 'waze', 'drop pin',
  'apartment', 'apt', 'flat', 'villa', 'building', 'block', 'floor',
  'house', 'home address', 'my house', 'my home', 'my place',
  'deliver to', 'delivery to', 'ship to', 'shipped to', 'come to',
  'visit me', 'pick up from', 'pickup from', 'drop off', 'meet me at',
  'near the', 'next to', 'behind the', 'in front of', 'opposite',
  'beside', 'close to', 'around the corner',
  // Kurdish
  'هەولێر', 'سلێمانی', 'دهۆک', 'دهوك', 'بەغدا', 'کەرکووک', 'کەرکوک',
  'بەسرە', 'مووسڵ', 'نەجەف', 'کەربەلا', 'زاخۆ', 'هەڵەبجە', 'ڕانیە',
  'سۆران', 'شەقڵاوە', 'کۆیە', 'ئاکرێ', 'ئامێدی', 'بەردەڕەش', 'شێخان',
  'سێمێل', 'قەڵادزێ', 'چەمچەماڵ', 'کەلار', 'کفری', 'پێنجوێن', 'خانەقین',
  'مەخموور', 'پیرمام', 'کۆیسنجاق', 'ڕەواندز', 'چۆمان', 'مێرگەسۆر',
  'عێراق', 'کوردستان', 'هەرێم',
  'ئەنکاوا', 'عەنکاوە', 'گولان', 'نەورۆز', 'برایەتی', 'ڕوناکی', 'ئازادی',
  'باختیاری', 'زانکۆ', 'منارە', 'شارەوانی', 'خەبات', 'قوشتەپە', 'بێتواتا',
  'شار', 'شارەکەم', 'شارۆچکە', 'گوند', 'پارێزگا', 'ناونیشان', 'گەڕەک',
  'گەڕەکەکەم', 'شوێن', 'شوێنەکەم', 'نەخشە', 'شەقام', 'ڕێگا', 'ڕێگای',
  'کۆلان', 'خانوو', 'خانووەکەم', 'ماڵ', 'ماڵەکەم', 'باڵەخانە', 'نهۆم',
  'شوقە', 'ڤێلا', 'کۆمەڵگا', 'نزیک', 'بەرامبەر', 'پشت', 'بەردەم',
  'لای', 'بینەرە', 'گەیاندن بۆ', 'بهێنە',
  // Arabic
  'اربيل', 'أربيل', 'هولير', 'السليمانية', 'السليمانيه', 'دهوك', 'دهوك',
  'بغداد', 'كركوك', 'البصرة', 'الموصل', 'النجف', 'كربلاء', 'الانبار',
  'الأنبار', 'الناصرية', 'العمارة', 'الديوانية', 'ramadi', 'الرمادي',
  'الفلوجة', 'تكريت', 'سامراء', 'زاخو', 'حلبجة', 'عقرة', 'راوندوز',
  'العراق', 'كردستان', 'اقليم', 'إقليم',
  'مدينة', 'المدينة', 'مدينتي', 'محافظة', 'المحافظة', 'عنوان', 'العنوان',
  'حي', 'الحي', 'حينا', 'منطقة', 'المنطقة', 'مجمع', 'المجمع',
  'شارع', 'الشارع', 'طريق', 'الطريق', 'زقاق', 'جادة', 'ساحة',
  'موقع', 'الموقع', 'خريطة', 'الخريطة', 'منزل', 'المنزل', 'بيتي',
  'دار', 'عمارة', 'بناية', 'شقة', 'طابق', 'فيلا', 'قرب', 'بجانب',
  'خلف', 'امام', 'أمام', 'مقابل', 'توصيل الى', 'توصيل إلى', 'اوصل الى'
];

const ACCOUNT_WORDS = [
  'instagram',
  'facebook',
  'telegram',
  'whatsapp',
  'tiktok',
  'snapchat',
  'viber',
  'username',
  'account',
  'my name',
  'call me',
  'ناوم',
  'ناوی من',
  'ئەکاونت',
  'هەژمارم',
  'واتساپ',
  'واتساب',
  'تێلێگرام',
  'اینستاگرام',
  'اسمي',
  'حسابي',
  'يوزر'
];

const STREET_RE = [
  /\b(street|streets|road|roads|avenue|avenues|boulevard|blvd\.?|lane|lanes|drive|drv\.?|highway|highways|freeway|expressway|motorway|alley|alleys|roundabout|intersection|crossroad|bypass|flyover|overpass|underpass|ring\s*road)\b/i,
  /\b\d{2,4}\s*(m|meter|meters|metre|metres|متر|مەتر)\b/i,
  /\b(100m|120m|150m|60m|40m|30m|20m)\b/i,
  /\b(house|home|flat|apt\.?|apartment|villa|building|blk|block|floor|unit|#)\s*#?\s*\d{1,5}\b/i,
  /\b(near|next to|behind|opposite|beside|in front of|close to)\b.{0,40}\b(mosque|masjid|mall|market|hospital|school|park|hotel|university|church)\b/i,
  /(شارع|شوارع|طريق|طرق|زقاق|جادة|ساحة|حي|حينا|منطقة|مجمع|عمارة|بناية|شقة|طابق|فيلا)/,
  /(شەقام|ڕێگا|ڕێگای|کۆلان|گەڕەک|گوند|شارۆچکە|باڵەخانە|نهۆم|خانوو|ماڵەکەم)/,
  /\b(deliver(?:y)?|ship(?:ping)?|come|visit|meet|pickup|pick\s*up|drop\s*off)\b.{0,24}\b(to|at|from|my)\b/i,
  /(گەیاندن|بهێنرێ|بهێنە|وەربگرە|بێنە لام|هاتن بۆ)/,
  /(توصيل|اوصل|تعال|قابلني|استلام من)/,
  /\bplus\.codes?\b|\b[A-Z0-9]{4,8}\+[A-Z0-9]{2,3}\b/,
  /(?:^|\s)\/\/\/\s?\p{L}+\.\p{L}+\.\p{L}+/u,
  /\b(?:geo:|maps\.google|goo\.gl\/maps|maps\.app\.goo\.gl|waze\.com)\b/i
];

function hasWord(text: string, word: string): boolean {
  const escaped = word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const re = new RegExp(`(^|[^\\p{L}\\p{N}_])${escaped}([^\\p{L}\\p{N}_]|$)`, 'iu');
  return re.test(text);
}

export function inquiryMessageRestricted(raw: string): boolean {
  const text = String(raw || '').trim();
  if (!text) return false;

  if (/(?:(?:\+|00)\s*964|0)?\s*7[3-9](?:[\s.-]?\d){8}/.test(text)) return true;
  if (/(?:\+|00)\d{1,3}[\s.-]?\d(?:[\s.-]?\d){7,14}/.test(text)) return true;
  if (/\d(?:[\s.-]?\d){9,}/.test(text)) return true;

  if (/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i.test(text)) return true;
  if (/(?:https?:\/\/|www\.)\S+/i.test(text)) return true;
  if (/(?:wa\.me|t\.me|bit\.ly|instagram\.com|facebook\.com|tiktok\.com|snapchat\.com)\//i.test(text)) {
    return true;
  }
  if (/(?:^|[^\p{L}\p{N}_])@[A-Za-z0-9._]{3,}/u.test(text)) return true;

  if (/\d{1,3}\.\d{3,}\s*[,،]\s*\d{1,3}\.\d{3,}/.test(text)) return true;
  if (/-?\d{1,3}\.\d{3,}\s*[,،\s]\s*-?\d{1,3}\.\d{3,}/.test(text)) return true;

  for (const re of STREET_RE) {
    if (re.test(text)) return true;
  }

  const lower = text.toLowerCase();
  for (const w of LOCATION_WORDS) {
    if (hasWord(lower, w.toLowerCase())) return true;
  }
  for (const w of ACCOUNT_WORDS) {
    if (hasWord(lower, w.toLowerCase())) return true;
  }
  return false;
}
