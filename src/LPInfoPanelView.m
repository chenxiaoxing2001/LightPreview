#import "LPInfoPanelView.h"
#import <QuartzCore/QuartzCore.h>

@interface LPInfoPanelView ()
@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSTextField *bodyLabel;
@property (nonatomic, strong) NSStackView *stackView;
@property (nonatomic, strong) NSByteCountFormatter *byteFormatter;
@end

@implementation LPInfoPanelView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:frameRect])) {
        self.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        self.state = NSVisualEffectStateActive;
        self.wantsLayer = YES;
        self.layer.cornerRadius = 14.0;
        self.layer.borderWidth = 0.75;
        self.layer.masksToBounds = YES;

        _byteFormatter = [[NSByteCountFormatter alloc] init];
        _byteFormatter.countStyle = NSByteCountFormatterCountStyleFile;

        _titleLabel = [self makeLabelWithSize:12.0 weight:NSFontWeightSemibold color:[NSColor labelColor]];
        _titleLabel.stringValue = @"图片信息";
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;

        _bodyLabel = [self makeLabelWithSize:11.0 weight:NSFontWeightRegular color:[NSColor secondaryLabelColor]];
        _bodyLabel.usesSingleLineMode = NO;
        _bodyLabel.maximumNumberOfLines = 0;
        _bodyLabel.lineBreakMode = NSLineBreakByWordWrapping;

        _stackView = [NSStackView stackViewWithViews:@[_titleLabel, _bodyLabel]];
        _stackView.orientation = NSUserInterfaceLayoutOrientationVertical;
        _stackView.alignment = NSLayoutAttributeLeading;
        _stackView.spacing = 6.0;
        _stackView.edgeInsets = NSEdgeInsetsMake(12.0, 14.0, 12.0, 14.0);
        _stackView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_stackView];

        [NSLayoutConstraint activateConstraints:@[
            [_stackView.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_stackView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_stackView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_stackView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [self.widthAnchor constraintEqualToConstant:256.0],
        ]];

        [self updateAppearance];
    }
    return self;
}

- (NSTextField *)makeLabelWithSize:(CGFloat)size weight:(NSFontWeight)weight color:(NSColor *)color {
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSZeroRect];
    label.font = [NSFont monospacedDigitSystemFontOfSize:size weight:weight];
    label.textColor = color;
    label.bezeled = NO;
    label.drawsBackground = NO;
    label.editable = NO;
    label.selectable = YES;
    label.bordered = NO;
    return label;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateAppearance];
}

