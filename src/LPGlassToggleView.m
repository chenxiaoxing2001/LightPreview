#import "LPGlassToggleView.h"

#import <QuartzCore/QuartzCore.h>

/// 只负责显示，不接收鼠标事件——这样点在文字上也能切换。
@interface LPPassiveLabel : NSTextField
@end

@implementation LPPassiveLabel
- (NSView *)hitTest:(NSPoint)point { return nil; }
@end

static const CGFloat LPToggleWidth = 138.0;
static const CGFloat LPToggleHeight = 28.0;
static const CGFloat LPTrackWidth = 40.0;
static const CGFloat LPTrackHeight = 24.0;
static const CGFloat LPKnobSize = 18.0;

@interface LPGlassToggleView ()
@property (nonatomic, strong) CALayer *trackLayer;
@property (nonatomic, strong) CAGradientLayer *sheenLayer;
@property (nonatomic, strong) CALayer *knobLayer;
@property (nonatomic, strong) NSTextField *captionLabel;
@end

@implementation LPGlassToggleView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:NSMakeRect(0, 0, LPToggleWidth, LPToggleHeight)])) {
        self.wantsLayer = YES;
        self.frame = NSMakeRect(0, 0, LPToggleWidth, LPToggleHeight);

        _trackLayer = [CALayer layer];
        _trackLayer.cornerRadius = LPTrackHeight / 2.0;
        _trackLayer.borderWidth = 1.0;
        [self.layer addSublayer:_trackLayer];

        _sheenLayer = [CAGradientLayer layer];
        _sheenLayer.startPoint = CGPointMake(0.0, 1.0);
        _sheenLayer.endPoint = CGPointMake(0.0, 0.0);
        _sheenLayer.cornerRadius = LPTrackHeight / 2.0;
        _sheenLayer.masksToBounds = YES;
        [_trackLayer addSublayer:_sheenLayer];

        _knobLayer = [CALayer layer];
        _knobLayer.cornerRadius = LPKnobSize / 2.0;
        _knobLayer.backgroundColor = [NSColor whiteColor].CGColor;
        _knobLayer.shadowColor = [NSColor blackColor].CGColor;
        _knobLayer.shadowOpacity = 0.28;
        _knobLayer.shadowRadius = 2.5;
        _knobLayer.shadowOffset = CGSizeMake(0, -0.5);
        [_trackLayer addSublayer:_knobLayer];

        _captionLabel = [[LPPassiveLabel alloc] initWithFrame:NSZeroRect];
        _captionLabel.bezeled = NO;
        _captionLabel.drawsBackground = NO;
        _captionLabel.editable = NO;
        _captionLabel.selectable = NO;
        _captionLabel.bordered = NO;
        _captionLabel.usesSingleLineMode = YES;
        _captionLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
        [self addSubview:_captionLabel];

        self.toolTip = @"切换液态玻璃 / 经典外观";
        _on = YES;
        [self updateAppearance];


    }
    return self;
}

- (BOOL)isFlipped { return NO; }

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateAppearance];
}

- (NSString *)stateText {
    return self.isOn ? @"液态玻璃" : @"经典外观";
}

