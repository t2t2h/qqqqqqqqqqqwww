// ============================================================================
//  AflatoonKurdi — Number Sender + تفكيك الحروف
//  © أفلاطون (Aflatoon) & كردي (Kurdi) — جميع الحقوق محفوظة.
//
//  dylib مستقل بدون Substrate: يُحقن في IPA عبر Sideloadly / ESign / Feather.
//  1) Number Sender : يرسل الرسالة تلقائياً لحظة اكتمال N خانة رقمية.
//  2) تفكيك الحروف  : "حسين" -> "ح س ي ن" أثناء الكتابة.
//  3) منيو عائم أسود + أزرق غامق جداً بإطار نيون.
// ============================================================================

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>

#define AK_CREDIT_AR @"حقوق: أفلاطون  ·  كردي"
#define AK_CREDIT_EN @"© Aflatoon × Kurdi — All rights reserved"

// ───────────────────────── الألوان ─────────────────────────
#define AKC(r,g,b,a) [UIColor colorWithRed:(r)/255.0 green:(g)/255.0 blue:(b)/255.0 alpha:(a)]
#define AK_BLACK   AKC(0,0,4,1)
#define AK_NAVY0   AKC(2,8,26,1)
#define AK_NAVY1   AKC(5,16,52,1)
#define AK_ACCENT  AKC(47,107,255,1)
#define AK_CYAN    AKC(0,180,255,1)
#define AK_TEXT    AKC(232,239,255,1)
#define AK_MUTED   AKC(127,147,201,1)
#define AK_GREEN   AKC(34,197,94,1)
#define AK_RED     AKC(239,68,68,1)

// ───────────────────────── الإعدادات ─────────────────────────
static NSString *const kSendOn  = @"AKK_sendOn";
static NSString *const kDigits  = @"AKK_digits";
static NSString *const kSplitOn = @"AKK_splitOn";
static NSString *const kHaptic  = @"AKK_haptic";
static NSString *const kMouse   = @"AKK_mouse";

static BOOL gSendOn = YES, gSplitOn = NO, gHaptic = YES, gMouse = YES;
static NSInteger gDigits = 2;

#define AK_MAXDIGITS 100
static NSString *const AKLiveNote  = @"AKKLiveNote";
static NSString *const AKToastNote = @"AKKToastNote";

static void AKLoad(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    gSendOn  = [d objectForKey:kSendOn]  ? [d boolForKey:kSendOn]  : YES;
    gSplitOn = [d objectForKey:kSplitOn] ? [d boolForKey:kSplitOn] : NO;
    gHaptic  = [d objectForKey:kHaptic]  ? [d boolForKey:kHaptic]  : YES;
    gMouse   = [d objectForKey:kMouse]   ? [d boolForKey:kMouse]   : YES;
    gDigits  = [d objectForKey:kDigits]  ? [d integerForKey:kDigits] : 2;
    if (gDigits < 1) gDigits = 1;
    if (gDigits > AK_MAXDIGITS) gDigits = AK_MAXDIGITS;
}
static void AKSave(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setBool:gSendOn forKey:kSendOn];
    [d setBool:gSplitOn forKey:kSplitOn];
    [d setBool:gHaptic forKey:kHaptic];
    [d setBool:gMouse forKey:kMouse];
    [d setInteger:gDigits forKey:kDigits];
}

// ───────────────────────── أدوات النص ─────────────────────────
static BOOL AKIsDigitChar(unichar c) {
    return (c >= '0' && c <= '9') || (c >= 0x0660 && c <= 0x0669) ||
           (c >= 0x06F0 && c <= 0x06F9) || (c >= 0xFF10 && c <= 0xFF19);
}
// كل الأرقام في النص (إنجليزي/عربي/فارسي/عريض) مُحوَّلة إلى 0-9 — مثل صفحة Number Sender الأصلية
static NSString *AKDigitsOf(NSString *s) {
    NSMutableString *o = [NSMutableString string];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (!AKIsDigitChar(c)) continue;
        unichar a = c;
        if (c >= 0x0660 && c <= 0x0669) a = (unichar)('0' + (c - 0x0660));
        else if (c >= 0x06F0 && c <= 0x06F9) a = (unichar)('0' + (c - 0x06F0));
        else if (c >= 0xFF10 && c <= 0xFF19) a = (unichar)('0' + (c - 0xFF10));
        [o appendFormat:@"%C", a];
    }
    return o;
}
static BOOL AKIsSpaceSeq(NSString *c) {
    if (!c.length) return NO;
    return [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[c characterAtIndex:0]];
}
static BOOL AKIsLetterSeq(NSString *c) {
    if (!c.length) return NO;
    return [[NSCharacterSet letterCharacterSet] characterIsMember:[c characterAtIndex:0]];
}
static BOOL AKLastIsLetter(NSString *s) {
    if (!s.length) return NO;
    NSRange r = [s rangeOfComposedCharacterSequenceAtIndex:s.length - 1];
    return AKIsLetterSeq([s substringWithRange:r]);
}

// إضافة حرف مكتوب (تدريجياً) مع التفكيك. فجوة الكلمات = مسافتان.
static void AKAppendTyped(NSMutableString *o, NSString *c) {
    BOOL sp = AKIsSpaceSeq(c), L = AKIsLetterSeq(c);
    if (sp) {
        if (!o.length) return;
        unichar last = [o characterAtIndex:o.length - 1];
        if (last == ' ') return;
        [o appendString:AKLastIsLetter(o) ? @"  " : @" "];
        return;
    }
    if (L && o.length) {
        unichar last = [o characterAtIndex:o.length - 1];
        if (last != ' ' && AKLastIsLetter(o)) [o appendString:@" "];
    }
    [o appendString:c];
}

