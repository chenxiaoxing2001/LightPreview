// 小工具：按左上角坐标裁剪 PNG，便于放大检查界面细节。
//   crop <in.png> <out.png> <x> <y> <w> <h>
#import <Cocoa/Cocoa.h>

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 7) { fprintf(stderr, "用法: crop in.png out.png x y w h\n"); return 2; }
        NSImage *image = [[NSImage alloc] initWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        if (image == nil) { return 1; }
        CGImageRef source = [image CGImageForProposedRect:NULL context:nil hints:nil];
        if (source == NULL) { return 1; }
        CGRect rect = CGRectMake(atof(argv[3]), atof(argv[4]), atof(argv[5]), atof(argv[6]));
        CGRect bounds = CGRectMake(0, 0, CGImageGetWidth(source), CGImageGetHeight(source));
        rect = CGRectIntersection(rect, bounds);
        CGImageRef cropped = CGImageCreateWithImageInRect(source, rect);
        if (cropped == NULL) { return 1; }
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:cropped];
        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:[NSString stringWithUTF8String:argv[2]] atomically:YES];
        printf("裁剪 %.0fx%.0f → %s\n", rect.size.width, rect.size.height, argv[2]);
        CGImageRelease(cropped);
    }
    return 0;
}
