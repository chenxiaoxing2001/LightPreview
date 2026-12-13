// 找出图片某个横向区间里"有字"的行范围，用来量工具栏的垂直位置。
//   rows <in.png> <x0> <x1> <y0> <y1>
#import <Cocoa/Cocoa.h>

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 6) { return 2; }
        NSImage *image = [[NSImage alloc] initWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        CGImageRef cg = [image CGImageForProposedRect:NULL context:nil hints:nil];
        if (cg == NULL) { return 1; }

        NSInteger w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:cg];
        NSInteger x0 = atoi(argv[2]), x1 = atoi(argv[3]), y0 = atoi(argv[4]), y1 = atoi(argv[5]);
        x1 = MIN(x1, w); y1 = MIN(y1, h);

        NSInteger minRow = -1, maxRow = -1;
        for (NSInteger y = y0; y < y1; y++) {
            BOOL ink = NO;
            for (NSInteger x = x0; x < x1; x += 2) {
                NSColor *color = [[rep colorAtX:x y:y] colorUsingColorSpace:[NSColorSpace sRGBColorSpace]];
                if (color == nil) { continue; }
                CGFloat lum = 0.2126 * color.redComponent + 0.7152 * color.greenComponent + 0.0722 * color.blueComponent;
                if (lum > 0.45) { ink = YES; break; }
            }
            if (ink) {
                if (minRow < 0) { minRow = y; }
                maxRow = y;
            }
        }
        printf("x[%ld,%ld] 有内容的行: %ld..%ld（中心 %.1f）\n",
               (long)x0, (long)x1, (long)minRow, (long)maxRow,
               minRow < 0 ? -1.0 : (minRow + maxRow) / 2.0);
    }
    return 0;
}