// تطبيع كامل (لصق / تعديل غير تدريجي)
static NSString *AKNormalize(NSString *s) {
    NSMutableString *o = [NSMutableString string];
    __block NSInteger run = 0, tokLen = 0, prevTok = 0;
    __block BOOL lastLetter = NO;
    [s enumerateSubstringsInRange:NSMakeRange(0, s.length)
                          options:NSStringEnumerationByComposedCharacterSequences
                       usingBlock:^(NSString *c, NSRange r, NSRange er, BOOL *stop) {
        if (AKIsSpaceSeq(c)) {
            if (run == 0) prevTok = tokLen;
            run++; tokLen = 0;
            return;
        }
        BOOL L = AKIsLetterSeq(c);
        if (o.length) {
            if (run > 0) {
                if (lastLetter && L) [o appendString:(run == 1 && prevTok == 1) ? @" " : @"  "];
                else [o appendString:@" "];
            } else if (lastLetter && L) {
                [o appendString:@" "];
            }
        }
        [o appendString:c];
        lastLetter = L; run = 0; tokLen++;
    }];
    if (run > 0 && o.length) [o appendString:lastLetter ? @"  " : @" "];
    return o;
}

// حساب النص الجديد بعد تفكيك الحروف حسب نوع التغيير
static NSString *AKSplitDelta(NSString *prev, NSString *cur) {
    if (cur.length > prev.length && [cur hasPrefix:prev]) {
        NSMutableString *o = [prev mutableCopy];
        NSString *delta = [cur substringFromIndex:prev.length];
        [delta enumerateSubstringsInRange:NSMakeRange(0, delta.length)
                                  options:NSStringEnumerationByComposedCharacterSequences
                               usingBlock:^(NSString *c, NSRange r, NSRange er, BOOL *stop) {
            AKAppendTyped(o, c);
        }];
        return o;
    }
    if (cur.length < prev.length && [prev hasPrefix:cur]) {
        // حذف: نزيل الفراغات المعلّقة بعد آخر حرف (الحرف يُحذف مع مسافته)
        NSString *t = cur;
        while (t.length && [t characterAtIndex:t.length - 1] == ' ') t = [t substringToIndex:t.length - 1];
        if (t.length < cur.length && AKLastIsLetter(t)) return t;
        return cur;
    }
    return AKNormalize(cur);
}

// ───────────────────────── النافذة الشفافة (تمرّر اللمس للّعبة) ─────────────────────────
@interface AKPassWindow : UIWindow
@end
@implementation AKPassWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    if (v == self || v == self.rootViewController.view) return nil;
    return v;
}
@end

static AKPassWindow *gWindow = nil;
static char kPrevKey;

// ───────────────────────── المنيو ─────────────────────────
@interface AKPanel : UIView
@property (nonatomic, strong) UIView *inner;
@property (nonatomic, strong) UIScrollView *scroll, *presetScroll;
@property (nonatomic, strong) UILabel *digitLabel, *statusBadge, *customLabel, *mirrorLabel, *countLabel, *toastLabel;
@property (nonatomic, strong) NSMutableArray<UIButton *> *presetBtns;
@property (nonatomic, strong) UISwitch *swSend, *swMouse, *swSplit, *swHaptic;
- (void)refresh;
@end

static UILabel *AKLabel(NSString *t, CGFloat size, UIFontWeight w, UIColor *col, NSTextAlignment al) {
    UILabel *l = [UILabel new];
    l.text = t; l.textColor = col; l.textAlignment = al;
    l.font = [UIFont systemFontOfSize:size weight:w];
    return l;
}
static CAGradientLayer *AKGrad(NSArray *cols, CGPoint s, CGPoint e) {
    CAGradientLayer *g = [CAGradientLayer layer];
    NSMutableArray *cg = [NSMutableArray array];
    for (UIColor *c in cols) [cg addObject:(id)c.CGColor];
    g.colors = cg; g.startPoint = s; g.endPoint = e;
    return g;
}

// الخيارات الجاهزة — نفس قائمة صفحة Number Sender الأصلية (17 خياراً)
static NSArray<NSArray *> *AKPresets(void) {
    return @[@[@"عشرات",2],@[@"مئات",3],@[@"آلاف",4],
             @[@"عشرات الآلاف",5],@[@"مئات الآلاف",6],
             @[@"مليون",7],@[@"عشرة ملايين",8],@[@"مئة مليون",9],
             @[@"مليار",10],@[@"عشرة مليارات",11],@[@"مئة مليار",12],
             @[@"تريليون",13],@[@"عشرة تريليونات",14],
             @[@"مئة تريليون",15],@[@"كوادريليون",16],
             @[@"كوينتليون",19],@[@"سكستليون",22]];
}

@implementation AKPanel {
    CAGradientLayer *_bgGrad;
}

- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.backgroundColor = UIColor.clearColor;
    // توهّج نيون خارجي
    self.layer.shadowColor = AK_ACCENT.CGColor;
    self.layer.shadowRadius = 20;
    self.layer.shadowOpacity = 0.6;
    self.layer.shadowOffset = CGSizeZero;
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"shadowOpacity"];
    pulse.fromValue = @0.35; pulse.toValue = @0.85; pulse.duration = 1.6;
    pulse.autoreverses = YES; pulse.repeatCount = HUGE_VALF;
    [self.layer addAnimation:pulse forKey:@"pulse"];

    _inner = [[UIView alloc] initWithFrame:self.bounds];
    _inner.layer.cornerRadius = 22;
    _inner.layer.masksToBounds = YES;
    _inner.layer.borderWidth = 1.4;
    _inner.layer.borderColor = AK_ACCENT.CGColor;
    _inner.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _bgGrad = AKGrad(@[AK_BLACK, AK_NAVY0, AK_NAVY1], CGPointMake(0.2, 0), CGPointMake(0.8, 1));
    [_inner.layer addSublayer:_bgGrad];
    [self addSubview:_inner];

    [self build];
    [self refresh];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(liveNote:) name:AKLiveNote object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(toastNote:) name:AKToastNote object:nil];
    return self;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _bgGrad.frame = _inner.bounds;
    CGFloat w = MIN(self.bounds.size.width - 40, 260);
    _toastLabel.frame = CGRectMake((self.bounds.size.width - w) / 2, self.bounds.size.height - 58, w, 34);
}

- (UIView *)card:(CGRect)f {
    UIView *v = [[UIView alloc] initWithFrame:f];
    v.backgroundColor = AKC(255, 255, 255, 0.045);
    v.layer.cornerRadius = 14;
    v.layer.borderWidth = 1;
    v.layer.borderColor = AKC(47, 107, 255, 0.35).CGColor;
    return v;
}

