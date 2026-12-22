#import "LPImageCanvasView.h"
#import "LPImageLoader.h"
#import "LPImageSet.h"
#import "LPZoom.h"

#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>

static NSString *const LPInvertSwipeKey = @"LightPreviewInvertSwipe";

/// 图片与窗口边缘之间留一点呼吸空间。
static const CGFloat LPContentPadding = 18.0;

typedef NS_ENUM(NSInteger, LPDirection) {
    LPDirectionNone = 0,
    LPDirectionForward = 1,
    LPDirectionBackward = -1
};

@interface LPImageCanvasView () {
    LPImageLoader *_loader;
    LPImageAsset *_currentAsset;
    NSURL *_currentURL;
    CGSize _imageSize;          // 原始像素尺寸
    NSInteger _rotationSteps;   // 0=0°, 1=90° CW, 2=180°, 3=270° CW
    BOOL _hasImage;
    BOOL _isFit;
    CGFloat _scale;
    CGFloat _fitScale;
    CGPoint _origin;            // 旋转后视觉边界框的左下角（相对画布，且加上 _bottomInset）

    CALayer *_activeLayer;
    NSMutableArray<CALayer *> *_retiringLayers;
    NSUInteger _loadToken;
    LPDirection _pendingDirection;

    // 精致空状态
    NSView *_placeholderView;
    NSTextField *_placeholderHint;
    NSButton *_placeholderOpenButton;
    BOOL _showsMessage;
    CATextLayer *_messageLayer;

    CGSize _gestureAccum;
    BOOL _gestureSwitched;
    CFTimeInterval _lastSwitchTime;

    NSPoint _lastDragPoint;
    BOOL _isDraggingImage;
}
@end

@implementation LPImageCanvasView

#pragma mark - 初始化

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        [self commonInit];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) {
        [self commonInit];
    }
    return self;
}

- (void)commonInit {
    _loader = [[LPImageLoader alloc] init];
    _retiringLayers = [NSMutableArray array];
    _scale = 1.0;
    _fitScale = 1.0;
    _drawsOpaqueBackground = YES;
    _bottomInset = 0.0;
    _rotationSteps = 0;

    self.wantsLayer = YES;
    self.layer.masksToBounds = YES;

    [self setupMessageLayer];
    [self setupPlaceholderView];
    [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    [self updateBackground];
}

- (LPImageLoader *)loader {
    return _loader;
}

- (BOOL)isFlipped { return NO; }
- (BOOL)acceptsFirstResponder { return YES; }

/// 修复：玻璃模式下背景透明，不能硬编码返回 YES。
- (BOOL)isOpaque { return _drawsOpaqueBackground; }

- (void)setupMessageLayer {
    _messageLayer = [CATextLayer layer];
    _messageLayer.alignmentMode = kCAAlignmentCenter;
    _messageLayer.wrapped = YES;
    _messageLayer.hidden = YES;
    _messageLayer.contentsScale = 2.0;

    NSFont *font = [NSFont systemFontOfSize:14];
    CTFontRef ctFont = CTFontCreateWithName((__bridge CFStringRef)font.fontName, font.pointSize, NULL);
    _messageLayer.font = ctFont;
    _messageLayer.fontSize = font.pointSize;
    CFRelease(ctFont);

    [self.layer addSublayer:_messageLayer];
}

- (void)setupPlaceholderView {
    _placeholderView = [[NSView alloc] initWithFrame:NSZeroRect];
    _placeholderView.wantsLayer = YES;
    _placeholderView.layer.cornerRadius = 20.0;
    _placeholderView.layer.borderWidth = 0.75;
    _placeholderView.hidden = YES;
    _placeholderView.translatesAutoresizingMaskIntoConstraints = NO;

    NSImageView *iconView = [[NSImageView alloc] initWithFrame:NSZeroRect];
    NSImage *symbol = [NSImage imageWithSystemSymbolName:@"photo.on.rectangle.angled" accessibilityDescription:nil];
    if (@available(macOS 12.0, *)) {
        NSImageSymbolConfiguration *cfg = [NSImageSymbolConfiguration configurationWithPointSize:40 weight:NSFontWeightLight];
        symbol = [symbol imageWithSymbolConfiguration:cfg];
    }
    iconView.image = symbol;
    iconView.contentTintColor = [NSColor secondaryLabelColor];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;

    _placeholderHint = [[NSTextField alloc] initWithFrame:NSZeroRect];
    _placeholderHint.stringValue = @"把图片或文件夹拖到这里\n← → / 双指左右滑动切换";
    _placeholderHint.alignment = NSTextAlignmentCenter;
    _placeholderHint.font = [NSFont systemFontOfSize:13.5 weight:NSFontWeightRegular];
    _placeholderHint.textColor = [NSColor secondaryLabelColor];
    _placeholderHint.bezeled = NO;
    _placeholderHint.drawsBackground = NO;
    _placeholderHint.editable = NO;
    _placeholderHint.selectable = NO;
    _placeholderHint.usesSingleLineMode = NO;
    _placeholderHint.translatesAutoresizingMaskIntoConstraints = NO;

    _placeholderOpenButton = [NSButton buttonWithTitle:@"打开图片或文件夹…"
                                                target:self
                                                action:@selector(placeholderOpenClicked:)];
    _placeholderOpenButton.bezelStyle = NSBezelStyleRounded;
    _placeholderOpenButton.controlSize = NSControlSizeLarge;
    _placeholderOpenButton.translatesAutoresizingMaskIntoConstraints = NO;

    NSStackView *stack = [NSStackView stackViewWithViews:@[iconView, _placeholderHint, _placeholderOpenButton]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeCenterX;
    stack.spacing = 14.0;
    stack.edgeInsets = NSEdgeInsetsMake(28.0, 36.0, 26.0, 36.0);
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [_placeholderView addSubview:stack];

    [self addSubview:_placeholderView];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:_placeholderView.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:_placeholderView.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:_placeholderView.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:_placeholderView.trailingAnchor],
        [_placeholderView.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [_placeholderView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-10.0],
        [_placeholderView.widthAnchor constraintGreaterThanOrEqualToConstant:300.0],
    ]];
}

