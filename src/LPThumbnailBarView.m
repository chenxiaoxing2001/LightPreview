#import "LPThumbnailBarView.h"
#import "LPImageLoader.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat LPThumbItemSize = 44.0;
static const CGFloat LPThumbItemSpacing = 6.0;
static const CGFloat LPThumbBarPaddingH = 10.0;
static const CGFloat LPThumbBarPaddingV = 7.0;

@interface LPThumbButton : NSButton
@property (nonatomic, assign) NSInteger itemIndex;
@property (nonatomic, copy) NSString *representedKey;
@end

@implementation LPThumbButton
@end

@interface LPThumbnailBarView ()
@property (nonatomic, strong) LPImageLoader *loader;
@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) NSView *documentView;
@property (nonatomic, copy) NSArray<NSURL *> *files;
@property (nonatomic, strong) NSMutableArray<LPThumbButton *> *buttons;
@property (nonatomic, assign) NSInteger selectedIndex;
@end

@implementation LPThumbnailBarView

- (CGFloat)preferredWidth {
    return self.files.count > 0 ? NSWidth(self.documentView.frame) + LPThumbBarPaddingH * 2.0 : 0.0;
}

- (instancetype)initWithFrame:(NSRect)frameRect loader:(LPImageLoader *)loader {
    if ((self = [super initWithFrame:frameRect])) {
        _loader = loader;
        _buttons = [NSMutableArray array];
        _selectedIndex = -1;

        self.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        self.state = NSVisualEffectStateActive;
        self.wantsLayer = YES;
        self.layer.cornerRadius = 16.0;
        self.layer.borderWidth = 0.75;
        self.layer.masksToBounds = YES;

        _scrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        _scrollView.drawsBackground = NO;
        _scrollView.borderType = NSNoBorder;
        _scrollView.hasHorizontalScroller = NO;
        _scrollView.hasVerticalScroller = NO;
        _scrollView.horizontalScrollElasticity = NSScrollElasticityAllowed;
        _scrollView.verticalScrollElasticity = NSScrollElasticityNone;
        _scrollView.translatesAutoresizingMaskIntoConstraints = NO;

        _documentView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 100, LPThumbItemSize)];
        _scrollView.documentView = _documentView;
        [self addSubview:_scrollView];

        [NSLayoutConstraint activateConstraints:@[
            [_scrollView.topAnchor constraintEqualToAnchor:self.topAnchor constant:LPThumbBarPaddingV],
            [_scrollView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-LPThumbBarPaddingV],
            [_scrollView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:LPThumbBarPaddingH],
            [_scrollView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-LPThumbBarPaddingH],
        ]];

        [self updateAppearance];
    }
    return self;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateAppearance];
    [self refreshSelectionBorders];
}