- (UIButton *)pillBtn:(NSString *)t frame:(CGRect)f bg:(UIColor *)bg action:(SEL)a tag:(NSInteger)tag font:(CGFloat)fs {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = f; b.tag = tag;
    b.layer.cornerRadius = 10;
    b.backgroundColor = bg;
    [b setTitle:t forState:UIControlStateNormal];
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:fs weight:UIFontWeightBold];
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)build {
    CGFloat W = self.bounds.size.width;
    CGFloat M = 14, CW = W - M * 2;

    // ── الهيدر (للسحب) ──
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 50)];
    head.backgroundColor = AKC(0, 0, 0, 0.55);
    [_inner addSubview:head];
    [head addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)]];
    UILabel *title = AKLabel(@"AFLATOON  ×  KURDI", 15, UIFontWeightHeavy, AK_TEXT, NSTextAlignmentCenter);
    title.frame = CGRectMake(44, 0, W - 88, 50);
    title.attributedText = [[NSAttributedString alloc] initWithString:title.text
        attributes:@{NSKernAttributeName:@2.2, NSForegroundColorAttributeName:AK_TEXT, NSFontAttributeName:title.font}];
    [head addSubview:title];
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(6, 5, 40, 40);
    [close setTitle:@"✕" forState:UIControlStateNormal];
    [close setTitleColor:AK_TEXT forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightMedium];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [head addSubview:close];
    UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0, 49, W, 1.5)];
    CAGradientLayer *lg = AKGrad(@[AK_ACCENT, AK_CYAN, AK_ACCENT], CGPointMake(0, 0.5), CGPointMake(1, 0.5));
    lg.frame = line.bounds; [line.layer addSublayer:lg];
    [head addSubview:line];

    // ── المحتوى (سكرول) ──
    _scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 51, W, self.bounds.size.height - 51)];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.showsVerticalScrollIndicator = NO;
    [_inner addSubview:_scroll];

    CGFloat y = 12;

    // لافتة الاسم
    UIView *banner = [[UIView alloc] initWithFrame:CGRectMake(M, y, CW, 66)];
    banner.layer.cornerRadius = 14; banner.layer.masksToBounds = YES;
    CAGradientLayer *bg = AKGrad(@[AKC(0,0,0,1), AKC(6,22,70,1)], CGPointMake(0, 0), CGPointMake(1, 1));
    bg.frame = banner.bounds; [banner.layer addSublayer:bg];
    UILabel *t1 = AKLabel(@"Number Sender", 21, UIFontWeightHeavy, UIColor.whiteColor, NSTextAlignmentCenter);
    t1.frame = CGRectMake(0, 10, CW, 28);
    UILabel *t2 = AKLabel(@"مرسل الأرقام التلقائي", 11.5, UIFontWeightMedium, AK_MUTED, NSTextAlignmentCenter);
    t2.frame = CGRectMake(0, 40, CW, 18);
    UIView *bl = [[UIView alloc] initWithFrame:CGRectMake(0, 63, CW, 3)];
    bl.backgroundColor = AK_ACCENT;
    [banner addSubview:t1]; [banner addSubview:t2]; [banner addSubview:bl];
    [_scroll addSubview:banner];
    y += 66 + 12;

    // بطاقة الحالة وعدد الخانات
    UIView *stat = [self card:CGRectMake(M, y, CW, 76)];
    _digitLabel = AKLabel(@"2", 36, UIFontWeightHeavy, AK_CYAN, NSTextAlignmentCenter);
    _digitLabel.frame = CGRectMake(CW / 2, 6, CW / 2, 44);
    UILabel *dcap = AKLabel(@"عدد الخانات", 12, UIFontWeightMedium, AK_MUTED, NSTextAlignmentCenter);
    dcap.frame = CGRectMake(CW / 2, 50, CW / 2, 18);
    _statusBadge = AKLabel(@"يعمل", 12.5, UIFontWeightBold, UIColor.whiteColor, NSTextAlignmentCenter);
    _statusBadge.frame = CGRectMake(CW / 4 - 52, 14, 104, 28);
    _statusBadge.layer.cornerRadius = 8; _statusBadge.layer.masksToBounds = YES;
    _statusBadge.adjustsFontSizeToFitWidth = YES;
    UILabel *scap = AKLabel(@"الحالة", 12, UIFontWeightMedium, AK_MUTED, NSTextAlignmentCenter);
    scap.frame = CGRectMake(0, 50, CW / 2, 18);
    UIView *sep = [[UIView alloc] initWithFrame:CGRectMake(CW / 2, 12, 1, 52)];
    sep.backgroundColor = AKC(47, 107, 255, 0.35);
    for (UIView *v in @[_digitLabel, dcap, _statusBadge, scap, sep]) [stat addSubview:v];
    [_scroll addSubview:stat];
    y += 76 + 14;

    // الخيارات الجاهزة (قائمة قابلة للتمرير: 17 خياراً)
    UILabel *pl = AKLabel(@"الخيارات الجاهزة", 14, UIFontWeightBold, AK_TEXT, NSTextAlignmentRight);
    pl.frame = CGRectMake(M, y, CW, 20);
    [_scroll addSubview:pl];
    y += 26;
    NSArray *presets = AKPresets();
    UIView *pcard = [self card:CGRectMake(M, y, CW, 4 * 38)];
    pcard.layer.masksToBounds = YES;
    _presetScroll = [[UIScrollView alloc] initWithFrame:pcard.bounds];
    _presetScroll.contentSize = CGSizeMake(CW, presets.count * 38);
    _presetScroll.showsVerticalScrollIndicator = YES;
    _presetScroll.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    [pcard addSubview:_presetScroll];
    _presetBtns = [NSMutableArray array];
    for (NSUInteger i = 0; i < presets.count; i++) {
        NSArray *p = presets[i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(0, i * 38, CW, 38);
        b.tag = [p[1] integerValue];
        UILabel *n = AKLabel(p[0], 14, UIFontWeightSemibold, AK_TEXT, NSTextAlignmentRight);
        n.frame = CGRectMake(CW / 2 - 10, 0, CW / 2 - 4, 38); n.userInteractionEnabled = NO;
        UILabel *c = AKLabel([NSString stringWithFormat:@"%@ خانة", p[1]], 13, UIFontWeightMedium, AK_MUTED, NSTextAlignmentLeft);
        c.frame = CGRectMake(14, 0, CW / 2 - 14, 38); c.userInteractionEnabled = NO;
        [b addSubview:n]; [b addSubview:c];
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_presetScroll addSubview:b]; [_presetBtns addObject:b];
    }
    [_scroll addSubview:pcard];
    y += 4 * 38 + 14;

    // عدد مخصص 1..100
    UILabel *cl = AKLabel(@"عدد مخصص", 14, UIFontWeightBold, AK_TEXT, NSTextAlignmentRight);
    cl.frame = CGRectMake(M, y, CW, 20);
    [_scroll addSubview:cl];
    y += 26;
    UIView *cust = [self card:CGRectMake(M, y, CW, 50)];
    UIColor *dark = AKC(255, 255, 255, 0.08);
    CGFloat bw = 46, gap = (CW - 16 - 4 * bw - 50) / 4;
    CGFloat x = 8;
    [cust addSubview:[self pillBtn:@"−10" frame:CGRectMake(x, 5, bw, 40) bg:dark action:@selector(stepTapped:) tag:-10 font:15]]; x += bw + gap;
    [cust addSubview:[self pillBtn:@"−"   frame:CGRectMake(x, 5, bw, 40) bg:dark action:@selector(stepTapped:) tag:-1  font:22]]; x += bw + gap;
    _customLabel = AKLabel(@"2", 22, UIFontWeightHeavy, AK_TEXT, NSTextAlignmentCenter);
    _customLabel.frame = CGRectMake(x, 0, 50, 50); [cust addSubview:_customLabel]; x += 50 + gap;
    [cust addSubview:[self pillBtn:@"+"   frame:CGRectMake(x, 5, bw, 40) bg:AK_ACCENT action:@selector(stepTapped:) tag:1  font:22]]; x += bw + gap;
    [cust addSubview:[self pillBtn:@"+10" frame:CGRectMake(x, 5, bw, 40) bg:AK_ACCENT action:@selector(stepTapped:) tag:10 font:15]];
    [_scroll addSubview:cust];
    y += 50 + 14;

    // المفاتيح
    _swSend   = [self toggleRow:@"تفعيل الإرسال التلقائي" sub:@"إدخال تلقائي عند اكتمال الأرقام" tag:1 y:&y M:M CW:CW];
    _swMouse  = [self toggleRow:@"ضغط عند الاكتمال" sub:@"إرسال الرقم ثم الضغط على زر الإرسال" tag:4 y:&y M:M CW:CW];
    _swSplit  = [self toggleRow:@"تفكيك الحروف" sub:@"حسين  ←  ح س ي ن" tag:2 y:&y M:M CW:CW];
    _swHaptic = [self toggleRow:@"اهتزاز عند الإرسال" sub:@"اهتزاز خفيف يؤكد الإرسال" tag:3 y:&y M:M CW:CW];

    // خانة التجربة: مرآة حيّة لخانة دردشة اللعبة + العدّاد + إرسال الآن + مسح
    UIView *prev = [self card:CGRectMake(M, y, CW, 150)];
    UILabel *pt = AKLabel(@"جرّب إدخال الأرقام هنا", 13, UIFontWeightBold, AK_TEXT, NSTextAlignmentRight);
    pt.frame = CGRectMake(12, 8, CW - 24, 20);
    _mirrorLabel = AKLabel(@"اكتب الأرقام في خانة دردشة اللعبة…", 14, UIFontWeightMedium, AK_MUTED, NSTextAlignmentLeft);
    _mirrorLabel.frame = CGRectMake(12, 32, CW - 24, 38);
    _mirrorLabel.backgroundColor = AKC(0, 0, 0, 0.45);
    _mirrorLabel.layer.cornerRadius = 10; _mirrorLabel.layer.masksToBounds = YES;
    _mirrorLabel.layer.borderWidth = 1; _mirrorLabel.layer.borderColor = AKC(47, 107, 255, 0.5).CGColor;
    _mirrorLabel.adjustsFontSizeToFitWidth = YES; _mirrorLabel.minimumScaleFactor = 0.6;
    _countLabel = AKLabel(@"العدد الحالي: 0", 12, UIFontWeightMedium, AK_MUTED, NSTextAlignmentCenter);
    _countLabel.frame = CGRectMake(12, 74, CW - 24, 18);
    CGFloat hw = (CW - 24 - 10) / 2;
    UIButton *sendNow = [self pillBtn:@"إرسال الآن" frame:CGRectMake(12 + hw + 10, 98, hw, 40) bg:AK_ACCENT action:@selector(sendNowTapped) tag:0 font:14];
    UIButton *clear   = [self pillBtn:@"مسح" frame:CGRectMake(12, 98, hw, 40) bg:AKC(255, 255, 255, 0.10) action:@selector(clearTapped) tag:0 font:14];
    for (UIView *v in @[pt, _mirrorLabel, _countLabel, sendNow, clear]) [prev addSubview:v];
    [_scroll addSubview:prev];
    y += 150 + 12;

    // الحقوق
    UILabel *c1 = AKLabel(AK_CREDIT_AR, 13, UIFontWeightHeavy, AK_CYAN, NSTextAlignmentCenter);
    c1.frame = CGRectMake(M, y + 4, CW, 20);
    c1.layer.shadowColor = AK_CYAN.CGColor; c1.layer.shadowRadius = 8;
    c1.layer.shadowOpacity = 0.9; c1.layer.shadowOffset = CGSizeZero;
    UILabel *c2 = AKLabel(AK_CREDIT_EN, 10.5, UIFontWeightMedium, AK_MUTED, NSTextAlignmentCenter);
    c2.frame = CGRectMake(M, y + 26, CW, 16);
    [_scroll addSubview:c1]; [_scroll addSubview:c2];
    y += 52;
    _scroll.contentSize = CGSizeMake(W, y + 70);   // مساحة إضافية لرسالة التنبيه

    // رسالة تنبيه عائمة (Toast)
    _toastLabel = AKLabel(@"", 12.5, UIFontWeightSemibold, UIColor.whiteColor, NSTextAlignmentCenter);
    _toastLabel.backgroundColor = AKC(0, 0, 0, 0.88);
    _toastLabel.layer.cornerRadius = 12; _toastLabel.layer.masksToBounds = YES;
    _toastLabel.layer.borderWidth = 1; _toastLabel.layer.borderColor = AK_ACCENT.CGColor;
    _toastLabel.alpha = 0; _toastLabel.numberOfLines = 2;
    [_inner addSubview:_toastLabel];
}

