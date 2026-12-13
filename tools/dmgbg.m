// 生成 DMG 安装窗口的底图（600x400pt，导出 2x PNG）。
//   dmgbg <输出目录>
// 三版：深色液态玻璃 / 浅色磨砂 / 极简墨色。图标位置按 600x400 的常见布局预留：
//   App 图标中心 (150, 185)，应用程序文件夹中心 (450, 185)。
#import <Cocoa/Cocoa.h>

static const CGFloat kWidth = 600.0;
static const CGFloat kHeight = 400.0;
static const CGFloat kIconSlotY = 185.0;
static const CGFloat kLeftSlotX = 150.0;
static const CGFloat kRightSlotX = 450.0;
static const CGFloat kIconSize = 128.0;

static NSColor *SRGB(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [NSColor colorWithSRGBRed:r green:g blue:b alpha:a];
}

static void DrawText(NSString *text, NSPoint origin, CGFloat size, NSFontWeight weight,
                     NSColor *color, CGFloat kern, NSTextAlignment align, CGFloat boxWidth) {
    NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
    paragraph.alignment = align;
    paragraph.lineBreakMode = NSLineBreakByClipping;

    NSMutableDictionary *attributes = [@{
        NSFontAttributeName: [NSFont systemFontOfSize:size weight:weight],
        NSForegroundColorAttributeName: color,
        NSParagraphStyleAttributeName: paragraph
    } mutableCopy];
    if (kern != 0) {
        attributes[NSKernAttributeName] = @(kern);
    }

    NSRect box = NSMakeRect(origin.x, origin.y, boxWidth, size * 1.6);
    [text drawInRect:box withAttributes:attributes];
}


static void DrawSlotIcon(NSString *pathOrApp, CGFloat centerX, CGFloat centerY, NSString *label,
                         BOOL darkBackground, BOOL drawLabel) {
    NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:pathOrApp];
    if (icon != nil) {
        icon.size = NSMakeSize(kIconSize, kIconSize);
        NSRect rect = NSMakeRect(centerX - kIconSize / 2.0, centerY - kIconSize / 2.0,
                                 kIconSize, kIconSize);
        [icon drawInRect:rect
                fromRect:NSZeroRect
               operation:NSCompositingOperationSourceOver
                fraction:1.0
          respectFlipped:NO
                   hints:@{NSImageHintInterpolation: @(NSImageInterpolationHigh)}];
    }
    if (!drawLabel) { return; }

    NSColor *labelColor = darkBackground ? SRGB(1, 1, 1, 0.72) : SRGB(0.20, 0.25, 0.34, 0.75);
    DrawText(label, NSMakePoint(centerX - 90, centerY - kIconSize / 2.0 - 22.0), 11, NSFontWeightRegular, labelColor, 0.2,
             NSTextAlignmentCenter, 180);
}

static void DrawArrow(CGFloat x0, CGFloat x1, CGFloat y, NSColor *color, CGFloat lineWidth, BOOL dashed) {
    NSBezierPath *line = [NSBezierPath bezierPath];
    [line moveToPoint:NSMakePoint(x0, y)];
    [line lineToPoint:NSMakePoint(x1 - 12.0, y)];
    line.lineWidth = lineWidth;
    line.lineCapStyle = NSLineCapStyleRound;
    if (dashed) {
        CGFloat pattern[2] = {4.0, 5.0};
        [line setLineDash:pattern count:2 phase:0];
    }
    [color setStroke];
    [line stroke];

    NSBezierPath *head = [NSBezierPath bezierPath];
    [head moveToPoint:NSMakePoint(x1 - 13.0, y + 6.0)];
    [head lineToPoint:NSMakePoint(x1, y)];
    [head lineToPoint:NSMakePoint(x1 - 13.0, y - 6.0)];
    head.lineWidth = lineWidth;
    head.lineCapStyle = NSLineCapStyleRound;
    head.lineJoinStyle = NSLineJoinStyleRound;
    [head stroke];
}

