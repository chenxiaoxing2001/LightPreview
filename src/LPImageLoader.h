#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// 一张（或一组动图帧）已解码的图片资源及其元数据。
@interface LPImageAsset : NSObject

@property (nonatomic, assign, readonly) CGImageRef image;
@property (nonatomic, copy, readonly, nullable) NSArray *frames;
@property (nonatomic, copy, readonly, nullable) NSArray<NSNumber *> *frameDurations;
@property (nonatomic, assign, readonly) NSTimeInterval totalDuration;
@property (nonatomic, assign, readonly) BOOL isAnimated;
@property (nonatomic, assign, readonly) NSUInteger frameCount;
@property (nonatomic, copy, readonly) NSDictionary<NSString *, id> *metadata;

- (instancetype)initWithImage:(CGImageRef)image
                       frames:(nullable NSArray *)frames
               frameDurations:(nullable NSArray<NSNumber *> *)frameDurations
                totalDuration:(NSTimeInterval)totalDuration
                   frameCount:(NSUInteger)frameCount
                     metadata:(nullable NSDictionary<NSString *, id> *)metadata;

@end

/// 后台解码图片并按「路径 + 修改时间 + 文件大小」缓存，前后切换时命中缓存就不会闪，
/// 外部覆盖同名文件后也会自动重新解码。
@interface LPImageLoader : NSObject

- (instancetype)initWithCacheLimit:(NSUInteger)limit NS_DESIGNATED_INITIALIZER;
- (instancetype)init;

+ (NSString *)cacheKeyForURL:(NSURL *)url;

/// 命中缓存直接返回（已 retain 或强引用对象本身）。
- (nullable LPImageAsset *)cachedAssetForURL:(NSURL *)url;

/// 主线程回调。
- (void)loadAssetForURL:(NSURL *)url completion:(void (^)(LPImageAsset * _Nullable asset))completion;

/// 预热相邻图片。
- (void)prefetchURLs:(NSArray<NSURL *> *)urls;

/// 异步生成底部缩略图条用的小图（主线程回调，image 已 +1）。
- (void)loadThumbnailForURL:(NSURL *)url
               maxPixelSize:(CGFloat)maxPixelSize
                 completion:(void (^)(CGImageRef _Nullable image))completion;

- (void)clearCache;

@end

NS_ASSUME_NONNULL_END
