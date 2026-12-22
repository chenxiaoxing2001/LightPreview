#import "LPImageLoader.h"
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const NSUInteger LPMaxAnimationFrames = 240;
static const NSInteger LPMaxStaticDimension = 12000;
static const NSInteger LPMaxAnimationDimension = 1600;

@implementation LPImageAsset

- (instancetype)initWithImage:(CGImageRef)image
                       frames:(nullable NSArray *)frames
               frameDurations:(nullable NSArray<NSNumber *> *)frameDurations
                totalDuration:(NSTimeInterval)totalDuration
                   frameCount:(NSUInteger)frameCount
                     metadata:(nullable NSDictionary<NSString *, id> *)metadata {
    if ((self = [super init])) {
        _image = CGImageRetain(image);
        _frames = [frames copy];
        _frameDurations = [frameDurations copy];
        _totalDuration = totalDuration;
        _frameCount = MAX(frameCount, 1);
        _isAnimated = (_frames.count > 1 && _totalDuration > 0.0);
        _metadata = [metadata copy] ?: @{};
    }
    return self;
}

- (void)dealloc {
    if (_image) {
        CGImageRelease(_image);
    }
}

- (NSUInteger)estimatedCost {
    if (self.isAnimated && self.frames.count > 0) {
        NSUInteger total = 0;
        for (id obj in self.frames) {
            CGImageRef frame = (__bridge CGImageRef)obj;
            total += CGImageGetBytesPerRow(frame) * CGImageGetHeight(frame);
        }
        return total;
    }
    return CGImageGetBytesPerRow(self.image) * CGImageGetHeight(self.image);
}

@end

@interface LPThumbBox : NSObject
@property (nonatomic, assign, readonly) CGImageRef image;
- (instancetype)initWithImage:(CGImageRef)image;
@end

@implementation LPThumbBox
- (instancetype)initWithImage:(CGImageRef)image {
    if ((self = [super init])) { _image = CGImageRetain(image); }
    return self;
}
- (void)dealloc {
    if (_image) { CGImageRelease(_image); }
}
@end

@interface LPImageLoader ()
@property (nonatomic, strong) NSCache<NSString *, LPImageAsset *> *cache;
@property (nonatomic, strong) NSCache<NSString *, LPThumbBox *> *thumbCache;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) dispatch_queue_t thumbQueue;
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
        // 常见的大照片解码后每张可能占 80–200 MB；要同时留住当前图、前后两张预取图和
        // 刚看过的几张，否则每翻几张就重新解码。上限随物理内存自适应，低内存机器仍从紧。
        unsigned long long physical = [NSProcessInfo processInfo].physicalMemory;
        unsigned long long byMemory = physical / 8;
        byMemory = MAX(byMemory, 384ULL * 1024 * 1024);
        byMemory = MIN(byMemory, 1024ULL * 1024 * 1024);
        _cache.totalCostLimit = (NSUInteger)byMemory;

        _thumbCache = [[NSCache alloc] init];
        _thumbCache.countLimit = 180;
        _thumbCache.totalCostLimit = 64 * 1024 * 1024;

        _queue = dispatch_queue_create("light-preview.decode", DISPATCH_QUEUE_CONCURRENT);
        _thumbQueue = dispatch_queue_create("light-preview.thumb", DISPATCH_QUEUE_CONCURRENT);
        _pending = [NSMutableDictionary dictionary];
        _lock = [[NSLock alloc] init];
    }
    return self;
}

+ (NSString *)cacheKeyForURL:(NSURL *)url {
    if (url == nil) { return @""; }
    NSString *path = [url URLByStandardizingPath].path ?: url.path ?: @"";
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    NSDate *mtime = attrs[NSFileModificationDate];
    NSNumber *size = attrs[NSFileSize];
    long long mtimeMs = mtime ? llround([mtime timeIntervalSince1970] * 1000.0) : 0;
    unsigned long long bytes = size ? size.unsignedLongLongValue : 0;
    return [NSString stringWithFormat:@"%@#%lld#%llu", path, mtimeMs, bytes];
}

- (nullable LPImageAsset *)cachedAssetForURL:(NSURL *)url {
    NSString *key = [LPImageLoader cacheKeyForURL:url];
    if (key.length == 0) { return nil; }
    return [self.cache objectForKey:key];
}

- (void)loadAssetForURL:(NSURL *)url completion:(void (^)(LPImageAsset * _Nullable))completion {
    NSString *key = [LPImageLoader cacheKeyForURL:url];
    LPImageAsset *hit = [self.cache objectForKey:key];
    if (hit) {
        completion(hit);
        return;
    }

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
        LPImageAsset *asset = [LPImageLoader decodeAssetAtURL:url];
        if (asset) {
            [self.cache setObject:asset forKey:key cost:[asset estimatedCost]];
        }

        [self.lock lock];
        NSArray *blocks = self.pending[key];
        [self.pending removeObjectForKey:key];
        [self.lock unlock];

        dispatch_async(dispatch_get_main_queue(), ^{
            for (void (^block)(LPImageAsset *) in blocks) {
                block(asset);
            }
        });
    });
}

