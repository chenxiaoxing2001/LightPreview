#import "LPLiquidGlassView.h"

#import <QuartzCore/QuartzCore.h>

@interface LPLiquidGlassView ()
@property (nonatomic, strong) CAGradientLayer *tintLayer;
@property (nonatomic, strong) NSArray<CAGradientLayer *> *blobLayers;
@property (nonatomic, strong) CAGradientLayer *specularLayer;
@property (nonatomic, strong) CAGradientLayer *edgeLayer;
@property (nonatomic, assign) BOOL animationsEnabled;
@property (nonatomic, assign) CGSize lastLayoutSize;
@end

@implementation LPLiquidGlassView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        // 自己就是那块“毛玻璃”：系统负责把窗口后面的内容模糊，我们再往上叠颜色和光斑。
        self.material = NSVisualEffectMaterialUnderWindowBackground;
        self.blendingMode = NSVisualEffectBlendingModeBehindWindow;
        self.state = NSVisualEffectStateActive;
        self.wantsLayer = YES;
        self.layer.masksToBounds = YES;
        self.animationsEnabled = YES;

        _tintLayer = [CAGradientLayer layer];
        _tintLayer.startPoint = CGPointMake(0.0, 1.0);
        _tintLayer.endPoint = CGPointMake(1.0, 0.15);
        [self.layer addSublayer:_tintLayer];

        NSMutableArray<CAGradientLayer *> *blobs = [NSMutableArray array];
        for (NSInteger index = 0; index < 3; index++) {
            CAGradientLayer *blob = [CAGradientLayer layer];
            blob.type = kCAGradientLayerRadial;
            blob.startPoint = CGPointMake(0.5, 0.5);
            blob.endPoint = CGPointMake(1.0, 1.0);
            [self.layer addSublayer:blob];
            [blobs addObject:blob];
        }
        _blobLayers = blobs;

        _specularLayer = [CAGradientLayer layer];
        _specularLayer.type = kCAGradientLayerRadial;
        _specularLayer.startPoint = CGPointMake(0.0, 1.0);
        _specularLayer.endPoint = CGPointMake(1.0, 0.0);
        [self.layer addSublayer:_specularLayer];

        _edgeLayer = [CAGradientLayer layer];
        _edgeLayer.startPoint = CGPointMake(0.0, 0.5);
        _edgeLayer.endPoint = CGPointMake(1.0, 0.5);
        [self.layer addSublayer:_edgeLayer];

        [self updateColors];
    }
    return self;
}

- (BOOL)isFlipped { return NO; }

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateColors];
}

- (void)updateColors {
    BOOL dark = NO;
    if (@available(macOS 10.14, *)) {
        NSAppearanceName name = [self.effectiveAppearance bestMatchFromAppearancesWithNames:
                                 @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        dark = [name isEqualToString:NSAppearanceNameDarkAqua];
    }

    if (dark) {
        self.tintLayer.colors = @[
            (id)[NSColor colorWithSRGBRed:0.043 green:0.078 blue:0.145 alpha:0.82].CGColor,
            (id)[NSColor colorWithSRGBRed:0.070 green:0.114 blue:0.196 alpha:0.72].CGColor,
            (id)[NSColor colorWithSRGBRed:0.043 green:0.063 blue:0.117 alpha:0.86].CGColor
        ];
        self.tintLayer.locations = @[@0.0, @0.55, @1.0];

        self.blobLayers[0].colors = @[
            (id)[NSColor colorWithSRGBRed:0.24 green:0.72 blue:1.00 alpha:0.34].CGColor,
            (id)[NSColor colorWithSRGBRed:0.24 green:0.72 blue:1.00 alpha:0.0].CGColor
        ];
        self.blobLayers[1].colors = @[
            (id)[NSColor colorWithSRGBRed:0.55 green:0.36 blue:0.98 alpha:0.30].CGColor,
            (id)[NSColor colorWithSRGBRed:0.55 green:0.36 blue:0.98 alpha:0.0].CGColor
        ];
        self.blobLayers[2].colors = @[
            (id)[NSColor colorWithSRGBRed:0.98 green:0.44 blue:0.66 alpha:0.20].CGColor,
            (id)[NSColor colorWithSRGBRed:0.98 green:0.44 blue:0.66 alpha:0.0].CGColor
        ];

        self.specularLayer.colors = @[
            (id)[NSColor colorWithWhite:1.0 alpha:0.13].CGColor,
            (id)[NSColor colorWithWhite:1.0 alpha:0.0].CGColor
        ];
        self.edgeLayer.colors = @[
            (id)[NSColor colorWithWhite:1.0 alpha:0.05].CGColor,
            (id)[NSColor colorWithWhite:1.0 alpha:0.34].CGColor,
            (id)[NSColor colorWithWhite:1.0 alpha:0.05].CGColor
        ];
    } else {
        self.tintLayer.colors = @[
            (id)[NSColor colorWithSRGBRed:0.91 green:0.95 blue:1.00 alpha:0.62].CGColor,
            (id)[NSColor colorWithSRGBRed:0.97 green:0.98 blue:1.00 alpha:0.55].CGColor,
            (id)[NSColor colorWithSRGBRed:0.90 green:0.94 blue:1.00 alpha:0.62].CGColor
        ];
        self.tintLayer.locations = @[@0.0, @0.55, @1.0];

        self.blobLayers[0].colors = @[
            (id)[NSColor colorWithSRGBRed:0.45 green:0.80 blue:1.00 alpha:0.30].CGColor,
            (id)[NSColor colorWithSRGBRed:0.45 green:0.80 blue:1.00 alpha:0.0].CGColor
        ];
        self.blobLayers[1].colors = @[
            (id)[NSColor colorWithSRGBRed:0.68 green:0.55 blue:1.00 alpha:0.26].CGColor,
            (id)[NSColor colorWithSRGBRed:0.68 green:0.55 blue:1.00 alpha:0.0].CGColor
        ];
        self.blobLayers[2].colors = @[
            (id)[NSColor colorWithSRGBRed:1.00 green:0.62 blue:0.78 alpha:0.22].CGColor,
            (id)[NSColor colorWithSRGBRed:1.00 green:0.62 blue:0.78 alpha:0.0].CGColor
        ];

        self.specularLayer.colors = @[
            (id)[NSColor colorWithWhite:1.0 alpha:0.55].CGColor,
            (id)[NSColor colorWithWhite:1.0 alpha:0.0].CGColor
        ];
        self.edgeLayer.colors = @[
            (id)[NSColor colorWithWhite:1.0 alpha:0.10].CGColor,
            (id)[NSColor colorWithWhite:1.0 alpha:0.75].CGColor,
            (id)[NSColor colorWithWhite:1.0 alpha:0.10].CGColor
        ];
    }
}

- (void)layout {
    [super layout];
    [self layoutGlassLayers];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutGlassLayers];
}