- (UISwitch *)toggleRow:(NSString *)t sub:(NSString *)s tag:(NSInteger)tag y:(CGFloat *)y M:(CGFloat)M CW:(CGFloat)CW {
    UIView *row = [self card:CGRectMake(M, *y, CW, 56)];
    UILabel *a = AKLabel(t, 14, UIFontWeightBold, AK_TEXT, NSTextAlignmentRight);
    a.frame = CGRectMake(70, 8, CW - 70 - 14, 22);
    UILabel *b = AKLabel(s, 11, UIFontWeightRegular, AK_MUTED, NSTextAlignmentRight);
    b.frame = CGRectMake(70, 31, CW - 70 - 14, 16);
    UISwitch *sw = [UISwitch new];
    sw.tag = tag;
    sw.onTintColor = AK_ACCENT;
    sw.frame = CGRectMake(14, 12.5, sw.frame.size.width, sw.frame.size.height);
    [sw addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
    [row addSubview:a]; [row addSubview:b]; [row addSubview:sw];
    [_scroll addSubview:row];
    *y += 56 + 10;
    return sw;
}

// ── الأحداث ──
- (void)presetTapped:(UIButton *)b { gDigits = b.tag; AKSave(); [self refresh]; }
- (void)stepTapped:(UIButton *)b {
    gDigits += b.tag;
    if (gDigits < 1) gDigits = 1;
    if (gDigits > AK_MAXDIGITS) gDigits = AK_MAXDIGITS;
    AKSave(); [self refresh];
}
- (void)switched:(UISwitch *)s {
    if (s.tag == 1) gSendOn = s.on;
    else if (s.tag == 2) gSplitOn = s.on;
    else if (s.tag == 3) gHaptic = s.on;
    else gMouse = s.on;
    AKSave(); [self refresh];
}
- (void)sendNowTapped { [NSNotificationCenter.defaultCenter postNotificationName:@"AKKSendNow" object:nil]; }
- (void)clearTapped   { [NSNotificationCenter.defaultCenter postNotificationName:@"AKKClear" object:nil]; }
- (void)closeTapped { self.hidden = YES; }
- (void)dragged:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    CGPoint c = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    CGRect b = self.superview.bounds;
    c.x = MAX(self.bounds.size.width / 2 - 40, MIN(b.size.width - self.bounds.size.width / 2 + 40, c.x));
    c.y = MAX(self.bounds.size.height / 2 - 20, MIN(b.size.height - 60, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:self.superview];
}

- (void)liveNote:(NSNotification *)n {
    NSString *d = n.userInfo[@"d"] ?: @"";
    NSInteger cnt = MIN((NSInteger)d.length, gDigits);
    // نفس صفحة Number Sender: تُعرض آخر N خانة فقط
    NSString *shown = d.length > (NSUInteger)gDigits ? [d substringFromIndex:d.length - gDigits] : d;
    if (shown.length) { _mirrorLabel.text = [@" " stringByAppendingString:shown]; _mirrorLabel.textColor = AK_TEXT; }
    else { _mirrorLabel.text = @" اكتب الأرقام في خانة دردشة اللعبة…"; _mirrorLabel.textColor = AK_MUTED; }
    _countLabel.text = [NSString stringWithFormat:@"العدد الحالي: %ld", (long)cnt];
}

- (void)toastNote:(NSNotification *)n {
    _toastLabel.text = n.userInfo[@"m"] ?: @"";
    [UIView animateWithDuration:0.15 animations:^{ self->_toastLabel.alpha = 1; }];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideToast) object:nil];
    [self performSelector:@selector(hideToast) withObject:nil afterDelay:1.7];
}
- (void)hideToast { [UIView animateWithDuration:0.3 animations:^{ self->_toastLabel.alpha = 0; }]; }