- (void)prefetchURLs:(NSArray<NSURL *> *)urls {
    for (NSURL *url in urls) {
        if ([self cachedAssetForURL:url] == nil) {
            [self loadAssetForURL:url completion:^(LPImageAsset * _Nullable asset) {}];
        }
    }
}

- (void)loadThumbnailForURL:(NSURL *)url
               maxPixelSize:(CGFloat)maxPixelSize
                 completion:(void (^)(CGImageRef _Nullable))completion {
    NSString *baseKey = [LPImageLoader cacheKeyForURL:url];
    NSString *key = [NSString stringWithFormat:@"%@#t%ld", baseKey, (long)lround(maxPixelSize)];
    LPThumbBox *hit = [self.thumbCache objectForKey:key];
    if (hit) {
        completion(CGImageRetain(hit.image));
        return;
    }

    dispatch_async(self.thumbQueue, ^{
        CGImageRef thumb = [LPImageLoader decodeThumbnailAtURL:url maxPixelSize:maxPixelSize];
        if (thumb) {
            [self.thumbCache setObject:[[LPThumbBox alloc] initWithImage:thumb]
                                forKey:key
                                  cost:CGImageGetBytesPerRow(thumb) * CGImageGetHeight(thumb)];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(thumb);
        });
    });
}

- (void)clearCache {
    [self.cache removeAllObjects];
    [self.thumbCache removeAllObjects];
}

#pragma mark - 解码

+ (NSTimeInterval)frameDelayFromProperties:(NSDictionary *)props {
    NSTimeInterval delay = 0.0;
    if ([props isKindOfClass:[NSDictionary class]]) {
        NSDictionary *gif = props[(__bridge NSString *)kCGImagePropertyGIFDictionary];
        if ([gif isKindOfClass:[NSDictionary class]]) {
            NSNumber *unclamped = gif[(__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime];
            NSNumber *standard = gif[(__bridge NSString *)kCGImagePropertyGIFDelayTime];
            delay = (unclamped && unclamped.doubleValue > 0) ? unclamped.doubleValue : standard.doubleValue;
        }
        if (delay <= 0) {
            NSDictionary *webp = props[(__bridge NSString *)kCGImagePropertyWebPDictionary];
            if ([webp isKindOfClass:[NSDictionary class]]) {
                NSNumber *unclamped = webp[(__bridge NSString *)kCGImagePropertyWebPUnclampedDelayTime];
                NSNumber *standard = webp[(__bridge NSString *)kCGImagePropertyWebPDelayTime];
                delay = (unclamped && unclamped.doubleValue > 0) ? unclamped.doubleValue : standard.doubleValue;
            }
        }
        if (delay <= 0) {
            NSDictionary *png = props[(__bridge NSString *)kCGImagePropertyPNGDictionary];
            if ([png isKindOfClass:[NSDictionary class]]) {
                NSNumber *unclamped = png[(__bridge NSString *)kCGImagePropertyAPNGUnclampedDelayTime];
                NSNumber *standard = png[(__bridge NSString *)kCGImagePropertyAPNGDelayTime];
                delay = (unclamped && unclamped.doubleValue > 0) ? unclamped.doubleValue : standard.doubleValue;
            }
        }
    }
    if (delay < 0.02) {
        delay = 0.1;
    }
    return delay;
}

+ (nullable NSString *)typeIdentifierHintForURL:(NSURL *)url {
    NSString *ext = url.pathExtension.lowercaseString;
    if (ext.length == 0) { return nil; }
    static NSDictionary<NSString *, NSString *> *hints = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        hints = @{
            @"png": @"public.png",
            @"apng": @"public.png",
            @"jpg": @"public.jpeg",
            @"jpeg": @"public.jpeg",
            @"jpe": @"public.jpeg",
            @"jfif": @"public.jpeg",
            @"gif": @"com.compuserve.gif",
            @"heic": @"public.heic",
            @"heif": @"public.heif",
            @"tif": @"public.tiff",
            @"tiff": @"public.tiff",
            @"bmp": @"com.microsoft.bmp",
            @"webp": @"org.webmproject.webp",
            @"avif": @"public.avif",
            @"ico": @"com.microsoft.ico"
        };
    });
    return hints[ext];
}