- (void)layoutGlassLayers {
    CGRect bounds = self.bounds;
    if (CGRectIsEmpty(bounds)) { return; }
    if (CGSizeEqualToSize(self.lastLayoutSize, bounds.size)) { return; }
    self.lastLayoutSize = bounds.size;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    self.tintLayer.frame = bounds;

    CGFloat longest = MAX(CGRectGetWidth(bounds), CGRectGetHeight(bounds));
    CGFloat blobSize = longest * 1.25;
    CGPoint centers[3] = {
        CGPointMake(CGRectGetMinX(bounds) + CGRectGetWidth(bounds) * 0.22,
                    CGRectGetMinY(bounds) + CGRectGetHeight(bounds) * 0.78),
        CGPointMake(CGRectGetMinX(bounds) + CGRectGetWidth(bounds) * 0.82,
                    CGRectGetMinY(bounds) + CGRectGetHeight(bounds) * 0.66),
        CGPointMake(CGRectGetMinX(bounds) + CGRectGetWidth(bounds) * 0.55,
                    CGRectGetMinY(bounds) + CGRectGetHeight(bounds) * 0.10)
    };
    for (NSInteger index = 0; index < self.blobLayers.count; index++) {
        CAGradientLayer *blob = self.blobLayers[index];
        blob.bounds = CGRectMake(0, 0, blobSize, blobSize);
        blob.position = centers[index];
    }

    self.specularLayer.frame = CGRectMake(CGRectGetMinX(bounds) - CGRectGetWidth(bounds) * 0.15,
                                          CGRectGetMaxY(bounds) - CGRectGetHeight(bounds) * 0.35,
                                          CGRectGetWidth(bounds) * 0.95,
                                          CGRectGetHeight(bounds) * 0.6);
    self.edgeLayer.frame = CGRectMake(CGRectGetMinX(bounds), CGRectGetMaxY(bounds) - 1.0,
                                      CGRectGetWidth(bounds), 1.0);

    [CATransaction commit];

    [self startDriftAnimations];
}

- (void)startDriftAnimations {
    if (!self.animationsEnabled) { return; }

    CGPoint drift[3][2] = {
        {CGPointMake(-0.06, 0.10), CGPointMake(0.10, -0.06)},
        {CGPointMake(0.08, -0.10), CGPointMake(-0.09, 0.08)},
        {CGPointMake(0.10, 0.06), CGPointMake(-0.08, -0.07)}
    };
    CGFloat durations[3] = {19.0, 26.0, 15.0};
    CGRect bounds = self.bounds;

    for (NSInteger index = 0; index < self.blobLayers.count; index++) {
        CAGradientLayer *blob = self.blobLayers[index];
        CGPoint start = CGPointMake(blob.position.x + CGRectGetWidth(bounds) * drift[index][0].x,
                                    blob.position.y + CGRectGetHeight(bounds) * drift[index][0].y);
        CGPoint end = CGPointMake(blob.position.x + CGRectGetWidth(bounds) * drift[index][1].x,
                                  blob.position.y + CGRectGetHeight(bounds) * drift[index][1].y);

        CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:@"position"];
        move.fromValue = [NSValue valueWithPoint:NSMakePoint(start.x, start.y)];
        move.toValue = [NSValue valueWithPoint:NSMakePoint(end.x, end.y)];
        move.duration = durations[index];
        move.autoreverses = YES;
        move.repeatCount = HUGE_VALF;
        move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [blob addAnimation:move forKey:@"liquid-drift"];

        CABasicAnimation *breathe = [CABasicAnimation animationWithKeyPath:@"opacity"];
        breathe.fromValue = @0.75;
        breathe.toValue = @1.0;
        breathe.duration = durations[index] * 0.6;
        breathe.autoreverses = YES;
        breathe.repeatCount = HUGE_VALF;
        breathe.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [blob addAnimation:breathe forKey:@"liquid-breathe"];
    }
}

- (void)setAnimationsEnabled:(BOOL)enabled {
    _animationsEnabled = enabled;
    if (enabled) {
        [self startDriftAnimations];
    } else {
        for (CALayer *blob in self.blobLayers) {
            [blob removeAnimationForKey:@"liquid-drift"];
            [blob removeAnimationForKey:@"liquid-breathe"];
        }
    }
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (self.window == nil) {
        [self setAnimationsEnabled:NO];
    } else if (self.animationsEnabled) {
        [self startDriftAnimations];
    }
}

@end