- (void)updateAppearance {
    NSAppearanceName name = [self.effectiveAppearance bestMatchFromAppearancesWithNames:
                             @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    BOOL dark = [name isEqualToString:NSAppearanceNameDarkAqua];

    if (dark) {
        self.material = NSVisualEffectMaterialHUDWindow;
        self.layer.backgroundColor = [NSColor colorWithWhite:0.08 alpha:0.60].CGColor;
        self.layer.borderColor = [NSColor colorWithWhite:1.0 alpha:0.16].CGColor;
    } else {
        self.material = NSVisualEffectMaterialPopover;
        self.layer.backgroundColor = [NSColor colorWithWhite:1.0 alpha:0.64].CGColor;
        self.layer.borderColor = [NSColor colorWithWhite:0.0 alpha:0.10].CGColor;
    }
}

- (void)updateWithFiles:(NSArray<NSURL *> *)files selectedIndex:(NSInteger)selectedIndex {
    BOOL sameList = (self.files.count == files.count);
    if (sameList) {
        for (NSUInteger i = 0; i < files.count; i++) {
            if (![self.files[i].path isEqualToString:files[i].path]) {
                sameList = NO;
                break;
            }
        }
    }

    if (sameList) {
        [self setSelectedIndex:selectedIndex animated:YES];
        return;
    }

    self.files = [files copy] ?: @[];
    for (NSView *sub in self.buttons) {
        [sub removeFromSuperview];
    }
    [self.buttons removeAllObjects];

    CGFloat count = (CGFloat)self.files.count;
    CGFloat totalWidth = count > 0 ? (count * LPThumbItemSize + MAX(count - 1, 0) * LPThumbItemSpacing) : 0;
    self.documentView.frame = NSMakeRect(0, 0, totalWidth, LPThumbItemSize);

    for (NSUInteger i = 0; i < self.files.count; i++) {
        NSURL *url = self.files[i];
        CGFloat x = i * (LPThumbItemSize + LPThumbItemSpacing);
        LPThumbButton *btn = [[LPThumbButton alloc] initWithFrame:NSMakeRect(x, 0, LPThumbItemSize, LPThumbItemSize)];
        btn.itemIndex = (NSInteger)i;
        btn.representedKey = [LPImageLoader cacheKeyForURL:url];
        btn.bordered = NO;
        btn.imagePosition = NSImageOnly;
        btn.imageScaling = NSImageScaleProportionallyUpOrDown;
        btn.title = @"";
        btn.toolTip = url.lastPathComponent ?: @"";
        btn.wantsLayer = YES;
        btn.layer.cornerRadius = 7.0;
        btn.layer.masksToBounds = YES;
        btn.layer.borderWidth = 0.0;
        btn.layer.backgroundColor = [NSColor colorWithWhite:0.5 alpha:0.12].CGColor;
        btn.target = self;
        btn.action = @selector(thumbClicked:);

        [self.documentView addSubview:btn];
        [self.buttons addObject:btn];

        __weak typeof(btn) weakBtn = btn;
        NSString *expectedKey = btn.representedKey;
        [self.loader loadThumbnailForURL:url maxPixelSize:LPThumbItemSize * 2.5 completion:^(CGImageRef _Nullable image) {
            if (image == NULL) { return; }
            LPThumbButton *strongBtn = weakBtn;
            if (strongBtn != nil && [strongBtn.representedKey isEqualToString:expectedKey]) {
                NSImage *nsImg = [[NSImage alloc] initWithCGImage:image
                                                             size:NSMakeSize(CGImageGetWidth(image), CGImageGetHeight(image))];
                strongBtn.image = nsImg;
            }
            CGImageRelease(image);
        }];
    }

    _selectedIndex = -1;
    [self setSelectedIndex:selectedIndex animated:NO];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated {
    _selectedIndex = selectedIndex;
    [self refreshSelectionBorders];
    [self scrollToSelectedAnimated:animated];
}

- (void)refreshSelectionBorders {
    NSColor *accent = [NSColor controlAccentColor];
    for (LPThumbButton *btn in self.buttons) {
        BOOL active = (btn.itemIndex == self.selectedIndex);
        btn.layer.borderWidth = active ? 2.0 : 0.0;
        btn.layer.borderColor = active ? accent.CGColor : NULL;
        btn.alphaValue = active ? 1.0 : 0.72;
    }
}

- (void)scrollToSelectedAnimated:(BOOL)animated {
    if (self.selectedIndex < 0 || self.selectedIndex >= (NSInteger)self.buttons.count) { return; }
    LPThumbButton *btn = self.buttons[(NSUInteger)self.selectedIndex];
    NSRect visible = self.scrollView.contentView.bounds;
    CGFloat targetX = NSMidX(btn.frame) - NSWidth(visible) / 2.0;
    CGFloat maxX = MAX(NSWidth(self.documentView.bounds) - NSWidth(visible), 0);
    targetX = MAX(0, MIN(targetX, maxX));

    if (animated) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.2;
            context.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [self.scrollView.contentView.animator setBoundsOrigin:NSMakePoint(targetX, 0)];
        } completionHandler:nil];
    } else {
        [self.scrollView.contentView scrollToPoint:NSMakePoint(targetX, 0)];
        [self.scrollView reflectScrolledClipView:self.scrollView.contentView];
    }
}

- (void)thumbClicked:(LPThumbButton *)sender {
    if (self.onSelectIndex) {
        self.onSelectIndex(sender.itemIndex);
    }
}

@end