+ (nullable CGImageRef)decodeThumbnailAtURL:(NSURL *)url maxPixelSize:(CGFloat)maxPixelSize {
    NSMutableDictionary *sourceOptions = [@{(__bridge NSString *)kCGImageSourceShouldCache: @NO} mutableCopy];
    NSString *hint = [LPImageLoader typeIdentifierHintForURL:url];
    if (hint != nil) {
        sourceOptions[(__bridge NSString *)kCGImageSourceTypeIdentifierHint] = hint;
    }
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, (__bridge CFDictionaryRef)sourceOptions);
    if (source == NULL) { return NULL; }
    if (CGImageSourceGetCount(source) == 0) {
        CFRelease(source);
        return NULL;
    }
    NSDictionary *options = @{
        (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES,
        (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(MAX((NSInteger)lround(maxPixelSize), 64))
    };
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    return image;
}

+ (NSDictionary<NSString *, id> *)extractMetadataFromSource:(CGImageSourceRef)source
                                                        url:(NSURL *)url
                                                 frameCount:(NSUInteger)frameCount
                                                      props:(NSDictionary *)props {
    NSMutableDictionary<NSString *, id> *meta = [NSMutableDictionary dictionary];
    meta[@"fileName"] = url.lastPathComponent ?: @"";

    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:NULL];
    if (attrs[NSFileSize]) {
        meta[@"fileSize"] = attrs[NSFileSize];
    }
    if (attrs[NSFileModificationDate]) {
        meta[@"modifiedDate"] = attrs[NSFileModificationDate];
    }

    CFStringRef uti = CGImageSourceGetType(source);
    if (uti) {
        NSString *utiStr = (__bridge NSString *)uti;
        meta[@"uti"] = utiStr;
        UTType *type = [UTType typeWithIdentifier:utiStr];
        if (type.localizedDescription.length > 0) {
            meta[@"format"] = type.localizedDescription;
        } else {
            meta[@"format"] = url.pathExtension.uppercaseString ?: utiStr;
        }
    } else if (url.pathExtension.length > 0) {
        meta[@"format"] = url.pathExtension.uppercaseString;
    }

    meta[@"frameCount"] = @(frameCount);

    if ([props isKindOfClass:[NSDictionary class]]) {
        if (props[(__bridge NSString *)kCGImagePropertyPixelWidth]) {
            meta[@"pixelWidth"] = props[(__bridge NSString *)kCGImagePropertyPixelWidth];
        }
        if (props[(__bridge NSString *)kCGImagePropertyPixelHeight]) {
            meta[@"pixelHeight"] = props[(__bridge NSString *)kCGImagePropertyPixelHeight];
        }
        if (props[(__bridge NSString *)kCGImagePropertyDPIWidth]) {
            meta[@"dpiWidth"] = props[(__bridge NSString *)kCGImagePropertyDPIWidth];
        }
        if (props[(__bridge NSString *)kCGImagePropertyDPIHeight]) {
            meta[@"dpiHeight"] = props[(__bridge NSString *)kCGImagePropertyDPIHeight];
        }
        if (props[(__bridge NSString *)kCGImagePropertyColorModel]) {
            meta[@"colorModel"] = props[(__bridge NSString *)kCGImagePropertyColorModel];
        }
        if (props[(__bridge NSString *)kCGImagePropertyProfileName]) {
            meta[@"profileName"] = props[(__bridge NSString *)kCGImagePropertyProfileName];
        }
        if (props[(__bridge NSString *)kCGImagePropertyDepth]) {
            meta[@"bitDepth"] = props[(__bridge NSString *)kCGImagePropertyDepth];
        }
        if (props[(__bridge NSString *)kCGImagePropertyOrientation]) {
            meta[@"orientation"] = props[(__bridge NSString *)kCGImagePropertyOrientation];
        }

        NSDictionary *tiff = props[(__bridge NSString *)kCGImagePropertyTIFFDictionary];
        if ([tiff isKindOfClass:[NSDictionary class]]) {
            NSString *make = tiff[(__bridge NSString *)kCGImagePropertyTIFFMake];
            NSString *model = tiff[(__bridge NSString *)kCGImagePropertyTIFFModel];
            if (model.length > 0) {
                meta[@"camera"] = (make.length > 0 && ![model hasPrefix:make])
                    ? [NSString stringWithFormat:@"%@ %@", make, model]
                    : model;
            }
        }

        NSDictionary *exif = props[(__bridge NSString *)kCGImagePropertyExifDictionary];
        if ([exif isKindOfClass:[NSDictionary class]]) {
            if (exif[(__bridge NSString *)kCGImagePropertyExifLensModel]) {
                meta[@"lens"] = exif[(__bridge NSString *)kCGImagePropertyExifLensModel];
            }
            if (exif[(__bridge NSString *)kCGImagePropertyExifFNumber]) {
                meta[@"fNumber"] = exif[(__bridge NSString *)kCGImagePropertyExifFNumber];
            }
            if (exif[(__bridge NSString *)kCGImagePropertyExifExposureTime]) {
                meta[@"exposureTime"] = exif[(__bridge NSString *)kCGImagePropertyExifExposureTime];
            }
            if (exif[(__bridge NSString *)kCGImagePropertyExifISOSpeedRatings]) {
                NSArray *isoArr = exif[(__bridge NSString *)kCGImagePropertyExifISOSpeedRatings];
                if ([isoArr isKindOfClass:[NSArray class]] && isoArr.count > 0) {
                    meta[@"iso"] = isoArr.firstObject;
                }
            }
            if (exif[(__bridge NSString *)kCGImagePropertyExifFocalLength]) {
                meta[@"focalLength"] = exif[(__bridge NSString *)kCGImagePropertyExifFocalLength];
            }
            if (exif[(__bridge NSString *)kCGImagePropertyExifDateTimeOriginal]) {
                meta[@"dateTimeOriginal"] = exif[(__bridge NSString *)kCGImagePropertyExifDateTimeOriginal];
            }
        }
    }

    return meta;
}

