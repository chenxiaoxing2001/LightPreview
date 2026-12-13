#import "LPImageCanvasView.h"
#import "LPImageLoader.h"
#import "LPImageSet.h"
#import "LPZoom.h"

#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>

static NSString *const LPInvertSwipeKey = @"LightPreviewInvertSwipe";

/// 图片与窗口边缘之间留一点呼吸空间（和“预览”里图片四周的留白一致）。
static const CGFloat LPContentPadding = 18.0;

typedef NS_ENUM(NSInteger, LPDirection) {
    LPDirectionNone = 0,
    LPDirectionForward = 1,
    LPDirectionBackward = -1
};

@interface LPImageCanvasView () {
    LPImageLoader *_loader;
    NSURL *_currentURL;
    CGSize _imageSize;
    BOOL _hasImage;
    BOOL _isFit;
    CGFloat _scale;
    CGFloat _fitScale;
    CGPoint _origin;

    CGImageRef _cgImage;
    CALayer *_activeLayer;
    NSMutableArray<CALayer *> *_retiringLayers;
    NSUInteger _loadToken;
    LPDirection _pendingDirection;

    CATextLayer *_messageLayer;
    BOOL _showsMessage;

    CGSize _gestureAccum;
    BOOL _gestureSwitched;
    CFTimeInterval _lastSwitchTime;
}
@end

@implementation LPImageCanvasView

#pragma mark - 初始化

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        _loader = [[LPImageLoader alloc] init];
        _retiringLayers = [NSMutableArray array];
        _scale = 1.0;
        _fitScale = 1.0;
        _drawsOpaqueBackground = YES;
        self.wantsLayer = YES;
        self.layer.masksToBounds = YES;
        [self setupMessageLayer];
        [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
        [self updateBackground];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder])) {
        _loader = [[LPImageLoader alloc] init];
        _retiringLayers = [NSMutableArray array];
        _scale = 1.0;
        _fitScale = 1.0;
        _drawsOpaqueBackground = YES;
        self.wantsLayer = YES;
        self.layer.masksToBounds = YES;
        [self setupMessageLayer];
        [self registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
        [self updateBackground];
    }
    return self;
}

- (BOOL)isFlipped { return NO; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)isOpaque { return YES; }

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

- (void)setDrawsOpaqueBackground:(BOOL)drawsOpaqueBackground {
    if (_drawsOpaqueBackground == drawsOpaqueBackground) { return; }
    _drawsOpaqueBackground = drawsOpaqueBackground;
    [self updateBackground];
}

