// 生成 App 图标（.iconset）。用 clang 编译后直接运行，不需要 Xcode。
#import <Cocoa/Cocoa.h>

static NSColor *LPRGB(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [NSColor colorWithSRGBRed:r green:g blue:b alpha:a];
}

static void LPDrawChevron(NSPoint center, CGFloat height, CGFloat width, BOOL forward, NSColor *color) {
    NSBezierPath *path = [NSBezierPath bezierPath];
    NSPoint tip = NSMakePoint(center.x + (forward ? width / 2 : -width / 2), center.y);
    NSPoint back = NSMakePoint(center.x - (forward ? width / 2 : -width / 2), center.y);
    [path moveToPoint:NSMakePoint(back.x, center.y + height / 2)];
    [path lineToPoint:tip];
    [path lineToPoint:NSMakePoint(back.x, center.y - height / 2)];
    path.lineWidth = MAX(width * 0.34, 0.6);
    path.lineCapStyle = NSLineCapStyleRound;
    path.lineJoinStyle = NSLineJoinStyleRound;
    [color setStroke];
    [path stroke];
}

static void LPDrawIcon(CGFloat S) {
    [[NSColor clearColor] setFill];
    NSRectFill(NSMakeRect(0, 0, S, S));

    // 底板
    NSRect plate = NSMakeRect(S * 0.055, S * 0.055, S * 0.89, S * 0.89);
    NSBezierPath *platePath = [NSBezierPath bezierPathWithRoundedRect:plate
                                                             xRadius:S * 0.198
                                                             yRadius:S * 0.198];
    NSShadow *plateShadow = [[NSShadow alloc] init];
    plateShadow.shadowColor = [[NSColor blackColor] colorWithAlphaComponent:0.25];
    plateShadow.shadowBlurRadius = S * 0.035;
    plateShadow.shadowOffset = NSMakeSize(0, -S * 0.014);
    [plateShadow set];

    NSGradient *background = [[NSGradient alloc] initWithStartingColor:LPRGB(0.42, 0.69, 1.0, 1.0)
                                                          endingColor:LPRGB(0.10, 0.38, 0.88, 1.0)];
    [background drawInBezierPath:platePath angle:-90];
    [[[NSShadow alloc] init] set];

    // 后面那张照片（倾斜）
    [NSGraphicsContext saveGraphicsState];
    NSPoint pivot = NSMakePoint(S * 0.5, S * 0.5);
    NSAffineTransform *transform = [NSAffineTransform transform];
    [transform translateXBy:pivot.x yBy:pivot.y];
    [transform rotateByDegrees:10];
    [transform translateXBy:-pivot.x yBy:-pivot.y];
    [transform concat];
    NSRect backCard = NSMakeRect(S * 0.215, S * 0.245, S * 0.52, S * 0.50);
    [LPRGB(1, 1, 1, 0.45) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:backCard xRadius:S * 0.045 yRadius:S * 0.045] fill];
    [NSGraphicsContext restoreGraphicsState];

    // 前面那张照片
    NSRect card = NSMakeRect(S * 0.245, S * 0.235, S * 0.51, S * 0.51);
    NSBezierPath *cardPath = [NSBezierPath bezierPathWithRoundedRect:card
                                                            xRadius:S * 0.05
                                                            yRadius:S * 0.05];
    NSShadow *cardShadow = [[NSShadow alloc] init];
    cardShadow.shadowColor = [[NSColor blackColor] colorWithAlphaComponent:0.22];
    cardShadow.shadowBlurRadius = S * 0.03;
    cardShadow.shadowOffset = NSMakeSize(0, -S * 0.012);
    [cardShadow set];
    [[NSColor whiteColor] setFill];
    [cardPath fill];
    [[[NSShadow alloc] init] set];

    // 照片画面
    NSRect photo = NSInsetRect(card, S * 0.042, S * 0.042);
    NSBezierPath *photoPath = [NSBezierPath bezierPathWithRoundedRect:photo
                                                             xRadius:S * 0.028
                                                             yRadius:S * 0.028];
    [LPRGB(0.86, 0.94, 1.0, 1.0) setFill];
    [photoPath fill];

    [NSGraphicsContext saveGraphicsState];
    [photoPath addClip];

    NSGradient *sky = [[NSGradient alloc] initWithStartingColor:LPRGB(0.58, 0.80, 1.0, 1.0)
                                                   endingColor:LPRGB(0.90, 0.96, 1.0, 1.0)];
    [sky drawInRect:photo angle:-90];

    CGFloat sunD = S * 0.095;
    NSRect sunRect = NSMakeRect(NSMaxX(photo) - sunD - S * 0.045,
                                NSMaxY(photo) - sunD - S * 0.045,
                                sunD, sunD);
    [LPRGB(1.0, 0.77, 0.28, 1.0) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:sunRect] fill];

    NSBezierPath *mountains = [NSBezierPath bezierPath];
    [mountains moveToPoint:NSMakePoint(NSMinX(photo), NSMinY(photo))];
    [mountains lineToPoint:NSMakePoint(NSMinX(photo) + NSWidth(photo) * 0.36, NSMinY(photo) + NSHeight(photo) * 0.60)];
    [mountains lineToPoint:NSMakePoint(NSMinX(photo) + NSWidth(photo) * 0.57, NSMinY(photo) + NSHeight(photo) * 0.32)];
    [mountains lineToPoint:NSMakePoint(NSMinX(photo) + NSWidth(photo) * 0.77, NSMinY(photo) + NSHeight(photo) * 0.56)];
    [mountains lineToPoint:NSMakePoint(NSMaxX(photo), NSMinY(photo) + NSHeight(photo) * 0.24)];
    [mountains lineToPoint:NSMakePoint(NSMaxX(photo), NSMinY(photo))];
    [mountains closePath];
    [LPRGB(0.33, 0.60, 0.90, 1.0) setFill];
    [mountains fill];
    [NSGraphicsContext restoreGraphicsState];

    // 左右箭头，提示“翻看”
    LPDrawChevron(NSMakePoint(S * 0.135, S * 0.50), S * 0.19, S * 0.085, NO, LPRGB(1, 1, 1, 0.95));
    LPDrawChevron(NSMakePoint(S * 0.865, S * 0.50), S * 0.19, S * 0.085, YES, LPRGB(1, 1, 1, 0.95));
}