- (void)placeholderOpenClicked:(id)sender {
    [self.delegate canvasRequestOpenPanel:self];
}

- (void)setDrawsOpaqueBackground:(BOOL)drawsOpaqueBackground {
    if (_drawsOpaqueBackground == drawsOpaqueBackground) { return; }
    _drawsOpaqueBackground = drawsOpaqueBackground;
    [self updateBackground];
    [self setNeedsDisplay:YES];
}

- (void)setBottomInset:(CGFloat)bottomInset {
    if (fabs(_bottomInset - bottomInset) < 0.5) { return; }
    _bottomInset = bottomInset;
    [self layoutImage];
}

- (void)updateBackground {
    BOOL opaque = _drawsOpaqueBackground;
    NSAppearanceName name = [self.effectiveAppearance bestMatchFromAppearancesWithNames:
                             @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    BOOL dark = [name isEqualToString:NSAppearanceNameDarkAqua];

    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        self.layer.backgroundColor = opaque ? [NSColor windowBackgroundColor].CGColor : NULL;
        self->_messageLayer.foregroundColor = [NSColor secondaryLabelColor].CGColor;
        self->_placeholderView.layer.backgroundColor = (dark ? [NSColor colorWithWhite:1.0 alpha:0.06]
                                                             : [NSColor colorWithWhite:1.0 alpha:0.42]).CGColor;
        self->_placeholderView.layer.borderColor = (dark ? [NSColor colorWithWhite:1.0 alpha:0.12]
                                                         : [NSColor colorWithWhite:0.0 alpha:0.08]).CGColor;
        [CATransaction commit];
    }];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateBackground];
    [self refreshShadow];
}

#pragma mark - 展示