- (void)updateBackground {
    BOOL opaque = _drawsOpaqueBackground;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        self.layer.backgroundColor = opaque ? [NSColor windowBackgroundColor].CGColor : NULL;
        self->_messageLayer.foregroundColor = [NSColor secondaryLabelColor].CGColor;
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

    CGImageRef cached = [_loader cachedImageForURL:url];
    if (cached != NULL) {
        [self presentImage:cached animated:animated];
        [self prefetchNeighbors];
        return;
    }

    __weak typeof(self) weakSelf = self;
    [_loader loadURL:url completion:^(CGImageRef image) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            if (image) { CGImageRelease(image); }
            return;
        }
        if (strongSelf->_loadToken != token) {
            if (image) { CGImageRelease(image); }
            return;
        }
        if (image) {
            [strongSelf presentImage:image animated:animated];
            CGImageRelease(image);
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

- (void)presentImage:(CGImageRef)image animated:(BOOL)animated {
    _showsMessage = NO;
    _messageLayer.hidden = YES;

    if (_cgImage != NULL) { CGImageRelease(_cgImage); }
    _cgImage = CGImageRetain(image);

    _hasImage = YES;
    _imageSize = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
    _isFit = YES;
    _scale = LPFitScale(_imageSize, [self paddedViewSize]);
    _origin = LPCenteredOrigin(_imageSize, [self imageAreaSize], _scale);

    CALayer *newLayer = [CALayer layer];
    newLayer.anchorPoint = CGPointZero;
    newLayer.contents = (__bridge id)image;
    newLayer.contentsGravity = kCAGravityResize;
    newLayer.minificationFilter = kCAFilterTrilinear;
    newLayer.magnificationFilter = kCAFilterLinear;
    newLayer.contentsScale = self.window.backingScaleFactor > 0 ? self.window.backingScaleFactor : 2.0;
    newLayer.frame = [self imageRect];
    if ([self imageHasAlpha:image]) {
        [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
            newLayer.backgroundColor = [NSColor whiteColor].CGColor;
        }];
    }
    newLayer.shadowColor = [NSColor blackColor].CGColor;
    newLayer.shadowOpacity = 0.18f;
    newLayer.shadowRadius = 18.0;
    newLayer.shadowOffset = CGSizeMake(0, -1);
    CGPathRef shadowPath = CGPathCreateWithRect(CGRectMake(0, 0, newLayer.frame.size.width, newLayer.frame.size.height), NULL);
    newLayer.shadowPath = shadowPath;
    CGPathRelease(shadowPath);

    [self.layer addSublayer:newLayer];

    for (CALayer *old in _retiringLayers) {
        [old removeFromSuperlayer];
    }
    [_retiringLayers removeAllObjects];

    if (animated && _activeLayer != nil) {
        [_retiringLayers addObject:_activeLayer];
    } else if (_activeLayer != nil) {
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
    _loadToken += 1;
    _hasImage = NO;
    _imageSize = CGSizeZero;
    if (_cgImage != NULL) { CGImageRelease(_cgImage); _cgImage = NULL; }
    [_activeLayer removeFromSuperlayer];
    _activeLayer = nil;

    _showsMessage = YES;
    _messageLayer.hidden = NO;
    _messageLayer.string = hint;
    [self layoutMessageLayer];
    [self.delegate canvas:self didShowURL:nil];
}

- (void)presentFailure:(NSURL *)url {
    _showsMessage = YES;
    _messageLayer.hidden = NO;
    _messageLayer.string = [NSString stringWithFormat:@"无法显示这张图片\n%@", url.lastPathComponent];
    [self layoutMessageLayer];

    _hasImage = NO;
    _imageSize = CGSizeZero;
    if (_cgImage != NULL) { CGImageRelease(_cgImage); _cgImage = NULL; }
    [_activeLayer removeFromSuperlayer];
    _activeLayer = nil;
    [self.delegate canvas:self didShowURL:url];
}

#pragma mark - 过渡动画

- (void)runSlideFromLayer:(CALayer *)retiring toLayer:(CALayer *)incoming direction:(LPDirection)direction {
    CGFloat travel = MAX(self.bounds.size.width, 160.0);
    CGFloat sign = (direction == LPDirectionBackward) ? -1.0 : 1.0;

    CGPoint incomingEnd = incoming.position;
    CGPoint retiringStart = retiring.position;

    [CATransaction begin];
    [CATransaction setCompletionBlock:^{
        [retiring removeFromSuperlayer];
        [self->_retiringLayers removeObjectIdenticalTo:retiring];
    }];

    incoming.position = incomingEnd;
    CABasicAnimation *moveIn = [CABasicAnimation animationWithKeyPath:@"position"];
    moveIn.fromValue = [NSValue valueWithPoint:NSMakePoint(incomingEnd.x + sign * travel, incomingEnd.y)];
    moveIn.toValue = [NSValue valueWithPoint:NSMakePoint(incomingEnd.x, incomingEnd.y)];
    moveIn.duration = 0.26;
    moveIn.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.22 :0.8 :0.3 :1.0];
    [incoming addAnimation:moveIn forKey:@"slide-in"];

    CGPoint retiringEnd = CGPointMake(retiringStart.x - sign * travel * 0.6, retiringStart.y);
    retiring.position = retiringEnd;
    CABasicAnimation *moveOut = [CABasicAnimation animationWithKeyPath:@"position"];
    moveOut.fromValue = [NSValue valueWithPoint:NSMakePoint(retiringStart.x, retiringStart.y)];
    moveOut.toValue = [NSValue valueWithPoint:NSMakePoint(retiringEnd.x, retiringEnd.y)];
    moveOut.duration = 0.26;
    moveOut.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.4 :0.0 :0.7 :0.2];
    [retiring addAnimation:moveOut forKey:@"slide-out"];

    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1.0;
    fade.toValue = @0.0;
    fade.duration = 0.2;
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

/// 内容区顶部被标题栏/工具栏盖住的高度。
- (CGFloat)topInset {
    if (self.window == nil) { return 0; }
    NSRect layout = [self.window contentLayoutRect];
    NSRect inView = [self convertRect:layout fromView:nil];
    CGFloat inset = NSHeight(self.bounds) - NSMaxY(inView);
    if (inset < 0.0 || inset > 240.0) { return 0; }
    return inset;
}

/// 真正可以用来放图片的区域（去掉标题栏那一条）。
- (CGSize)imageAreaSize {
    return CGSizeMake(MAX(NSWidth(self.bounds), 1.0),
                      MAX(NSHeight(self.bounds) - [self topInset], 1.0));
}

- (CGSize)paddedViewSize {
    CGSize area = [self imageAreaSize];
    return CGSizeMake(MAX(area.width - LPContentPadding * 2, 1.0),
                      MAX(area.height - LPContentPadding * 2, 1.0));
}

- (void)layoutImage {
    if (_imageSize.width <= 0 || _imageSize.height <= 0) { return; }

    _fitScale = LPFitScale(_imageSize, [self paddedViewSize]);
    if (_isFit) {
        _scale = _fitScale;
        _origin = LPCenteredOrigin(_imageSize, [self imageAreaSize], _scale);
    } else {
        _origin = LPClampedOrigin(_origin, _imageSize, [self imageAreaSize], _scale);
    }
    [self applyFrameToActiveLayer];
    [self.delegate canvasDidChangeZoom:self];
}

- (CGRect)imageRect {
    return CGRectMake(_origin.x, _origin.y, _imageSize.width * _scale, _imageSize.height * _scale);
}

- (void)applyFrameToActiveLayer {
    CALayer *layer = _activeLayer;
    if (layer == nil) { return; }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.frame = [self imageRect];
    CGPathRef path = CGPathCreateWithRect(CGRectMake(0, 0, layer.frame.size.width, layer.frame.size.height), NULL);
    layer.shadowPath = path;
    CGPathRelease(path);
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

#pragma mark - 缩放

- (BOOL)hasImage { return _hasImage; }

- (nullable CGImageRef)currentImage {
    return _cgImage;
}

- (void)dealloc {
    if (_cgImage != NULL) { CGImageRelease(_cgImage); }
}
- (BOOL)isFit { return _isFit; }
- (NSURL *)currentURL { return _currentURL; }
- (BOOL)swipeInverted { return [[NSUserDefaults standardUserDefaults] boolForKey:LPInvertSwipeKey]; }

- (NSInteger)zoomPercent {
    if (!_hasImage) { return 0; }
    return (NSInteger)lround(_scale * 100.0);
}

- (BOOL)canPan {
    if (!_hasImage) { return NO; }
    CGSize area = [self imageAreaSize];
    return (_imageSize.width * _scale > area.width + 1.0) ||
           (_imageSize.height * _scale > area.height + 1.0);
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

    CGFloat clamped = LPClampScale(newScale);
    CGPoint newOrigin = LPOriginKeepingAnchor(anchor, _origin, _scale, clamped);
    _scale = clamped;
    _origin = newOrigin;

    _fitScale = LPFitScale(_imageSize, [self paddedViewSize]);
    if (clamped <= _fitScale + 0.001) {
        _isFit = YES;
        [self layoutImage];
    } else {
        _isFit = NO;
        _origin = LPClampedOrigin(_origin, _imageSize, [self imageAreaSize], _scale);
        [self applyFrameToActiveLayer];
        [self.delegate canvasDidChangeZoom:self];
    }
}

#pragma mark - 鼠标 / 触控板

- (void)mouseDown:(NSEvent *)event {
    [self.window makeFirstResponder:self];
    if (event.clickCount == 2) {
        if (_isFit && fabs(_scale - 1.0) > 0.001) {
            [self zoomToActualSize];
        } else {
            [self zoomToFit];
        }
    }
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

    // 放大状态下，滚动优先用于平移
    if (!_isFit && [self canPan]) {
        CGPoint before = _origin;
        _origin.x -= event.scrollingDeltaX;
        _origin.y += event.scrollingDeltaY;
        _origin = LPClampedOrigin(_origin, _imageSize, [self imageAreaSize], _scale);
        if (!CGPointEqualToPoint(before, _origin)) {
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

/// 双指左右滑动：累计横向位移，超过阈值且明显是横向手势时切图。
/// 单独拆出来是为了能脱离真实触控板做验证。
- (void)handleGestureDeltaX:(CGFloat)dx
                     deltaY:(CGFloat)dy
                      phase:(NSEventPhase)phase
                   momentum:(NSEventPhase)momentum {
    if (momentum != NSEventPhaseNone) { return; }

    // 普通鼠标滚轮 / 不报告 phase 的设备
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

/// 系统把“在页面之间轻扫”识别为 swipe 事件时走这里。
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
        action == @selector(zoomInAction:) || action == @selector(zoomOutAction:)) {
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