- (void)refresh {
    _digitLabel.text = [NSString stringWithFormat:@"%ld", (long)gDigits];
    _customLabel.text = _digitLabel.text;
    _statusBadge.text = gSendOn ? (gMouse ? @"يعمل مع النقر" : @"يعمل") : @"متوقف";
    _statusBadge.backgroundColor = gSendOn ? AK_GREEN : AKC(100, 116, 139, 1);
    UIButton *sel = nil;
    for (UIButton *b in _presetBtns) {
        BOOL on = (b.tag == gDigits);
        if (on) sel = b;
        b.backgroundColor = on ? AKC(47, 107, 255, 0.28) : UIColor.clearColor;
        b.layer.cornerRadius = 12;
        b.layer.borderWidth = on ? 1 : 0;
        b.layer.borderColor = AK_ACCENT.CGColor;
    }
    if (sel) [_presetScroll scrollRectToVisible:CGRectInset(sel.frame, 0, -38) animated:NO];
    _swSend.on = gSendOn; _swMouse.on = gMouse; _swSplit.on = gSplitOn; _swHaptic.on = gHaptic;
}
@end

// ───────────────────────── الفقاعة العائمة ─────────────────────────
@interface AKBubble : UIView
@property (nonatomic, weak) AKPanel *panel;
@end
@implementation AKBubble
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.layer.cornerRadius = f.size.width / 2;
    self.layer.borderWidth = 2;
    self.layer.borderColor = AK_ACCENT.CGColor;
    self.layer.shadowColor = AK_CYAN.CGColor;
    self.layer.shadowRadius = 12; self.layer.shadowOpacity = 0.9; self.layer.shadowOffset = CGSizeZero;
    CAGradientLayer *g = AKGrad(@[AK_BLACK, AK_NAVY1], CGPointMake(0, 0), CGPointMake(1, 1));
    g.frame = self.bounds; g.cornerRadius = f.size.width / 2;
    [self.layer addSublayer:g];
    UILabel *l = AKLabel(@"AK", 17, UIFontWeightHeavy, AK_CYAN, NSTextAlignmentCenter);
    l.frame = self.bounds;
    [self addSubview:l];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
    [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)]];
    return self;
}
- (void)tapped {
    self.panel.hidden = !self.panel.hidden;
    if (!self.panel.hidden) { [self.panel refresh]; [self.superview bringSubviewToFront:self.panel]; }
}
- (void)dragged:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    self.center = CGPointMake(self.center.x + t.x, self.center.y + t.y);
    [g setTranslation:CGPointZero inView:self.superview];
}
@end

// ───────────────────────── الـ VC ─────────────────────────
@interface AKRootVC : UIViewController
@end
@implementation AKRootVC
- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    v.backgroundColor = UIColor.clearColor;
    self.view = v;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CGRect b = UIScreen.mainScreen.bounds;
    CGFloat pw = MIN(310, b.size.width - 24);
    CGFloat ph = MIN(600, b.size.height - 110);
    AKPanel *panel = [[AKPanel alloc] initWithFrame:CGRectMake(12, 80, pw, ph)];
    panel.hidden = YES;
    [self.view addSubview:panel];
    AKBubble *bubble = [[AKBubble alloc] initWithFrame:CGRectMake(14, 110, 52, 52)];
    bubble.panel = panel;
    [self.view addSubview:bubble];
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
@end

