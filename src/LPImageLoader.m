#import "LPImageLoader.h"
#import <ImageIO/ImageIO.h>

@interface LPImageBox : NSObject
@property (nonatomic, assign, readonly) CGImageRef image;
- (instancetype)initWithImage:(CGImageRef)image;
@end

@implementation LPImageBox
- (instancetype)initWithImage:(CGImageRef)image {
    if ((self = [super init])) { _image = CGImageRetain(image); }
    return self;
}
- (void)dealloc {
    if (_image) { CGImageRelease(_image); }
}
@end

@interface LPImageLoader ()
@property (nonatomic, strong) NSCache<NSString *, LPImageBox *> *cache;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<id> *> *pending;
@property (nonatomic, strong) NSLock *lock;
@end

@implementation LPImageLoader

- (instancetype)init {
    return [self initWithCacheLimit:12];
}

- (instancetype)initWithCacheLimit:(NSUInteger)limit {
    if ((self = [super init])) {
        _cache = [[NSCache alloc] init];
        _cache.countLimit = limit;
        _cache.totalCostLimit = 512 * 1024 * 1024;
        _queue = dispatch_queue_create("light-preview.decode", DISPATCH_QUEUE_CONCURRENT);
        _pending = [NSMutableDictionary dictionary];
        _lock = [[NSLock alloc] init];
    }
    return self;
}

- (CGImageRef)cachedImageForURL:(NSURL *)url {
    LPImageBox *box = [self.cache objectForKey:url.path];
    return box.image;
}

- (void)loadURL:(NSURL *)url completion:(void (^)(CGImageRef _Nullable))completion {
    CGImageRef hit = [self cachedImageForURL:url];
    if (hit) {
        completion(CGImageRetain(hit));
        return;
    }

    // 同一张图可能被“当前显示”和“相邻预取”同时请求：排队等同一个解码结果，
    // 不能把后来的回调丢掉，否则界面会停在上一张。
    NSString *key = url.path;
    id copied = [completion copy];
    [self.lock lock];
    NSMutableArray *waiters = self.pending[key];
    if (waiters != nil) {
        [waiters addObject:copied];
        [self.lock unlock];
        return;
    }
    self.pending[key] = [NSMutableArray arrayWithObject:copied];
    [self.lock unlock];

    dispatch_async(self.queue, ^{
        CGImageRef image = [LPImageLoader decodeImageAtURL:url];
        if (image) {
            LPImageBox *box = [[LPImageBox alloc] initWithImage:image];
            NSUInteger cost = CGImageGetBytesPerRow(image) * CGImageGetHeight(image);
            [self.cache setObject:box forKey:key cost:cost];
        }

        [self.lock lock];
        NSArray *blocks = self.pending[key];
        [self.pending removeObjectForKey:key];
        [self.lock unlock];

        dispatch_async(dispatch_get_main_queue(), ^{
            for (void (^block)(CGImageRef) in blocks) {
                block(image ? CGImageRetain(image) : NULL);
            }
            if (image) { CGImageRelease(image); }
        });
    });
}

- (void)prefetchURLs:(NSArray<NSURL *> *)urls {
    for (NSURL *url in urls) {
        if ([self cachedImageForURL:url] == NULL) {
            [self loadURL:url completion:^(CGImageRef _Nullable image) {
                if (image) { CGImageRelease(image); }
            }];
        }
    }
}

- (void)clearCache {
    [self.cache removeAllObjects];
}

#pragma mark - 解码

/// 用 ImageIO 解码：按 EXIF 方向摆正，并且把超大图降到 12000 像素以内。
+ (nullable CGImageRef)decodeImageAtURL:(NSURL *)url {
    NSDictionary *sourceOptions = @{(__bridge NSString *)kCGImageSourceShouldCache: @NO};
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, (__bridge CFDictionaryRef)sourceOptions);
    if (source == NULL) { return NULL; }
    if (CGImageSourceGetCount(source) == 0) {
        CFRelease(source);
        return NULL;
    }

    CGFloat longest = 0;
    NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    if ([props isKindOfClass:[NSDictionary class]]) {
        NSNumber *width = props[(__bridge NSString *)kCGImagePropertyPixelWidth];
        NSNumber *height = props[(__bridge NSString *)kCGImagePropertyPixelHeight];
        longest = MAX(width.doubleValue, height.doubleValue);
    }

    NSInteger limit = (longest > 12000) ? 12000 : (NSInteger)lround(longest);
    NSMutableDictionary *options = [@{
        (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES
    } mutableCopy];
    if (limit > 0) {
        options[(__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize] = @(limit);
    }

    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    if (image == NULL) {
        NSDictionary *fallback = @{(__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES};
        image = CGImageSourceCreateImageAtIndex(source, 0, (__bridge CFDictionaryRef)fallback);
    }
    CFRelease(source);
    return image;
}

@end
