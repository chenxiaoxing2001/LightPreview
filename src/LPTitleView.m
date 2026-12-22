#import "LPTitleView.h"

static const CGFloat LPTitleViewWidth = 348.0;
static const CGFloat LPTitleViewHeight = 22.0;

@interface LPTitleView ()
@property (nonatomic, strong) NSTextField *brandLabel;
@property (nonatomic, strong) NSTextField *versionLabel;
@property (nonatomic, strong) NSTextField *detailLabel;
@end

@implementation LPTitleView

- (instancetype)initWithFrame:(NSRect)frameRect {
    if ((self = [super initWithFrame:NSMakeRect(0, 0, LPTitleViewWidth, LPTitleViewHeight)])) {
        _brandText = @"轻预览";
        NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        _versionText = version.length > 0 ? version : @"";
        _detailText = @"";

        _brandLabel = [self labelWithText:_brandText
                                     size:14.0
                                   weight:NSFontWeightSemibold
                                    color:[NSColor labelColor]];
        _versionLabel = [self labelWithText:_versionText size:11.0 weight:NSFontWeightRegular
                                      color:[NSColor secondaryLabelColor]];
        _detailLabel = [self labelWithText:@""
                                     size:10.5
                                   weight:NSFontWeightRegular
                                    color:[NSColor secondaryLabelColor]];
        _detailLabel.lineBreakMode = NSLineBreakByTruncatingTail;

        [self addSubview:_brandLabel];
        [self addSubview:_versionLabel];
        [self addSubview:_detailLabel];

        [self setContentHuggingPriority:NSLayoutPriorityDefaultHigh
                         forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self layoutNow];
    }
    return self;
}

- (NSTextField *)labelWithText:(NSString *)text
                          size:(CGFloat)size
                        weight:(NSFontWeight)weight
                         color:(NSColor *)color {
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSZeroRect];
    label.stringValue = text;
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.bezeled = NO;
    label.drawsBackground = NO;
    label.editable = NO;
    label.selectable = NO;
    label.bordered = NO;
    label.usesSingleLineMode = YES;

    NSTextFieldCell *cell = (NSTextFieldCell *)label.cell;
    cell.scrollable = YES;
    cell.wraps = NO;
    cell.truncatesLastVisibleLine = YES;
    return label;
}

- (NSSize)intrinsicContentSize {
    return NSMakeSize(LPTitleViewWidth, LPTitleViewHeight);
}

- (void)setDetailText:(NSString *)detail {
    _detailText = [detail copy] ?: @"";
    self.detailLabel.stringValue = _detailText;
    [self layoutNow];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutNow];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self layoutNow];
}

- (void)layout {
    [super layout];
    [self layoutNow];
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
    [self layoutNow];
}

- (void)layoutNow {
    [self centerVerticallyInContainer];

    CGFloat height = MAX(NSHeight(self.bounds), LPTitleViewHeight);
    CGFloat width = MAX(NSWidth(self.bounds), LPTitleViewWidth);
    if (width < 20.0) { return; }

    // 三块文字统一按基线对齐：让「轻预览」的大写字高在标题行里垂直居中，
    // 再把版本号和文件名的基线都落在同一条线上，字号不同也不会显得一高一低。
    NSFont *brandFont = self.brandLabel.font;
    CGFloat baseline = round((height - brandFont.capHeight) / 2.0);

    [self.brandLabel sizeToFit];
    NSSize brandSize = self.brandLabel.frame.size;
    self.brandLabel.frame = [self frameForLabelWithFont:brandFont
                                                  width:brandSize.width + 1.0
                                               baseline:baseline
                                                   left:0];

    [self.versionLabel sizeToFit];
    NSSize versionSize = self.versionLabel.frame.size;
    self.versionLabel.frame = [self frameForLabelWithFont:self.versionLabel.font
                                                    width:versionSize.width + 1.0
                                                 baseline:baseline
                                                     left:NSMaxX(self.brandLabel.frame) + 5.0];

    CGFloat detailX = NSMaxX(self.versionLabel.frame) + 10.0;
    self.detailLabel.frame = [self frameForLabelWithFont:self.detailLabel.font
                                                   width:MAX(width - detailX, 20.0)
                                                baseline:baseline
                                                    left:detailX];
}

- (NSRect)frameForLabelWithFont:(NSFont *)font
                          width:(CGFloat)width
                       baseline:(CGFloat)baseline
                           left:(CGFloat)left {
    CGFloat lineHeight = ceil(font.ascender - font.descender);
    // 字框底边到基线的距离是 -descender，字号不同的字框不能直接共用同一个底边。
    CGFloat y = baseline + font.descender;
    return NSMakeRect(left, y, width, lineHeight);
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    self.brandLabel.textColor = [NSColor labelColor];
    self.versionLabel.textColor = [NSColor secondaryLabelColor];
    self.detailLabel.textColor = [NSColor secondaryLabelColor];
}

@end