static void DrawGlow(NSRect rect, NSColor *color) {
    // 用 CG 的径向渐变画，边缘是圆滑淡出的，不会留下矩形的硬边
    CGContextRef cg = [NSGraphicsContext currentContext].CGContext;
    NSColor *srgb = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
    if (srgb == nil) { return; }
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [srgb getRed:&r green:&g blue:&b alpha:&a];

    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGFloat startComponents[4] = {r, g, b, a};
    CGFloat endComponents[4] = {r, g, b, 0.0};
    CGColorRef startColor = CGColorCreate(space, startComponents);
    CGColorRef endColor = CGColorCreate(space, endComponents);
    CFArrayRef colors = (__bridge CFArrayRef)@[(__bridge id)startColor, (__bridge id)endColor];
    CGFloat locations[2] = {0.0, 1.0};
    CGGradientRef gradient = CGGradientCreateWithColors(space, colors, locations);

    CGPoint center = CGPointMake(NSMidX(rect), NSMidY(rect));
    CGFloat radius = MIN(NSWidth(rect), NSHeight(rect)) / 2.0;
    CGContextDrawRadialGradient(cg, gradient, center, 0, center, radius, 0);

    CGGradientRelease(gradient);
    CGColorRelease(startColor);
    CGColorRelease(endColor);
    CGColorSpaceRelease(space);
}

#pragma mark - 版本 1：深色液态玻璃

static void DrawGlass(void) {

    NSRect full = NSMakeRect(0, 0, kWidth, kHeight);
    NSGradient *base = [[NSGradient alloc] initWithColors:@[
        SRGB(0.043, 0.078, 0.145, 1.0),
        SRGB(0.075, 0.118, 0.208, 1.0),
        SRGB(0.045, 0.065, 0.125, 1.0)
    ]];
    [base drawInRect:full angle:-70];

    DrawGlow(NSMakeRect(-120, 220, 520, 420), SRGB(0.24, 0.72, 1.00, 0.38));
    DrawGlow(NSMakeRect(260, -60, 520, 460), SRGB(0.55, 0.36, 0.98, 0.34));
    DrawGlow(NSMakeRect(320, 260, 360, 320), SRGB(0.98, 0.44, 0.66, 0.20));

    NSColor *titleColor = SRGB(1, 1, 1, 0.97);
    NSColor *muted = SRGB(1, 1, 1, 0.62);

    DrawText(@"轻预览", NSMakePoint(46, 292), 38, NSFontWeightSemibold, titleColor, 2.0,
             NSTextAlignmentLeft, 400);
    DrawText(@"作者：尘小星w", NSMakePoint(48, 262), 13, NSFontWeightRegular, muted, 0.4,
             NSTextAlignmentLeft, 400);

    // 底部的开源说明，前面加一个小圆点做点缀
    NSBezierPath *dot = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(48, 31, 5, 5)];
    [SRGB(0.45, 0.80, 1.0, 0.85) setFill];
    [dot fill];
    DrawText(@"软件免费开源", NSMakePoint(62, 22), 12, NSFontWeightRegular,
             SRGB(1, 1, 1, 0.55), 0.6, NSTextAlignmentLeft, 300);

    DrawArrow(252, 352, 185, SRGB(1, 1, 1, 0.32), 1.6, NO);

}

#pragma mark - 版本 2：浅色磨砂

static void DrawFrosted(void) {

    NSRect full = NSMakeRect(0, 0, kWidth, kHeight);
    NSGradient *base = [[NSGradient alloc] initWithColors:@[
        SRGB(0.925, 0.952, 1.000, 1.0),
        SRGB(0.976, 0.984, 1.000, 1.0),
        SRGB(0.906, 0.941, 1.000, 1.0)
    ]];
    [base drawInRect:full angle:-70];

    DrawGlow(NSMakeRect(-100, 200, 480, 400), SRGB(0.42, 0.72, 1.00, 0.30));
    DrawGlow(NSMakeRect(280, -80, 500, 440), SRGB(0.66, 0.54, 0.98, 0.22));
    DrawGlow(NSMakeRect(300, 250, 360, 320), SRGB(1.00, 0.60, 0.76, 0.16));

    NSColor *ink = SRGB(0.09, 0.13, 0.22, 0.95);
    NSColor *muted = SRGB(0.28, 0.34, 0.45, 0.85);
    NSColor *soft = SRGB(0.36, 0.42, 0.52, 0.70);

    DrawText(@"轻预览", NSMakePoint(46, 292), 38, NSFontWeightSemibold, ink, 2.0,
             NSTextAlignmentLeft, 400);
    DrawText(@"作者：尘小星w", NSMakePoint(48, 262), 13, NSFontWeightRegular, muted, 0.4,
             NSTextAlignmentLeft, 400);

    NSBezierPath *dot = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(48, 31, 5, 5)];
    [SRGB(0.20, 0.52, 0.95, 0.80) setFill];
    [dot fill];
    DrawText(@"软件免费开源", NSMakePoint(62, 22), 12, NSFontWeightRegular, soft, 0.6,
             NSTextAlignmentLeft, 300);

    DrawArrow(252, 352, 185, SRGB(0.16, 0.22, 0.34, 0.30), 1.6, NO);

    // 四周一圈很淡的内描边，像一张磨砂卡片
    NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(full, 0.5, 0.5)];
    border.lineWidth = 1.0;
    [SRGB(1, 1, 1, 0.65) setStroke];
    [border stroke];

}

