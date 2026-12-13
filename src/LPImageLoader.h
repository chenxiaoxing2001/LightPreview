#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// 后台解码图片并按 URL 缓存，前后切换时命中缓存就不会闪。
@interface LPImageLoader : NSObject

- (instancetype)initWithCacheLimit:(NSUInteger)limit NS_DESIGNATED_INITIALIZER;
- (instancetype)init;

/// 命中缓存直接返回（不转移所有权）。
- (nullable CGImageRef)cachedImageForURL:(NSURL *)url CF_RETURNS_NOT_RETAINED;

/// 主线程回调；image 已 +1，调用者负责 CGImageRelease。
- (void)loadURL:(NSURL *)url completion:(void (^)(CGImageRef _Nullable image))completion;

/// 预热相邻图片。
- (void)prefetchURLs:(NSArray<NSURL *> *)urls;

- (void)clearCache;

@end

NS_ASSUME_NONNULL_END
