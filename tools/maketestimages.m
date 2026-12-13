// 生成几张测试图（尺寸/比例各不相同），用于验证适配与切换。
#import <Cocoa/Cocoa.h>

static void LPWritePNG(NSBitmapImageRep *rep, NSString *path) {
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    [png writeToFile:path atomically:YES];
}

static NSBitmapImageRep *LPMakeImage(NSSize size,
                                     NSColor *top,
                                     NSColor *bottom,
                                     NSString *label,
                                     BOOL transparent) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                    pixelsWide:(NSInteger)size.width
                                                                    pixelsHigh:(NSInteger)size.height
                                                                 bitsPerSample:8
                                                               samplesPerPixel:4
                                                                      hasAlpha:YES
                                                                      isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace
                                                                   bytesPerRow:0
                                                                  bitsPerPixel:0];
    rep.size = size;
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];

    NSRect rect = NSMakeRect(0, 0, size.width, size.height);
    if (transparent) {
        [[NSColor clearColor] setFill];
        NSRectFill(rect);
        NSRect inner = NSInsetRect(rect, size.width * 0.12, size.height * 0.12);
        NSBezierPath *rounded = [NSBezierPath bezierPathWithRoundedRect:inner
                                                                xRadius:size.width * 0.06
                                                                yRadius:size.width * 0.06];
        [[[NSGradient alloc] initWithStartingColor:top endingColor:bottom] drawInBezierPath:rounded angle:-90];
    } else {
        [[[NSGradient alloc] initWithStartingColor:top endingColor:bottom] drawInRect:rect angle:-90];
    }

    NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
    paragraph.alignment = NSTextAlignmentCenter;
    NSDictionary *attributes = @{
        NSFontAttributeName: [NSFont boldSystemFontOfSize:MIN(size.width, size.height) * 0.42],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:1.0 alpha:0.92],
        NSParagraphStyleAttributeName: paragraph
    };
    NSSize textSize = [label sizeWithAttributes:attributes];
    [label drawInRect:NSMakeRect(0, (size.height - textSize.height) / 2, size.width, textSize.height)
       withAttributes:attributes];

    [ctx flushGraphics];
    [NSGraphicsContext restoreGraphicsState];
    return rep;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *outDir = (argc > 1) ? [NSString stringWithUTF8String:argv[1]] : @"./samples";
        [[NSFileManager defaultManager] createDirectoryAtPath:outDir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];

        LPWritePNG(LPMakeImage(NSMakeSize(1600, 1200), [NSColor systemBlueColor],
                               [NSColor colorWithSRGBRed:0.05 green:0.15 blue:0.45 alpha:1],
                               @"1", NO),
                   [outDir stringByAppendingPathComponent:@"01-横图-blue.png"]);

        LPWritePNG(LPMakeImage(NSMakeSize(1200, 1600), [NSColor systemGreenColor],
                               [NSColor colorWithSRGBRed:0.03 green:0.28 blue:0.15 alpha:1],
                               @"2", NO),
                   [outDir stringByAppendingPathComponent:@"02-竖图-green.png"]);

        LPWritePNG(LPMakeImage(NSMakeSize(2400, 800), [NSColor systemOrangeColor],
                               [NSColor colorWithSRGBRed:0.45 green:0.18 blue:0.02 alpha:1],
                               @"3", NO),
                   [outDir stringByAppendingPathComponent:@"03-长条-orange.png"]);

        LPWritePNG(LPMakeImage(NSMakeSize(800, 800), [NSColor systemPurpleColor],
                               [NSColor colorWithSRGBRed:0.25 green:0.05 blue:0.35 alpha:1],
                               @"4", NO),
                   [outDir stringByAppendingPathComponent:@"04-小图-purple.png"]);

        LPWritePNG(LPMakeImage(NSMakeSize(3000, 2000), [NSColor systemRedColor],
                               [NSColor colorWithSRGBRed:0.40 green:0.03 blue:0.06 alpha:1],
                               @"5", NO),
                   [outDir stringByAppendingPathComponent:@"05-大图-red.png"]);

        LPWritePNG(LPMakeImage(NSMakeSize(1000, 700), [NSColor systemTealColor],
                               [NSColor colorWithSRGBRed:0.02 green:0.25 blue:0.28 alpha:1],
                               @"6", YES),
                   [outDir stringByAppendingPathComponent:@"06-透明-teal.png"]);

        printf("测试图已生成: %s\n", outDir.UTF8String);
    }
    return 0;
}
