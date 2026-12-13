#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// 把一张图片做成打印任务：一张纸、按图片自身的 DPI 取尺寸，
/// 超过纸张就等比缩到能放下，并且居中。
@interface LPImagePrinter : NSObject

+ (NSPrintOperation *)operationForImage:(CGImageRef)image sourceURL:(nullable NSURL *)url;

/// 图片在纸上的“自然尺寸”（点）。优先读文件里的 DPI，读不到按 72dpi。
+ (NSSize)printedPointSizeForImage:(CGImageRef)image sourceURL:(nullable NSURL *)url;

@end

NS_ASSUME_NONNULL_END