- (void)showURL:(NSURL *)url direction:(NSInteger)direction {
    _currentURL = url;
    _loadToken += 1;
    NSUInteger token = _loadToken;
    _pendingDirection = (direction > 0) ? LPDirectionForward : ((direction < 0) ? LPDirectionBackward : LPDirectionNone);
    BOOL animated = (direction != 0) && (_activeLayer != nil);

    _showsMessage = NO;
    _messageLayer.hidden = YES;
    _placeholderView.hidden = YES;

    LPImageAsset *cached = [_loader cachedAssetForURL:url];
    if (cached != nil) {
        [self presentAsset:cached animated:animated];
        [self prefetchNeighbors];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [_loader loadAssetForURL:url completion:^(LPImageAsset * _Nullable asset) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_loadToken != token) { return; }
        if (asset) {
            [strongSelf presentAsset:asset animated:animated];
            [strongSelf prefetchNeighbors];
        } else {
            [strongSelf presentFailure:url];
        }
    }];
}

- (void)prefetchNeighbors {
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    if (!self.neighborProvider) { return; }
    NSURL *next = self.neighborProvider(1);
    NSURL *previous = self.neighborProvider(-1);
    if (next) { [urls addObject:next]; }
    if (previous) { [urls addObject:previous]; }
    if (urls.count > 0) { [_loader prefetchURLs:urls]; }
}

- (CGSize)effectiveImageSize {
    if (_rotationSteps % 2 == 1) {
        return CGSizeMake(_imageSize.height, _imageSize.width);
    }
    return _imageSize;
}

- (void)presentAsset:(LPImageAsset *)asset animated:(BOOL)animated {
    _showsMessage = NO;
    _messageLayer.hidden = YES;
    _placeholderView.hidden = YES;

    _currentAsset = asset;
    _rotationSteps = 0;
    _hasImage = YES;
    _imageSize = CGSizeMake(CGImageGetWidth(asset.image), CGImageGetHeight(asset.image));
    _isFit = YES;

    CGSize eff = [self effectiveImageSize];
    _scale = LPFitScale(eff, [self paddedViewSize]);
    CGPoint centered = LPCenteredOrigin(eff, [self imageAreaSize], _scale);
    _origin = CGPointMake(centered.x, centered.y + _bottomInset);

    CALayer *newLayer = [CALayer layer];
    // 使用中心锚点，方便无损旋转 90°/180°/270°
    newLayer.anchorPoint = CGPointMake(0.5, 0.5);
    newLayer.contents = (__bridge id)asset.image;
    newLayer.contentsGravity = kCAGravityResize;
    newLayer.minificationFilter = kCAFilterTrilinear;
    newLayer.magnificationFilter = kCAFilterLinear;
    newLayer.contentsScale = self.window.backingScaleFactor > 0 ? self.window.backingScaleFactor : 2.0;

    if ([self imageHasAlpha:asset.image]) {
        [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
            newLayer.backgroundColor = [NSColor whiteColor].CGColor;
        }];
    }
    newLayer.shadowColor = [NSColor blackColor].CGColor;
    newLayer.shadowOpacity = 0.20f;
    newLayer.shadowRadius = 20.0;
    newLayer.shadowOffset = CGSizeMake(0, -1);

    [self applyGeometryToLayer:newLayer];

    // 动图（GIF / WebP / APNG）播放
    if (asset.isAnimated && asset.frames.count > 1 && asset.totalDuration > 0) {
        CAKeyframeAnimation *anim = [CAKeyframeAnimation animationWithKeyPath:@"contents"];
        anim.values = asset.frames;
        anim.calculationMode = kCAAnimationDiscrete;
        anim.duration = asset.totalDuration;
        anim.repeatCount = HUGE_VALF;
        anim.removedOnCompletion = NO;

        NSMutableArray<NSNumber *> *keyTimes = [NSMutableArray arrayWithCapacity:asset.frameDurations.count];
        NSTimeInterval elapsed = 0.0;
        for (NSNumber *d in asset.frameDurations) {
            [keyTimes addObject:@(elapsed / asset.totalDuration)];
            elapsed += d.doubleValue;
        }
        anim.keyTimes = keyTimes;
        [newLayer addAnimation:anim forKey:@"lp-animated-contents"];
    }

    [self.layer addSublayer:newLayer];

    for (CALayer *old in _retiringLayers) {
        [old removeAllAnimations];
        [old removeFromSuperlayer];
    }
    [_retiringLayers removeAllObjects];

    if (animated && _activeLayer != nil) {
        [_retiringLayers addObject:_activeLayer];
    } else if (_activeLayer != nil) {
        [_activeLayer removeAllAnimations];
        [_activeLayer removeFromSuperlayer];
    }
    _activeLayer = newLayer;

    if (animated && _retiringLayers.count > 0) {
        [self runSlideFromLayer:_retiringLayers.firstObject toLayer:newLayer direction:_pendingDirection];
    }

    [self.delegate canvas:self didShowURL:_currentURL];
    [self.delegate canvasDidChangeZoom:self];
}