- (void)setOn:(BOOL)on {
    [self setOn:on animated:NO];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated {
    if (_on == on) {
        [self updateAppearance];
        return;
    }
    _on = on;
    [self updateAppearance];
    [self layoutKnobAnimated:animated];
    [self layoutCaption];
}

- (void)updateAppearance {
    BOOL dark = [self isDarkAppearance];

    NSColor *trackColor;
    if (self.isOn) {
        trackColor = [[NSColor controlAccentColor] colorWithAlphaComponent:dark ? 0.95 : 0.90];
    } else {
        trackColor = dark ? [NSColor colorWithWhite:1.0 alpha:0.22]
                          : [NSColor colorWithWhite:0.0 alpha:0.10];
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.trackLayer.backgroundColor = trackColor.CGColor;
    self.trackLayer.borderColor = (dark ? [NSColor colorWithWhite:1.0 alpha:0.28]
                                        : [NSColor colorWithWhite:0.0 alpha:0.08]).CGColor;
    [self.sheenLayer setColors:@[
        (id)[NSColor colorWithWhite:1.0 alpha:dark ? 0.30 : 0.55].CGColor,
        (id)[NSColor colorWithWhite:1.0 alpha:0.0].CGColor
    ]];
    [CATransaction commit];

    self.captionLabel.stringValue = self.stateText;
    self.captionLabel.textColor = [NSColor secondaryLabelColor];
    [self setNeedsLayout:YES];
}

- (BOOL)isDarkAppearance {
    NSAppearanceName name = [self.effectiveAppearance bestMatchFromAppearancesWithNames:
                             @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    return [name isEqualToString:NSAppearanceNameDarkAqua];
}

- (NSSize)intrinsicContentSize {
    return NSMakeSize(LPToggleWidth, LPToggleHeight);
}


/// 工具栏里图标+文字那一组的视觉中心比标题栏的几何中心低一点，
/// 这里按实测补一个偏移，让标题/开关和按钮看起来在同一条水平线上。
static const CGFloat LPToolbarRowOffset = -3.0;

/// 工具栏给自定义视图的高度往往比它在工具栏里那一行小，AppKit 会把视图摆在偏上的位置。
/// 这里按父视图高度把自己垂直居中（再加一点行内偏移），并且在工具栏尺寸变化时跟着重算。
- (void)centerVerticallyInContainer {
    NSView *container = self.superview;
    if (container == nil) { return; }
    CGFloat containerHeight = NSHeight(container.bounds);
    CGFloat ownHeight = NSHeight(self.frame);
    if (containerHeight < ownHeight + 1.0) { return; }

    CGFloat targetY = (containerHeight - ownHeight) / 2.0 + LPToolbarRowOffset;
    NSRect frame = self.frame;
    if (fabs(NSMinY(frame) - targetY) > 0.5) {
        frame.origin.y = targetY;
        self.frame = frame;
    }
}

- (void)observeContainerFrame {
    NSView *container = self.superview;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSViewFrameDidChangeNotification object:nil];
    if (container == nil) { return; }
    container.postsFrameChangedNotifications = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(containerFrameChanged:)
                                                 name:NSViewFrameDidChangeNotification
                                               object:container];
    [self centerVerticallyInContainer];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf centerVerticallyInContainer];
    });
}

- (void)containerFrameChanged:(NSNotification *)notification {
    [self centerVerticallyInContainer];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidMoveToSuperview {
    [super viewDidMoveToSuperview];
    [self observeContainerFrame];
}

- (void)layout {
    [self centerVerticallyInContainer];
    [super layout];

    CGFloat height = MAX(NSHeight(self.bounds), LPToggleHeight);
    CGFloat trackY = (height - LPTrackHeight) / 2.0;
    self.trackLayer.frame = CGRectMake(0, trackY, LPTrackWidth, LPTrackHeight);
    self.sheenLayer.frame = CGRectMake(0, 0, LPTrackWidth, LPTrackHeight);

    [self layoutKnobAnimated:NO];
    [self layoutCaption];
}

- (void)layoutKnobAnimated:(BOOL)animated {
    CGFloat knobX = self.isOn ? (LPTrackWidth - LPKnobSize - 3.0) : 3.0;
    CGFloat knobY = (LPTrackHeight - LPKnobSize) / 2.0;
    CGPoint target = CGPointMake(knobX, knobY);

    CGPoint current = target;
    if (animated && self.knobLayer.presentationLayer != nil) {
        CGPoint presentation = self.knobLayer.presentationLayer.position;
        current = presentation;
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.knobLayer.frame = CGRectMake(target.x, target.y, LPKnobSize, LPKnobSize);
    [CATransaction commit];

    if (animated && !CGPointEqualToPoint(current, target)) {
        CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"position"];
        slide.fromValue = [NSValue valueWithPoint:NSMakePoint(current.x + LPKnobSize / 2.0,
                                                              current.y + LPKnobSize / 2.0)];
        slide.toValue = [NSValue valueWithPoint:NSMakePoint(target.x + LPKnobSize / 2.0,
                                                            target.y + LPKnobSize / 2.0)];
        slide.duration = 0.18;
        slide.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [self.knobLayer addAnimation:slide forKey:@"knob-slide"];
    }
}

- (void)layoutCaption {
    [self.captionLabel sizeToFit];
    NSSize size = self.captionLabel.frame.size;
    CGFloat x = LPTrackWidth + 8.0;
    CGFloat y = (MAX(NSHeight(self.bounds), LPToggleHeight) - size.height) / 2.0;
    self.captionLabel.frame = NSMakeRect(x, y, MIN(size.width + 1.0, NSWidth(self.bounds) - x), size.height);
}

#pragma mark - 交互

- (BOOL)acceptsFirstResponder { return YES; }

- (void)mouseDown:(NSEvent *)event {
    [self toggle];
}

- (void)keyDown:(NSEvent *)event {
    NSString *characters = event.charactersIgnoringModifiers;
    if (characters.length > 0 && ([characters isEqualToString:@" "] || [characters isEqualToString:@"\r"])) {
        [self toggle];
        return;
    }
    [super keyDown:event];
}

- (void)toggle {
    [self setOn:!self.isOn animated:YES];
    if (self.onToggle) {
        self.onToggle(self.isOn);
    }
}

@end