#pragma mark - 版本 3：极简墨色

static void DrawMinimal(void) {

    NSRect full = NSMakeRect(0, 0, kWidth, kHeight);
    NSGradient *base = [[NSGradient alloc] initWithStartingColor:SRGB(0.075, 0.082, 0.098, 1.0)
                                                    endingColor:SRGB(0.106, 0.114, 0.133, 1.0)];
    [base drawInRect:full angle:-90];

    NSColor *titleColor = SRGB(0.97, 0.97, 0.98, 1.0);
    NSColor *muted = SRGB(1, 1, 1, 0.55);

    // 居中的标题，字距拉开一点
    DrawText(@"轻预览", NSMakePoint(0, 300), 40, NSFontWeightLight, titleColor, 8.0,
             NSTextAlignmentCenter, kWidth);
    DrawText(@"作者：尘小星w", NSMakePoint(0, 268), 12.5, NSFontWeightRegular, muted, 1.0,
             NSTextAlignmentCenter, kWidth);

    // 标题下一条细分隔线
    NSBezierPath *rule = [NSBezierPath bezierPath];
    [rule moveToPoint:NSMakePoint(kWidth / 2 - 40, 258)];
    [rule lineToPoint:NSMakePoint(kWidth / 2 + 40, 258)];
    rule.lineWidth = 0.8;
    [SRGB(1, 1, 1, 0.22) setStroke];
    [rule stroke];

    DrawText(@"软件免费开源", NSMakePoint(0, 22), 11.5, NSFontWeightRegular,
             SRGB(1, 1, 1, 0.45), 2.0, NSTextAlignmentCenter, kWidth);

    // 虚线箭头，两端各一个小方块占位提示
    DrawArrow(258, 342, 185, SRGB(1, 1, 1, 0.28), 1.2, YES);
    NSBezierPath *leftMark = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(238, 181, 8, 8) xRadius:2 yRadius:2];
    NSBezierPath *rightMark = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(354, 181, 8, 8) xRadius:2 yRadius:2];
    [SRGB(1, 1, 1, 0.18) setFill];
    [leftMark fill];
    [rightMark fill];

    // 极细的外框
    NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(full, 0.5, 0.5)];
    border.lineWidth = 1.0;
    [SRGB(1, 1, 1, 0.06) setStroke];
    [border stroke];

}


#pragma mark - 最终版：浅色磨砂 + 居中文字

static const CGFloat kReadmeSlotX = 80.0;
static const CGFloat kReadmeSlotY = 320.0;