- (void)showPlaceholderWithHint:(NSString *)hint {
    _currentURL = nil;
    _currentAsset = nil;
    _loadToken += 1;
    _hasImage = NO;
    _imageSize = CGSizeZero;
    _rotationSteps = 0;

    [_activeLayer removeAllAnimations];
    [_activeLayer removeFromSuperlayer];
    _activeLayer = nil;

    _showsMessage = NO;
    _messageLayer.hidden = YES;
    _placeholderHint.stringValue = hint ?: @"把图片或文件夹拖到这里\n← → 或双指左右滑动切换";
    _placeholderView.hidden = NO;
    [self.delegate canvas:self didShowURL:nil];
}

- (void)presentFailure:(NSURL *)url {
    _showsMessage = YES;
    _placeholderView.hidden = YES;
    _messageLayer.hidden = NO;
    _messageLayer.string = [NSString stringWithFormat:@"无法显示这张图片\n%@", url.lastPathComponent];
    [self layoutMessageLayer];

    _hasImage = NO;
    _currentAsset = nil;
    _imageSize = CGSizeZero;
    _rotationSteps = 0;
    [_activeLayer removeAllAnimations];
    [_activeLayer removeFromSuperlayer];
    _activeLayer = nil;
    [self.delegate canvas:self didShowURL:url];
}

#pragma mark - 过渡动画

- (void)runSlideFromLayer:(CALayer *)retiring toLayer:(CALayer *)incoming direction:(LPDirection)direction {
    CGFloat travel = MAX(self.bounds.size.width, 160.0);
    CGFloat sign = (direction == LPDirectionBackward) ? -1.0 : 1.0;

    // 连按方向键或连续滑动时，上一张可能还没滑完。先记下它此刻实际显示的位置和透明度，
    // 再从当前状态衔接退场，避免跳到终点或闪回全不透明。
    CALayer *retiringPresentation = retiring.presentationLayer;
    CGPoint retiringStart = retiringPresentation ? retiringPresentation.position : retiring.position;
    CGFloat retiringOpacity = retiringPresentation ? retiringPresentation.opacity : retiring.opacity;
    [retiring removeAllAnimations];
    CGPoint incomingEnd = incoming.position;

    [CATransaction begin];
    [CATransaction setCompletionBlock:^{
        [retiring removeAllAnimations];
        [retiring removeFromSuperlayer];
        [self->_retiringLayers removeObjectIdenticalTo:retiring];
    }];

    incoming.position = incomingEnd;
    CABasicAnimation *moveIn = [CABasicAnimation animationWithKeyPath:@"position"];
    moveIn.fromValue = [NSValue valueWithPoint:NSMakePoint(incomingEnd.x + sign * travel, incomingEnd.y)];
    moveIn.toValue = [NSValue valueWithPoint:NSMakePoint(incomingEnd.x, incomingEnd.y)];
    // 比按键节流间隔 0.22s 略短，让连续翻页的每次过渡都有机会完整播完。
    moveIn.duration = 0.20;
    moveIn.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.22 :0.8 :0.3 :1.0];
    [incoming addAnimation:moveIn forKey:@"slide-in"];

    CABasicAnimation *fadeIn = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fadeIn.fromValue = @0.0;
    fadeIn.toValue = @1.0;
    fadeIn.duration = 0.18;
    fadeIn.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [incoming addAnimation:fadeIn forKey:@"fade-in"];

    CGPoint retiringEnd = CGPointMake(retiringStart.x - sign * travel * 0.55, retiringStart.y);
    retiring.position = retiringEnd;
    // 动画结束后图层还要留到退场事务完成。把模型透明度也设为 0，避免淡出动画先结束时
    // 图层按模型值闪回完全不透明，留下一下边缘闪白。
    retiring.opacity = 0.0f;
    CABasicAnimation *moveOut = [CABasicAnimation animationWithKeyPath:@"position"];
    moveOut.fromValue = [NSValue valueWithPoint:NSMakePoint(retiringStart.x, retiringStart.y)];
    moveOut.toValue = [NSValue valueWithPoint:NSMakePoint(retiringEnd.x, retiringEnd.y)];
    moveOut.duration = 0.20;
    moveOut.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.4 :0.0 :0.7 :0.2];
    [retiring addAnimation:moveOut forKey:@"slide-out"];

    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @(retiringOpacity);
    fade.toValue = @0.0;
    fade.duration = moveOut.duration;
    [retiring addAnimation:fade forKey:@"fade-out"];

    [CATransaction commit];
}