static void AKShowUI(void) {
    if (gWindow) { gWindow.hidden = NO; return; }
    UIWindowScene *scene = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]] && s.activationState == UISceneActivationStateForegroundActive) {
            scene = (UIWindowScene *)s; break;
        }
    }
    gWindow = scene ? [[AKPassWindow alloc] initWithWindowScene:scene]
                    : [[AKPassWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    gWindow.windowLevel = UIWindowLevelAlert + 100;
    gWindow.backgroundColor = UIColor.clearColor;
    gWindow.rootViewController = [AKRootVC new];
    gWindow.hidden = NO;   // لا نجعلها key حتى لا تسرق الكيبورد من اللعبة
}

// ───────────────────────── المحرك: مراقبة حقول الكتابة ─────────────────────────
static void AKPost(NSString *name, NSDictionary *info) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:nil userInfo:info];
}
static void AKToast(NSString *m) { AKPost(AKToastNote, @{@"m": m ?: @""}); }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
#pragma clang diagnostic ignored "-Wundeclared-selector"

static UIButton *AKFindSendButton(UIView *root, int depth) {
    if (depth > 6) return nil;
    for (UIView *v in root.subviews) {
        if ([v isKindOfClass:[UIButton class]]) {
            UIButton *b = (UIButton *)v;
            NSString *t = [[NSString stringWithFormat:@"%@ %@ %@", [b titleForState:UIControlStateNormal] ?: @"",
                            b.accessibilityLabel ?: @"", b.accessibilityIdentifier ?: @""] lowercaseString];
            if (!b.hidden && b.enabled && ([t containsString:@"send"] || [t containsString:@"إرسال"] || [t containsString:@"ارسال"])) return b;
        }
        UIButton *r = AKFindSendButton(v, depth + 1);
        if (r) return r;
    }
    return nil;
}

static UIView *AKFindRoomInput(UIView *root, int depth) {   // YLRoomInputView داخل نافذة اللعبة
    if (depth > 40) return nil;
    if ([NSStringFromClass(root.class) containsString:@"YLRoomInputView"]) return root;
    for (UIView *v in root.subviews) {
        UIView *r = AKFindRoomInput(v, depth + 1);
        if (r) return r;
    }
    return nil;
}

@interface AKCore : NSObject
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL sending;
@property (nonatomic, weak) UIView *lastInput;
+ (instancetype)shared;
@end

@implementation AKCore
+ (instancetype)shared {
    static AKCore *c; static dispatch_once_t o;
    dispatch_once(&o, ^{ c = [AKCore new]; });
    return c;
}

- (BOOL)supported:(UIView *)v {
    if (![v isKindOfClass:[UITextField class]] && ![v isKindOfClass:[UITextView class]]) return NO;
    if (gWindow && v.window == gWindow) return NO;                    // حقول الأداة نفسها
    if ([(id<UITextInputTraits>)v respondsToSelector:@selector(isSecureTextEntry)] &&
        [(id<UITextInputTraits>)v isSecureTextEntry]) return NO;      // كلمات السر
    if (((id<UITextInput>)v).markedTextRange != nil) return NO;       // IME معلّق
    return YES;
}

- (void)began:(NSNotification *)n {
    UIView *v = n.object;
    if (![self supported:v]) return;
    self.lastInput = v;
    NSString *t = [(id)v text] ?: @"";
    objc_setAssociatedObject(v, &kPrevKey, t, OBJC_ASSOCIATION_COPY_NONATOMIC);
    AKPost(AKLiveNote, @{@"d": AKDigitsOf(t)});
}

- (void)changed:(NSNotification *)n {
    if (self.busy || self.sending) return;
    UIView *v = n.object;
    if (![self supported:v]) return;
    self.lastInput = v;

    NSString *cur  = [(id)v text] ?: @"";
    NSString *prev = objc_getAssociatedObject(v, &kPrevKey) ?: @"";
    NSString *out  = cur;

    if (gSplitOn) out = AKSplitDelta(prev, cur);     // تفكيك الحروف
    if (![out isEqualToString:cur]) {
        self.busy = YES;
        [(id)v setText:out];
        self.busy = NO;
    }
    objc_setAssociatedObject(v, &kPrevKey, out, OBJC_ASSOCIATION_COPY_NONATOMIC);

    // Number Sender: نفس منطق الصفحة الأصلية — كل الأرقام في الخانة، فإذا بلغت N تُرسل آخر N خانة
    NSString *digits = AKDigitsOf(out);
    BOOL grew = out.length > prev.length;
    if (gSendOn && grew && (NSInteger)digits.length >= gDigits) {
        NSString *value = [digits substringFromIndex:digits.length - gDigits];
        __weak UIView *wv = v;
        dispatch_async(dispatch_get_main_queue(), ^{ [self deliver:value to:wv]; });
        return;
    }
    AKPost(AKLiveNote, @{@"d": digits});
}