static void DrawFinal(void) {
    NSRect full = NSMakeRect(0, 0, kWidth, kHeight);
    NSGradient *base = [[NSGradient alloc] initWithColors:@[
        SRGB(0.925, 0.952, 1.000, 1.0),
        SRGB(0.976, 0.984, 1.000, 1.0),
        SRGB(0.906, 0.941, 1.000, 1.0)
    ]];
    [base drawInRect:full angle:-70];

    DrawGlow(NSMakeRect(-100, 190, 480, 400), SRGB(0.42, 0.72, 1.00, 0.28));
    DrawGlow(NSMakeRect(280, -80, 500, 440), SRGB(0.66, 0.54, 0.98, 0.20));
    DrawGlow(NSMakeRect(300, 250, 360, 320), SRGB(1.00, 0.60, 0.76, 0.14));

    NSColor *ink = SRGB(0.09, 0.13, 0.22, 0.95);
    NSColor *muted = SRGB(0.28, 0.34, 0.45, 0.85);

    DrawText(@"轻预览", NSMakePoint(0, 292), 38, NSFontWeightSemibold, ink, 3.0,
             NSTextAlignmentCenter, kWidth);
    DrawText(@"作者：尘小星w", NSMakePoint(0, 262), 13, NSFontWeightRegular, muted, 0.6,
             NSTextAlignmentCenter, kWidth);

    // 底部这行往上挪，避免贴着窗口下沿被裁掉
    DrawText(@"软件免费开源", NSMakePoint(0, 56), 12, NSFontWeightRegular,
             SRGB(0.36, 0.42, 0.52, 0.72), 1.2, NSTextAlignmentCenter, kWidth);

    DrawArrow(252, 352, 185, SRGB(0.16, 0.22, 0.34, 0.30), 1.6, NO);

    NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(full, 0.5, 0.5)];
    border.lineWidth = 1.0;
    [SRGB(1, 1, 1, 0.65) setStroke];
    [border stroke];
}

#pragma mark - 导出

static BOOL RenderVariant(NSInteger index, BOOL withIcons, NSString *path) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                    pixelsWide:(NSInteger)(kWidth * 2)
                                                                    pixelsHigh:(NSInteger)(kHeight * 2)
                                                                 bitsPerSample:8
                                                               samplesPerPixel:4
                                                                      hasAlpha:YES
                                                                      isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace
                                                                   bytesPerRow:0
                                                                  bitsPerPixel:0];
    rep.size = NSMakeSize(kWidth, kHeight);

    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    // rep.size 已经让 AppKit 按 2x 映射，这里不要再手动缩放

    switch (index) {
        case 0: DrawGlass(); break;
        case 1: DrawFrosted(); break;
        case 2: DrawMinimal(); break;
        default: DrawFinal(); break;
    }

    if (withIcons) {
        NSString *appPath = [[[NSFileManager defaultManager] currentDirectoryPath]
                             stringByAppendingPathComponent:@"build/轻预览.app"];
        if (![[NSFileManager defaultManager] fileExistsAtPath:appPath]) {
            appPath = @"/Applications/Preview.app";
        }
        BOOL darkBackground = (index == 0 || index == 2);
        DrawSlotIcon(appPath, kLeftSlotX, kIconSlotY, @"轻预览", darkBackground, YES);
        DrawSlotIcon(@"/Applications", kRightSlotX, kIconSlotY, @"应用程序", darkBackground, YES);
        if (index == 3) {
            NSString *readme = [[[NSFileManager defaultManager] currentDirectoryPath]
                                stringByAppendingPathComponent:@"support/第一次打开请看这里.txt"];
            DrawSlotIcon(readme, kReadmeSlotX, kReadmeSlotY, @"使用说明", NO, YES);
        }
    }

    [context flushGraphics];
    [NSGraphicsContext restoreGraphicsState];

    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [png writeToFile:path atomically:YES];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        NSString *outDir = (argc > 1) ? [NSString stringWithUTF8String:argv[1]] : @"./design/dmgbg";
        [[NSFileManager defaultManager] createDirectoryAtPath:outDir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];

        NSArray<NSString *> *names = @[@"方案1-液态玻璃.png", @"方案2-浅色磨砂.png",
                                       @"方案3-极简墨色.png", @"轻预览-DMG背景.png"];
        NSString *previewDir = [outDir stringByAppendingPathComponent:@"preview"];
        [[NSFileManager defaultManager] createDirectoryAtPath:previewDir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];

        for (NSInteger index = 0; index < names.count; index++) {
            NSString *path = [outDir stringByAppendingPathComponent:names[index]];
            if (!RenderVariant(index, NO, path)) {
                fprintf(stderr, "导出失败: %s\n", path.UTF8String);
                return 1;
            }
            NSString *previewPath = [previewDir stringByAppendingPathComponent:names[index]];
            if (!RenderVariant(index, YES, previewPath)) {
                fprintf(stderr, "导出失败: %s\n", previewPath.UTF8String);
                return 1;
            }
            printf("已生成 %s\n", path.UTF8String);
        }
    }
    return 0;
}