#pragma mark - 布局

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutImage];
}

- (void)layout {
    [super layout];
    [self layoutImage];
    [self layoutMessageLayer];
}

- (CGFloat)topInset {
    if (self.window == nil) { return 0; }
    NSRect layout = [self.window contentLayoutRect];
    NSRect inView = [self convertRect:layout fromView:nil];
    CGFloat inset = NSHeight(self.bounds) - NSMaxY(inView);
    if (inset < 0.0 || inset > 240.0) { return 0; }
    return inset;
}

- (CGSize)imageAreaSize {
    return CGSizeMake(MAX(NSWidth(self.bounds), 1.0),
                      MAX(NSHeight(self.bounds) - [self topInset] - _bottomInset, 1.0));
}

- (CGSize)paddedViewSize {
    CGSize area = [self imageAreaSize];
    return CGSizeMake(MAX(area.width - LPContentPadding * 2, 1.0),
                      MAX(area.height - LPContentPadding * 2, 1.0));
}

- (void)layoutImage {
    if (_imageSize.width <= 0 || _imageSize.height <= 0) { return; }

    CGSize eff = [self effectiveImageSize];
    _fitScale = LPFitScale(eff, [self paddedViewSize]);
    if (_isFit) {
        _scale = _fitScale;
        CGPoint c = LPCenteredOrigin(eff, [self imageAreaSize], _scale);
        _origin = CGPointMake(c.x, c.y + _bottomInset);
    } else {
        CGPoint rel = CGPointMake(_origin.x, _origin.y - _bottomInset);
        rel = LPClampedOrigin(rel, eff, [self imageAreaSize], _scale);
        _origin = CGPointMake(rel.x, rel.y + _bottomInset);
    }
    [self applyFrameToActiveLayer];
    [self.delegate canvasDidChangeZoom:self];
}

- (void)applyGeometryToLayer:(CALayer *)layer {
    CGSize eff = [self effectiveImageSize];
    CGFloat rawW = _imageSize.width * _scale;
    CGFloat rawH = _imageSize.height * _scale;
    CGFloat effW = eff.width * _scale;
    CGFloat effH = eff.height * _scale;

    layer.bounds = CGRectMake(0, 0, rawW, rawH);
    layer.position = CGPointMake(_origin.x + effW / 2.0, _origin.y + effH / 2.0);
    // 顺时针旋转：Quartz 非翻转坐标系里负角度为顺时针
    CGFloat radians = -(_rotationSteps * (M_PI / 2.0));
    layer.transform = CATransform3DMakeRotation(radians, 0.0, 0.0, 1.0);

    CGPathRef path = CGPathCreateWithRect(layer.bounds, NULL);
    layer.shadowPath = path;
    CGPathRelease(path);
}