static NSBitmapImageRep *LPRenderIcon(NSInteger pixels) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                    pixelsWide:pixels
                                                                    pixelsHigh:pixels
                                                                 bitsPerSample:8
                                                               samplesPerPixel:4
                                                                      hasAlpha:YES
                                                                      isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace
                                                                   bytesPerRow:0
                                                                  bitsPerPixel:0];
    rep.size = NSMakeSize(pixels, pixels);

    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];
    LPDrawIcon((CGFloat)pixels);
    [context flushGraphics];
    [NSGraphicsContext restoreGraphicsState];
    return rep;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        NSString *outDir = (argc > 1) ? [NSString stringWithUTF8String:argv[1]] : @"./AppIcon.iconset";
        [[NSFileManager defaultManager] createDirectoryAtPath:outDir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];

        NSArray<NSArray *> *specs = @[
            @[@"icon_16x16.png", @16],
            @[@"icon_16x16@2x.png", @32],
            @[@"icon_32x32.png", @32],
            @[@"icon_32x32@2x.png", @64],
            @[@"icon_128x128.png", @128],
            @[@"icon_128x128@2x.png", @256],
            @[@"icon_256x256.png", @256],
            @[@"icon_256x256@2x.png", @512],
            @[@"icon_512x512.png", @512],
            @[@"icon_512x512@2x.png", @1024]
        ];

        for (NSArray *spec in specs) {
            NSString *name = spec[0];
            NSInteger size = [spec[1] integerValue];
            NSBitmapImageRep *rep = LPRenderIcon(size);
            NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
            if (png == nil) {
                fprintf(stderr, "渲染失败: %s\n", name.UTF8String);
                return 1;
            }
            [png writeToFile:[outDir stringByAppendingPathComponent:name] atomically:YES];
        }

        printf("iconset 已生成: %s\n", outDir.UTF8String);
    }
    return 0;
}