/// 用 ImageIO 解码：支持 .jfif、EXIF 摆正、元数据提取，以及 GIF/WebP/APNG 动图帧序列。
+ (nullable LPImageAsset *)decodeAssetAtURL:(NSURL *)url {
    NSMutableDictionary *sourceOptions = [@{(__bridge NSString *)kCGImageSourceShouldCache: @NO} mutableCopy];
    NSString *hint = [LPImageLoader typeIdentifierHintForURL:url];
    if (hint != nil) {
        sourceOptions[(__bridge NSString *)kCGImageSourceTypeIdentifierHint] = hint;
    }
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, (__bridge CFDictionaryRef)sourceOptions);
    if (source == NULL) { return nil; }

    size_t count = CGImageSourceGetCount(source);
    if (count == 0) {
        CFRelease(source);
        return nil;
    }

    CGFloat longest = 0;
    NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    if ([props isKindOfClass:[NSDictionary class]]) {
        NSNumber *width = props[(__bridge NSString *)kCGImagePropertyPixelWidth];
        NSNumber *height = props[(__bridge NSString *)kCGImagePropertyPixelHeight];
        longest = MAX(width.doubleValue, height.doubleValue);
    }

    NSDictionary<NSString *, id> *metadata = [LPImageLoader extractMetadataFromSource:source
                                                                                  url:url
                                                                           frameCount:count
                                                                                props:props];

    // 检查是否为多帧动图（GIF / WebP / APNG 等）
    BOOL tryAnimated = (count > 1);
    if (tryAnimated) {
        size_t decodedLimit = MIN(count, (size_t)LPMaxAnimationFrames);
        NSInteger animLimit = (longest > LPMaxAnimationDimension) ? LPMaxAnimationDimension : (NSInteger)lround(longest);
        NSMutableDictionary *frameOptions = [@{
            (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
            (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
            (__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES
        } mutableCopy];
        if (animLimit > 0) {
            frameOptions[(__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize] = @(animLimit);
        }

        NSMutableArray *frames = [NSMutableArray arrayWithCapacity:decodedLimit];
        NSMutableArray<NSNumber *> *durations = [NSMutableArray arrayWithCapacity:decodedLimit];
        NSTimeInterval total = 0.0;

        for (size_t i = 0; i < decodedLimit; i++) {
            CGImageRef frame = CGImageSourceCreateThumbnailAtIndex(source, i, (__bridge CFDictionaryRef)frameOptions);
            if (frame == NULL) {
                frame = CGImageSourceCreateImageAtIndex(source, i, NULL);
            }
            if (frame == NULL) { continue; }
            NSDictionary *frameProps = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, i, NULL));
            NSTimeInterval delay = [LPImageLoader frameDelayFromProperties:frameProps];
            [frames addObject:(__bridge id)frame];
            [durations addObject:@(delay)];
            total += delay;
            CGImageRelease(frame);
        }

        if (frames.count > 1) {
            CGImageRef first = (__bridge CGImageRef)frames.firstObject;
            LPImageAsset *asset = [[LPImageAsset alloc] initWithImage:first
                                                               frames:frames
                                                       frameDurations:durations
                                                        totalDuration:total
                                                           frameCount:count
                                                             metadata:metadata];
            CFRelease(source);
            return asset;
        }
    }

    NSInteger limit = (longest > LPMaxStaticDimension) ? LPMaxStaticDimension : (NSInteger)lround(longest);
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

    if (image == NULL) { return nil; }
    LPImageAsset *asset = [[LPImageAsset alloc] initWithImage:image
                                                       frames:nil
                                               frameDurations:nil
                                                totalDuration:0.0
                                                   frameCount:count
                                                     metadata:metadata];
    CGImageRelease(image);
    return asset;
}

@end