- (void)applyFrameToActiveLayer {
    CALayer *layer = _activeLayer;
    if (layer == nil) { return; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self applyGeometryToLayer:layer];
    [CATransaction commit];
}

- (void)layoutMessageLayer {
    if (!_showsMessage) { return; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _messageLayer.frame = CGRectMake(NSMidX(self.bounds) - 220, NSMidY(self.bounds) - 30, 440, 60);
    [CATransaction commit];
}

- (void)refreshShadow {
    [self applyFrameToActiveLayer];
}

#pragma mark - 缩放与旋转

- (BOOL)hasImage { return _hasImage; }
- (nullable CGImageRef)currentImage { return _currentAsset ? _currentAsset.image : NULL; }
- (nullable NSDictionary<NSString *, id> *)currentMetadata { return _currentAsset.metadata; }
- (BOOL)isFit { return _isFit; }
- (NSURL *)currentURL { return _currentURL; }
- (BOOL)swipeInverted { return [[NSUserDefaults standardUserDefaults] boolForKey:LPInvertSwipeKey]; }
- (NSInteger)rotationDegrees { return (_rotationSteps % 4) * 90; }

- (NSInteger)zoomPercent {
    if (!_hasImage) { return 0; }
    return (NSInteger)lround(_scale * 100.0);
}

- (BOOL)canPan {
    if (!_hasImage) { return NO; }
    CGSize eff = [self effectiveImageSize];
    CGSize area = [self imageAreaSize];
    return (eff.width * _scale > area.width + 1.0) ||
           (eff.height * _scale > area.height + 1.0);
}

- (void)zoomToFit {
    if (!_hasImage) { return; }
    _isFit = YES;
    [self layoutImage];
}

- (void)zoomToActualSize {
    [self setScale:1.0 aroundAnchor:CGPointMake(NSMidX(self.bounds), NSMidY(self.bounds))];
}

- (void)zoomBy:(CGFloat)factor {
    if (!_hasImage) { return; }
    [self setScale:_scale * factor aroundAnchor:CGPointMake(NSMidX(self.bounds), NSMidY(self.bounds))];
}

- (void)setScale:(CGFloat)newScale aroundAnchor:(CGPoint)anchor {
    if (!_hasImage || _imageSize.width <= 0) { return; }

    CGSize eff = [self effectiveImageSize];
    CGFloat clamped = LPClampScale(newScale);
    CGPoint relAnchor = CGPointMake(anchor.x, anchor.y - _bottomInset);
    CGPoint relOrigin = CGPointMake(_origin.x, _origin.y - _bottomInset);
    CGPoint newRelOrigin = LPOriginKeepingAnchor(relAnchor, relOrigin, _scale, clamped);
    _scale = clamped;
    _origin = CGPointMake(newRelOrigin.x, newRelOrigin.y + _bottomInset);

    _fitScale = LPFitScale(eff, [self paddedViewSize]);
    if (clamped <= _fitScale + 0.001) {
        _isFit = YES;
        [self layoutImage];
    } else {
        _isFit = NO;
        CGPoint clampedRel = LPClampedOrigin(newRelOrigin, eff, [self imageAreaSize], _scale);
        _origin = CGPointMake(clampedRel.x, clampedRel.y + _bottomInset);
        [self applyFrameToActiveLayer];
        [self.delegate canvasDidChangeZoom:self];
    }
}

- (void)rotateLeft {
    if (!_hasImage) { return; }
    _rotationSteps = (_rotationSteps + 3) % 4;
    _isFit = YES;
    [self layoutImage];
}

- (void)rotateRight {
    if (!_hasImage) { return; }
    _rotationSteps = (_rotationSteps + 1) % 4;
    _isFit = YES;
    [self layoutImage];
}

- (void)resetRotation {
    if (_rotationSteps == 0) { return; }
    _rotationSteps = 0;
    _isFit = YES;
    [self layoutImage];
}

#pragma mark - 拷贝

- (void)copy:(id)sender {
    if (!_hasImage || _currentAsset == nil) {
        NSBeep();
        return;
    }
    NSImage *nsImg = [[NSImage alloc] initWithCGImage:_currentAsset.image
                                                 size:NSMakeSize(CGImageGetWidth(_currentAsset.image),
                                                                 CGImageGetHeight(_currentAsset.image))];
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb clearContents];
    [pb writeObjects:@[nsImg]];
}