- (void)updateAppearance {
    BOOL dark = NO;
    NSAppearanceName name = [self.effectiveAppearance bestMatchFromAppearancesWithNames:
                             @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    dark = [name isEqualToString:NSAppearanceNameDarkAqua];

    if (dark) {
        self.material = NSVisualEffectMaterialHUDWindow;
        self.layer.backgroundColor = [NSColor colorWithWhite:0.08 alpha:0.62].CGColor;
        self.layer.borderColor = [NSColor colorWithWhite:1.0 alpha:0.16].CGColor;
    } else {
        self.material = NSVisualEffectMaterialPopover;
        self.layer.backgroundColor = [NSColor colorWithWhite:1.0 alpha:0.66].CGColor;
        self.layer.borderColor = [NSColor colorWithWhite:0.0 alpha:0.10].CGColor;
    }
}

- (void)updateWithMetadata:(nullable NSDictionary<NSString *, id> *)metadata
           rotationDegrees:(NSInteger)rotationDegrees {
    if (metadata.count == 0) {
        self.titleLabel.stringValue = @"图片信息";
        self.bodyLabel.stringValue = @"暂无可显示的图片";
        return;
    }

    NSString *fileName = metadata[@"fileName"];
    self.titleLabel.stringValue = fileName.length > 0 ? fileName : @"图片信息";

    NSMutableArray<NSString *> *lines = [NSMutableArray array];

    NSNumber *w = metadata[@"pixelWidth"];
    NSNumber *h = metadata[@"pixelHeight"];
    if (w && h) {
        [lines addObject:[NSString stringWithFormat:@"尺寸：%ld × %ld px", (long)w.integerValue, (long)h.integerValue]];
    }

    NSNumber *size = metadata[@"fileSize"];
    if (size) {
        [lines addObject:[NSString stringWithFormat:@"大小：%@", [self.byteFormatter stringFromByteCount:size.longLongValue]]];
    }

    NSString *format = metadata[@"format"];
    if (format.length > 0) {
        [lines addObject:[NSString stringWithFormat:@"格式：%@", format]];
    }

    NSNumber *dpiW = metadata[@"dpiWidth"];
    if (dpiW && dpiW.doubleValue > 0) {
        [lines addObject:[NSString stringWithFormat:@"分辨率：%ld DPI", (long)lround(dpiW.doubleValue)]];
    }

    NSString *colorModel = metadata[@"colorModel"];
    NSString *profile = metadata[@"profileName"];
    NSNumber *depth = metadata[@"bitDepth"];
    NSMutableArray<NSString *> *colorParts = [NSMutableArray array];
    if (colorModel.length > 0) { [colorParts addObject:colorModel]; }
    if (depth) { [colorParts addObject:[NSString stringWithFormat:@"%@ 位", depth]]; }
    if (profile.length > 0) { [colorParts addObject:profile]; }
    if (colorParts.count > 0) {
        [lines addObject:[NSString stringWithFormat:@"色彩：%@", [colorParts componentsJoinedByString:@" · "]]];
    }

    NSNumber *frames = metadata[@"frameCount"];
    if (frames && frames.integerValue > 1) {
        [lines addObject:[NSString stringWithFormat:@"帧数：%ld 帧（动图）", (long)frames.integerValue]];
    }

    if (rotationDegrees != 0) {
        [lines addObject:[NSString stringWithFormat:@"当前旋转：%ld°（仅预览）", (long)rotationDegrees]];
    }

    NSString *camera = metadata[@"camera"];
    if (camera.length > 0) {
        [lines addObject:[NSString stringWithFormat:@"设备：%@", camera]];
    }
    NSString *lens = metadata[@"lens"];
    if (lens.length > 0) {
        [lines addObject:[NSString stringWithFormat:@"镜头：%@", lens]];
    }

    NSMutableArray<NSString *> *shotParts = [NSMutableArray array];
    NSNumber *focal = metadata[@"focalLength"];
    if (focal && focal.doubleValue > 0) {
        [shotParts addObject:[NSString stringWithFormat:@"%.0fmm", focal.doubleValue]];
    }
    NSNumber *fNumber = metadata[@"fNumber"];
    if (fNumber && fNumber.doubleValue > 0) {
        [shotParts addObject:[NSString stringWithFormat:@"f/%.1f", fNumber.doubleValue]];
    }
    NSNumber *exposure = metadata[@"exposureTime"];
    if (exposure && exposure.doubleValue > 0) {
        double sec = exposure.doubleValue;
        if (sec < 1.0) {
            [shotParts addObject:[NSString stringWithFormat:@"1/%ld s", (long)lround(1.0 / sec)]];
        } else {
            [shotParts addObject:[NSString stringWithFormat:@"%.1f s", sec]];
        }
    }
    NSNumber *iso = metadata[@"iso"];
    if (iso && iso.integerValue > 0) {
        [shotParts addObject:[NSString stringWithFormat:@"ISO %ld", (long)iso.integerValue]];
    }
    if (shotParts.count > 0) {
        [lines addObject:[NSString stringWithFormat:@"参数：%@", [shotParts componentsJoinedByString:@" · "]]];
    }

    NSString *dateOrig = metadata[@"dateTimeOriginal"];
    if (dateOrig.length > 0) {
        [lines addObject:[NSString stringWithFormat:@"拍摄：%@", dateOrig]];
    }

    self.bodyLabel.stringValue = [lines componentsJoinedByString:@"\n"];
}

@end