// يكتب الرقم في خانة اللعبة ثم يرسله (إدخال Enter أو ضغط زر الإرسال حسب مفتاح «ضغط عند الاكتمال»)
- (void)deliver:(NSString *)value to:(UIView *)v {
    if (!v || !value.length || self.sending) return;
    self.sending = YES;
    self.busy = YES;
    if ([v isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)v; tv.text = value;
        if ([tv.delegate respondsToSelector:@selector(textViewDidChange:)]) [tv.delegate textViewDidChange:tv];
    } else if ([v isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)v; tf.text = value;
        [tf sendActionsForControlEvents:UIControlEventEditingChanged];
    }
    self.busy = NO;
    objc_setAssociatedObject(v, &kPrevKey, value, OBJC_ASSOCIATION_COPY_NONATOMIC);

    if (gHaptic) {
        UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [g impactOccurred];
    }
    [self pressSendFrom:v click:gMouse];
    AKPost(AKLiveNote, @{@"d": @""});
    AKToast(gMouse ? @"تم الإرسال وتنفيذ نقرة على زر الإرسال" : @"تم الإرسال");

    // إعادة مزامنة النص السابق بعد أن يفرّغ التطبيق الحقل
    __weak UIView *wv = v;
    void (^resync)(void) = ^{
        UIView *s = wv; if (!s) return;
        objc_setAssociatedObject(s, &kPrevKey, [(id)s text] ?: @"", OBJC_ASSOCIATION_COPY_NONATOMIC);
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), resync);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), resync);
    dispatch_async(dispatch_get_main_queue(), ^{ self.sending = NO; });
}

- (BOOL)pressReturn:(UIView *)input {   // يحاكي Return/Enter؛ يرجع YES إن وُجد مستقبِل
    if ([input isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)input;
        if ([tf.delegate respondsToSelector:@selector(textFieldShouldReturn:)]) { [tf.delegate textFieldShouldReturn:tf]; return YES; }
        [tf sendActionsForControlEvents:UIControlEventEditingDidEndOnExit];
        return YES;
    }
    if ([input isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)input;
        if ([tv.delegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementText:)]) {
            [tv.delegate textView:tv shouldChangeTextInRange:NSMakeRange(tv.text.length, 0) replacementText:@"\n"];
            return YES;
        }
    }
    return NO;
}

- (void)pressSendFrom:(UIView *)input click:(BOOL)click {
    if (!click && [self pressReturn:input]) return;                 // وضع Enter
    SEL clicked = NSSelectorFromString(@"sendButtonClicked:"), sendBtn = NSSelectorFromString(@"sendButton");
    for (UIView *a = input; a; a = a.superview) {                   // دردشة الغرف: YLRoomInputView
        if ([NSStringFromClass(a.class) containsString:@"YLRoomInputView"] && [a respondsToSelector:clicked]) {
            id btn = [a respondsToSelector:sendBtn] ? [a performSelector:sendBtn] : nil;
            [a performSelector:clicked withObject:btn];
            return;
        }
    }
    UIView *scope = input.superview;                                // دردشة أخرى: زر إرسال قريب من الخانة
    for (int i = 0; i < 4 && scope; i++, scope = scope.superview) {
        UIButton *b = AKFindSendButton(scope, 0);
        if (b) { [b sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    }
    [self pressReturn:input];                                       // وإلا Return
}

- (UIView *)findGameInput {
    SEL tvSel = NSSelectorFromString(@"inputTV");
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w == gWindow) continue;
            UIView *iv = AKFindRoomInput(w, 0);
            if (iv && [iv respondsToSelector:tvSel]) {
                id tv = [iv performSelector:tvSel];
                if ([tv isKindOfClass:[UIView class]]) return tv;
            }
        }
    }
    return nil;
}

// زر «إرسال الآن»: يرسل كل الأرقام الموجودة حالياً في خانة اللعبة
- (void)sendNow {
    UIView *v = self.lastInput;
    if (!v || !v.window) v = [self findGameInput];
    if (!v) { AKToast(@"لم أجد خانة دردشة اللعبة — افتح الدردشة أولاً"); return; }
    NSString *digits = AKDigitsOf([(id)v text] ?: @"");
    if (!digits.length) { AKToast(@"لا توجد أرقام لإرسالها"); return; }
    [self deliver:digits to:v];
}

// زر «مسح»: يفرّغ خانة اللعبة والعدّاد
- (void)clearAll {
    UIView *v = self.lastInput;
    if (!v || !v.window) v = [self findGameInput];
    if (v) {
        self.busy = YES;
        [(id)v setText:@""];
        self.busy = NO;
        objc_setAssociatedObject(v, &kPrevKey, @"", OBJC_ASSOCIATION_COPY_NONATOMIC);
    }
    AKPost(AKLiveNote, @{@"d": @""});
}
@end
#pragma clang diagnostic pop

// ───────────────────────── نقطة الدخول ─────────────────────────
__attribute__((constructor))
static void AKInit(void) {
    AKLoad();
    dispatch_async(dispatch_get_main_queue(), ^{
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        AKCore *c = [AKCore shared];
        [nc addObserver:c selector:@selector(changed:) name:UITextFieldTextDidChangeNotification object:nil];
        [nc addObserver:c selector:@selector(changed:) name:UITextViewTextDidChangeNotification object:nil];
        [nc addObserver:c selector:@selector(began:)   name:UITextFieldTextDidBeginEditingNotification object:nil];
        [nc addObserver:c selector:@selector(began:)   name:UITextViewTextDidBeginEditingNotification object:nil];
        [nc addObserver:c selector:@selector(sendNow)  name:@"AKKSendNow" object:nil];
        [nc addObserver:c selector:@selector(clearAll) name:@"AKKClear" object:nil];
        [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *n) { AKShowUI(); }];
        if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) AKShowUI();
    });
}
