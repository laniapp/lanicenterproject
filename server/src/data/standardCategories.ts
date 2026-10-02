/**
 * Standard marketplace category taxonomy (Alibaba-style).
 * Seeded per seller; storefront only shows nodes that have products in-subtree.
 */
export type StandardCategoryNode = {
  slug: string;
  nameEn: string;
  nameCkb: string;
  nameAr: string;
  children?: StandardCategoryNode[];
};

export const STANDARD_CATEGORY_TREE: StandardCategoryNode[] = [
  {
    slug: 'home-garden',
    nameEn: 'Home & Garden',
    nameCkb: 'ماڵ و باخچە',
    nameAr: 'المنزل والحديقة',
    children: [
      {
        slug: 'furniture',
        nameEn: 'Furniture',
        nameCkb: 'کەلوپەلی ماڵ',
        nameAr: 'أثاث',
        children: [
          { slug: 'sofas-living', nameEn: 'Sofas & Living', nameCkb: 'سۆفا و ژووری دانیشتن', nameAr: 'كنب ومعيشة' },
          { slug: 'bedroom-furniture', nameEn: 'Bedroom', nameCkb: 'ژووری خەوتن', nameAr: 'غرفة نوم' },
          { slug: 'dining-kitchen-furniture', nameEn: 'Dining & Kitchen', nameCkb: 'نانخواردن و چێشتخانە', nameAr: 'سفرة ومطبخ' },
          { slug: 'office-furniture', nameEn: 'Office Furniture', nameCkb: 'کەلوپەلی ئۆفیس', nameAr: 'أثاث مكتبي' },
          { slug: 'outdoor-furniture', nameEn: 'Outdoor Furniture', nameCkb: 'کەلوپەلی دەرەوە', nameAr: 'أثاث خارجي' },
          { slug: 'storage-furniture', nameEn: 'Storage', nameCkb: 'کۆگا', nameAr: 'تخزين' }
        ]
      },
      {
        slug: 'lighting',
        nameEn: 'Lighting',
        nameCkb: 'ڕووناکی',
        nameAr: 'إضاءة',
        children: [
          { slug: 'ceiling-lights', nameEn: 'Ceiling Lights', nameCkb: 'چرای سەقف', nameAr: 'إضاءة سقف' },
          { slug: 'floor-table-lamps', nameEn: 'Floor & Table Lamps', nameCkb: 'چرای زەوی و مێز', nameAr: 'أبجورات' },
          { slug: 'outdoor-lighting', nameEn: 'Outdoor Lighting', nameCkb: 'ڕووناکی دەرەوە', nameAr: 'إضاءة خارجية' }
        ]
      },
      {
        slug: 'home-decor',
        nameEn: 'Home Decor',
        nameCkb: 'ڕازاندنەوە',
        nameAr: 'ديكور',
        children: [
          { slug: 'wall-art-mirrors', nameEn: 'Wall Art & Mirrors', nameCkb: 'وێنە و ئاوێنە', nameAr: 'لوحات ومرايا' },
          { slug: 'rugs-carpets', nameEn: 'Rugs & Carpets', nameCkb: 'فەرش و قالی', nameAr: 'سجاد' },
          { slug: 'cushions-throws', nameEn: 'Cushions & Throws', nameCkb: 'بالشت و بەتانی', nameAr: 'وسائد وبطانيات' },
          { slug: 'vases-ornaments', nameEn: 'Vases & Ornaments', nameCkb: 'گۆزە و ڕازاوە', nameAr: 'مزهريات وتحف' }
        ]
      },
      {
        slug: 'kitchen-dining',
        nameEn: 'Kitchen & Dining',
        nameCkb: 'چێشتخانە و نانخواردن',
        nameAr: 'مطبخ وسفرة',
        children: [
          { slug: 'cookware', nameEn: 'Cookware', nameCkb: 'ئامێری چێشتلێنان', nameAr: 'أواني طبخ' },
          { slug: 'tableware', nameEn: 'Tableware', nameCkb: 'ئامێری سفرە', nameAr: 'أدوات سفرة' },
          { slug: 'kitchen-storage', nameEn: 'Kitchen Storage', nameCkb: 'کۆگای چێشتخانە', nameAr: 'تخزين مطبخ' },
          { slug: 'small-appliances', nameEn: 'Small Appliances', nameCkb: 'ئامێری بچووک', nameAr: 'أجهزة صغيرة' }
        ]
      },
      {
        slug: 'bedding-bath',
        nameEn: 'Bedding & Bath',
        nameCkb: 'جێگە و حەمام',
        nameAr: 'مفروشات وحمام',
        children: [
          { slug: 'bedding-sets', nameEn: 'Bedding Sets', nameCkb: 'سێتی جێگە', nameAr: 'اطقم سرير' },
          { slug: 'mattresses-pillows', nameEn: 'Mattresses & Pillows', nameCkb: 'ماتراس و بالشت', nameAr: 'مراتب ووسائد' },
          { slug: 'bath-towels', nameEn: 'Bath & Towels', nameCkb: 'حەمام و خاولی', nameAr: 'حمام ومناشف' }
        ]
      }
    ]
  },
  {
    slug: 'electronics',
    nameEn: 'Electronics',
    nameCkb: 'ئەلیکترۆنیات',
    nameAr: 'إلكترونيات',
    children: [
      {
        slug: 'phones-tablets',
        nameEn: 'Phones & Tablets',
        nameCkb: 'مۆبایل و تابلێت',
        nameAr: 'هواتف وتابلت',
        children: [
          { slug: 'smartphones', nameEn: 'Smartphones', nameCkb: 'سمارتفۆن', nameAr: 'هواتف ذكية' },
          { slug: 'tablets', nameEn: 'Tablets', nameCkb: 'تابلێت', nameAr: 'أجهزة لوحية' },
          { slug: 'phone-accessories', nameEn: 'Phone Accessories', nameCkb: 'پێداویستی مۆبایل', nameAr: 'إكسسوارات جوال' }
        ]
      },
      {
        slug: 'computers',
        nameEn: 'Computers',
        nameCkb: 'کۆمپیوتەر',
        nameAr: 'حواسيب',
        children: [
          { slug: 'laptops', nameEn: 'Laptops', nameCkb: 'لاپتۆپ', nameAr: 'لابتوب' },
          { slug: 'desktops', nameEn: 'Desktops', nameCkb: 'دێسکتۆپ', nameAr: 'أجهزة مكتبية' },
          { slug: 'computer-parts', nameEn: 'Parts & Accessories', nameCkb: 'پارچە و پێداویستی', nameAr: 'قطع وإكسسوارات' }
        ]
      },
      {
        slug: 'tv-audio',
        nameEn: 'TV & Audio',
        nameCkb: 'تیڤی و دەنگ',
        nameAr: 'تلفزيون وصوت',
        children: [
          { slug: 'televisions', nameEn: 'Televisions', nameCkb: 'تیڤی', nameAr: 'تلفزيونات' },
          { slug: 'speakers-headphones', nameEn: 'Speakers & Headphones', nameCkb: 'سپیکەر و هێدفۆن', nameAr: 'سماعات' }
        ]
      }
    ]
  },
  {
    slug: 'fashion',
    nameEn: 'Fashion',
    nameCkb: 'فاشن',
    nameAr: 'أزياء',
    children: [
      {
        slug: 'women-fashion',
        nameEn: "Women's Fashion",
        nameCkb: 'فاشنی ژنان',
        nameAr: 'أزياء نسائية',
        children: [
          { slug: 'women-clothing', nameEn: 'Clothing', nameCkb: 'جلوبەرگ', nameAr: 'ملابس' },
          { slug: 'women-shoes', nameEn: 'Shoes', nameCkb: 'پێڵاو', nameAr: 'أحذية' },
          { slug: 'women-bags', nameEn: 'Bags', nameCkb: 'جانتا', nameAr: 'حقائب' }
        ]
      },
      {
        slug: 'men-fashion',
        nameEn: "Men's Fashion",
        nameCkb: 'فاشنی پیاوان',
        nameAr: 'أزياء رجالية',
        children: [
          { slug: 'men-clothing', nameEn: 'Clothing', nameCkb: 'جلوبەرگ', nameAr: 'ملابس' },
          { slug: 'men-shoes', nameEn: 'Shoes', nameCkb: 'پێڵاو', nameAr: 'أحذية' }
        ]
      },
      {
        slug: 'kids-fashion',
        nameEn: 'Kids',
        nameCkb: 'منداڵان',
        nameAr: 'أطفال',
        children: [
          { slug: 'kids-clothing', nameEn: 'Kids Clothing', nameCkb: 'جلوبەرگی منداڵ', nameAr: 'ملابس أطفال' },
          { slug: 'kids-shoes', nameEn: 'Kids Shoes', nameCkb: 'پێڵاوی منداڵ', nameAr: 'أحذية أطفال' }
        ]
      }
    ]
  },
  {
    slug: 'beauty-health',
    nameEn: 'Beauty & Health',
    nameCkb: 'جوانی و تەندروستی',
    nameAr: 'جمال وصحة',
    children: [
      { slug: 'skincare', nameEn: 'Skincare', nameCkb: 'چاودێری پێست', nameAr: 'عناية بالبشرة' },
      { slug: 'makeup', nameEn: 'Makeup', nameCkb: 'میکاپ', nameAr: 'مكياج' },
      { slug: 'haircare', nameEn: 'Haircare', nameCkb: 'چاودێری قژ', nameAr: 'عناية بالشعر' },
      { slug: 'personal-care', nameEn: 'Personal Care', nameCkb: 'چاودێری کەسی', nameAr: 'عناية شخصية' }
    ]
  },
  {
    slug: 'sports-outdoors',
    nameEn: 'Sports & Outdoors',
    nameCkb: 'وەرزش و دەرەوە',
    nameAr: 'رياضة وهواء طلق',
    children: [
      { slug: 'fitness', nameEn: 'Fitness', nameCkb: 'فیتنێس', nameAr: 'لياقة' },
      { slug: 'camping-hiking', nameEn: 'Camping & Hiking', nameCkb: 'کامپ و شاخەوانی', nameAr: 'تخييم وتسلق' },
      { slug: 'cycling', nameEn: 'Cycling', nameCkb: 'پاسکیلسواری', nameAr: 'دراجات' },
      { slug: 'team-sports', nameEn: 'Team Sports', nameCkb: 'وەرزشی تیم', nameAr: 'رياضات جماعية' }
    ]
  },
  {
    slug: 'auto-tools',
    nameEn: 'Auto & Tools',
    nameCkb: 'ئۆتۆمبێل و ئامراز',
    nameAr: 'سيارات وأدوات',
    children: [
      { slug: 'car-accessories', nameEn: 'Car Accessories', nameCkb: 'پێداویستی ئۆتۆ', nameAr: 'إكسسوارات سيارات' },
      { slug: 'tools-hardware', nameEn: 'Tools & Hardware', nameCkb: 'ئامراز و هاردوێر', nameAr: 'عدد وأدوات' },
      { slug: 'safety-security', nameEn: 'Safety & Security', nameCkb: 'سەلامەتی', nameAr: 'سلامة وأمان' }
    ]
  },
  {
    slug: 'toys-baby',
    nameEn: 'Toys & Baby',
    nameCkb: 'یاری و کۆرپە',
    nameAr: 'ألعاب ورضع',
    children: [
      { slug: 'toys-games', nameEn: 'Toys & Games', nameCkb: 'یاری و گەیم', nameAr: 'ألعاب' },
      { slug: 'baby-gear', nameEn: 'Baby Gear', nameCkb: 'پێداویستی کۆرپە', nameAr: 'مستلزمات رضّع' },
      { slug: 'school-supplies', nameEn: 'School Supplies', nameCkb: 'پێداویستی قوتابخانە', nameAr: 'مستلزمات مدرسية' }
    ]
  },
  {
    slug: 'food-grocery',
    nameEn: 'Food & Grocery',
    nameCkb: 'خۆراک',
    nameAr: 'أغذية',
    children: [
      { slug: 'pantry', nameEn: 'Pantry', nameCkb: 'کۆگای خۆراک', nameAr: 'مونة' },
      { slug: 'snacks-sweets', nameEn: 'Snacks & Sweets', nameCkb: 'خواردنی سووک و شیرینی', nameAr: 'وجبات خفيفة وحلويات' },
      { slug: 'beverages', nameEn: 'Beverages', nameCkb: 'خواردنەوە', nameAr: 'مشروبات' }
    ]
  }
];