#pragma mark - 鼠标 / 触控板

- (void)mouseDown:(NSEvent *)event {
    [self.window makeFirstResponder:self];
    if (event.clickCount == 2 && _hasImage) {
        if (_isFit && fabs(_scale - 1.0) > 0.001) {
            [self zoomToActualSize];
        } else {
            [self zoomToFit];
        }
        return;
    }
    if (!_isFit && [self canPan]) {
        _isDraggingImage = YES;
        _lastDragPoint = [self convertPoint:event.locationInWindow fromView:nil];
    }
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_isDraggingImage || _isFit || ![self canPan]) { return; }
    NSPoint now = [self convertPoint:event.locationInWindow fromView:nil];
    CGPoint rel = CGPointMake(_origin.x + (now.x - _lastDragPoint.x),
                              (_origin.y - _bottomInset) + (now.y - _lastDragPoint.y));
    rel = LPClampedOrigin(rel, [self effectiveImageSize], [self imageAreaSize], _scale);
    _origin = CGPointMake(rel.x, rel.y + _bottomInset);
    _lastDragPoint = now;
    [self applyFrameToActiveLayer];
}

- (void)mouseUp:(NSEvent *)event {
    _isDraggingImage = NO;
}

- (void)magnifyWithEvent:(NSEvent *)event {
    if (!_hasImage) { return; }
    CGFloat factor = 1.0 + event.magnification;
    if (factor <= 0) { return; }
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    [self setScale:_scale * factor aroundAnchor:point];
}

- (void)scrollWheel:(NSEvent *)event {
    if (!_hasImage) { return; }

    if (!_isFit && [self canPan]) {
        CGPoint relBefore = CGPointMake(_origin.x, _origin.y - _bottomInset);
        CGPoint relAfter = CGPointMake(relBefore.x - event.scrollingDeltaX, relBefore.y + event.scrollingDeltaY);
        relAfter = LPClampedOrigin(relAfter, [self effectiveImageSize], [self imageAreaSize], _scale);
        if (!CGPointEqualToPoint(relBefore, relAfter)) {
            _origin = CGPointMake(relAfter.x, relAfter.y + _bottomInset);
            [self applyFrameToActiveLayer];
            return;
        }
    }

    [self handleSwipeGesture:event];
}

- (void)handleSwipeGesture:(NSEvent *)event {
    [self handleGestureDeltaX:event.scrollingDeltaX
                       deltaY:event.scrollingDeltaY
                        phase:event.phase
                     momentum:event.momentumPhase];
}

- (void)handleGestureDeltaX:(CGFloat)dx
                     deltaY:(CGFloat)dy
                      phase:(NSEventPhase)phase
                   momentum:(NSEventPhase)momentum {
    if (momentum != NSEventPhaseNone) { return; }

    if (phase == NSEventPhaseNone) {
        if (fabs(dx) >= 40.0 && fabs(dx) > fabs(dy) * 1.5) {
            [self stepFromUser:(dx > 0 ? 1 : -1)];
            _gestureAccum = CGSizeZero;
        }
        return;
    }

    if (phase & NSEventPhaseBegan) {
        _gestureAccum = CGSizeZero;
        _gestureSwitched = NO;
    }

    _gestureAccum.width += dx;
    _gestureAccum.height += dy;

    CGFloat horizontal = fabs(_gestureAccum.width);
    CGFloat vertical = fabs(_gestureAccum.height);
    if (!_gestureSwitched && horizontal >= 55.0 && horizontal > vertical * 1.4) {
        _gestureSwitched = YES;
        [self stepFromUser:(_gestureAccum.width > 0 ? 1 : -1)];
    }

    if ((phase & NSEventPhaseEnded) || (phase & NSEventPhaseCancelled)) {
        _gestureAccum = CGSizeZero;
        _gestureSwitched = NO;
    }
}

