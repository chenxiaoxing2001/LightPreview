#import "LPImagePrinter.h"

#import <ImageIO/ImageIO.h>

static const CGFloat LPDefaultDPI = 72.0;

@interface LPPrintImageView : NSView
@property (nonatomic, strong) NSImage *image;
@end

@implementation LPPrintImageView

- (BOOL)isFlipped { return NO; }

- (void)drawRect:(NSRect)dirtyRect {
    // 打印机不认透明——先铺白纸，再按比例画图。
    [[NSColor whiteColor] setFill];
    NSRectFill(self.bounds);

    if (self.image == nil) { return; }
    [self.image drawInRect:self.bounds
                  fromRect:NSZeroRect
                 operation:NSCompositingOperationSourceOver
                  fraction:1.0
            respectFlipped:NO
                     hints:@{NSImageHintInterpolation: @(NSImageInterpolationHigh)}];
}

@end

@implementation LPImagePrinter

+ (NSSize)printedPointSizeForImage:(CGImageRef)image sourceURL:(NSURL *)url {
    CGFloat pixelWidth = (CGFloat)CGImageGetWidth(image);
    CGFloat pixelHeight = (CGFloat)CGImageGetHeight(image);
    if (pixelWidth < 1 || pixelHeight < 1) { return NSMakeSize(1, 1); }

    CGFloat dpiX = LPDefaultDPI;
    CGFloat dpiY = LPDefaultDPI;

    if (url != nil) {
        CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
        if (source != NULL) {
            NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
            if ([props isKindOfClass:[NSDictionary class]]) {
                NSNumber *widthDPI = props[(__bridge NSString *)kCGImagePropertyDPIWidth];
                NSNumber *heightDPI = props[(__bridge NSString *)kCGImagePropertyDPIHeight];
                if (widthDPI.doubleValue > 1.0) { dpiX = widthDPI.doubleValue; }
                if (heightDPI.doubleValue > 1.0) { dpiY = heightDPI.doubleValue; }
            }
            CFRelease(source);
        }
    }

    CGFloat pointWidth = pixelWidth * LPDefaultDPI / dpiX;
    CGFloat pointHeight = pixelHeight * LPDefaultDPI / dpiY;
    return NSMakeSize(MAX(pointWidth, 1.0), MAX(pointHeight, 1.0));
}

+ (NSPrintOperation *)operationForImage:(CGImageRef)image sourceURL:(NSURL *)url {
    NSSize pointSize = [self printedPointSizeForImage:image sourceURL:url];

    LPPrintImageView *view = [[LPPrintImageView alloc] initWithFrame:NSMakeRect(0, 0, pointSize.width, pointSize.height)];
    view.image = [[NSImage alloc] initWithCGImage:image size:pointSize];

    NSPrintInfo *printInfo = [[NSPrintInfo sharedPrintInfo] copy];
    // 一张纸：内容比纸张大就缩小到放得下，比纸张小就按原尺寸居中。
    printInfo.horizontalPagination = NSPrintingPaginationModeFit;
    printInfo.verticalPagination = NSPrintingPaginationModeFit;
    printInfo.horizontallyCentered = YES;
    printInfo.verticallyCentered = YES;

    NSPrintOperation *operation = [NSPrintOperation printOperationWithView:view printInfo:printInfo];
    operation.showsPrintPanel = YES;
    operation.showsProgressPanel = YES;
    return operation;
}

@end