- (void)swipeWithEvent:(NSEvent *)event {
    if (!_hasImage || [self canPan]) { return; }
    CGFloat dx = event.deltaX;
    if (dx == 0) { return; }
    [self stepFromUser:(dx > 0 ? 1 : -1)];
}

- (void)stepFromUser:(NSInteger)delta {
    if (!_hasImage) { return; }
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastSwitchTime < 0.22) { return; }
    _lastSwitchTime = now;
    NSInteger sign = [self swipeInverted] ? -delta : delta;
    [self.delegate canvas:self requestStep:sign];
}

#pragma mark - 键盘

- (void)keyDown:(NSEvent *)event {
    switch (event.keyCode) {
        case 49:    // Space 快速关闭窗口
            [self.delegate canvasRequestClose:self];
            return;
        case 123:   // ←
            [self stepFromUser:-1];
            return;
        case 124:   // →
            [self stepFromUser:1];
            return;
        case 115:   // Home
            [self.delegate canvas:self requestStep:-1000000];
            return;
        case 119:   // End
            [self.delegate canvas:self requestStep:1000000];
            return;
        default:
            break;
    }
    [super keyDown:event];
}

- (void)nextImage:(id)sender { [self stepFromUser:1]; }
- (void)previousImage:(id)sender { [self stepFromUser:-1]; }

- (void)zoomInAction:(id)sender { [self zoomBy:1.25]; }
- (void)zoomOutAction:(id)sender { [self zoomBy:1.0 / 1.25]; }

- (void)toggleSwipeDirection:(id)sender {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:![defaults boolForKey:LPInvertSwipeKey] forKey:LPInvertSwipeKey];
}

#pragma mark - NSMenuItemValidation

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    SEL action = menuItem.action;
    if (action == @selector(toggleSwipeDirection:)) {
        menuItem.state = [self swipeInverted] ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (action == @selector(nextImage:) || action == @selector(previousImage:)) {
        return self.canStep;
    }
    if (action == @selector(zoomFitAction:) || action == @selector(zoomActualAction:) ||
        action == @selector(zoomInAction:) || action == @selector(zoomOutAction:) ||
        action == @selector(copy:)) {
        return _hasImage;
    }
    return YES;
}

- (void)zoomFitAction:(id)sender { [self zoomToFit]; }
- (void)zoomActualAction:(id)sender { [self zoomToActualSize]; }

#pragma mark - 拖放

- (NSArray<NSURL *> *)droppedURLs:(id<NSDraggingInfo>)sender {
    NSPasteboard *pasteboard = sender.draggingPasteboard;
    NSDictionary *options = @{NSPasteboardURLReadingFileURLsOnlyKey: @YES};
    NSArray *items = [pasteboard readObjectsForClasses:@[[NSURL class]] options:options];
    NSMutableArray<NSURL *> *result = [NSMutableArray array];
    for (NSURL *url in items) {
        if ([LPImageSet isImageURL:url] || [self isFolder:url]) { [result addObject:url]; }
    }
    return result;
}

- (BOOL)isFolder:(NSURL *)url {
    BOOL isDirectory = NO;
    return [[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&isDirectory] && isDirectory;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return [self droppedURLs:sender].count > 0 ? NSDragOperationCopy : NSDragOperationNone;
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    return [self droppedURLs:sender].count > 0 ? NSDragOperationCopy : NSDragOperationNone;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = [self droppedURLs:sender];
    if (urls.count == 0) { return NO; }
    [self.delegate canvas:self openURLs:urls];
    return YES;
}

#pragma mark - 辅助

- (BOOL)imageHasAlpha:(CGImageRef)image {
    CGImageAlphaInfo info = CGImageGetAlphaInfo(image);
    switch (info) {
        case kCGImageAlphaNone:
        case kCGImageAlphaNoneSkipFirst:
        case kCGImageAlphaNoneSkipLast:
            return NO;
        default:
            return YES;
    }
}

@end
