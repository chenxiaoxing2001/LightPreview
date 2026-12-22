#import "LPImageSet.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *const LPLastFolderKey = @"LightPreviewLastFolder";

@interface LPImageSet ()
@property (nonatomic, copy, readwrite) NSArray<NSURL *> *files;
@property (nonatomic, assign, readwrite) NSInteger index;
@end

@implementation LPImageSet

- (NSURL *)currentURL {
    if (self.index < 0 || self.index >= (NSInteger)self.files.count) { return nil; }
    return self.files[(NSUInteger)self.index];
}

- (BOOL)canStep {
    return self.files.count > 1;
}

- (NSInteger)count {
    return (NSInteger)self.files.count;
}

- (BOOL)openURL:(NSURL *)url {
    BOOL isDirectory = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&isDirectory]) {
        return NO;
    }

    NSURL *folder = isDirectory ? url : [url URLByDeletingLastPathComponent];
    NSArray<NSURL *> *found = [LPImageSet imagesInFolder:folder];

    if (found.count == 0) {
        if (isDirectory || ![LPImageSet isImageURL:url]) { return NO; }
        self.files = @[[url URLByStandardizingPath]];
        self.index = 0;
        [self rememberFolder:folder];
        return YES;
    }

    self.files = found;
    if (isDirectory) {
        self.index = 0;
    } else {
        NSURL *target = [url URLByStandardizingPath];
        NSUInteger matched = [found indexOfObjectPassingTest:^BOOL(NSURL *candidate, NSUInteger idx, BOOL *stop) {
            return [[candidate URLByStandardizingPath].path isEqualToString:target.path];
        }];
        self.index = (matched == NSNotFound) ? 0 : (NSInteger)matched;
    }
    [self rememberFolder:folder];
    return YES;
}

- (BOOL)openURLs:(NSArray<NSURL *> *)urls {
    if (urls.count == 0) { return NO; }

    if (urls.count > 1) {
        NSMutableSet<NSString *> *folders = [NSMutableSet set];
        for (NSURL *url in urls) {
            [folders addObject:[url URLByDeletingLastPathComponent].path ?: @""];
        }
        if (folders.count > 1) {
            NSMutableArray<NSURL *> *picked = [NSMutableArray array];
            for (NSURL *url in urls) {
                if ([LPImageSet isImageURL:url]) { [picked addObject:url]; }
            }
            [picked sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
                return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
            }];
            if (picked.count == 0) { return NO; }
            self.files = picked;
            self.index = 0;
            return YES;
        }
    }

    return [self openURL:urls.firstObject];
}

- (BOOL)removeCurrentItem {
    if (self.index < 0 || self.index >= (NSInteger)self.files.count) { return NO; }

    NSMutableArray<NSURL *> *remaining = [self.files mutableCopy];
    [remaining removeObjectAtIndex:(NSUInteger)self.index];
    self.files = remaining;

    if (self.files.count == 0) {
        self.index = 0;
        return YES;
    }
    if (self.index >= (NSInteger)self.files.count) {
        self.index = (NSInteger)self.files.count - 1;
    }
    return YES;
}

- (BOOL)insertItemAtURL:(NSURL *)url index:(NSInteger)index {
    if (url == nil) { return NO; }
    NSURL *std = [url URLByStandardizingPath];
    NSMutableArray<NSURL *> *mutable = self.files ? [self.files mutableCopy] : [NSMutableArray array];

    // 避免重复插入同一路径
    NSUInteger existing = [mutable indexOfObjectPassingTest:^BOOL(NSURL *candidate, NSUInteger idx, BOOL *stop) {
        return [[candidate URLByStandardizingPath].path isEqualToString:std.path];
    }];
    if (existing != NSNotFound) {
        self.index = (NSInteger)existing;
        return YES;
    }

    NSInteger safeIndex = MAX(0, MIN(index, (NSInteger)mutable.count));
    [mutable insertObject:std atIndex:(NSUInteger)safeIndex];
    self.files = mutable;
    self.index = safeIndex;
    return YES;
}

- (BOOL)step:(NSInteger)delta {
    if (!self.canStep) { return NO; }
    NSInteger next = (self.index + delta) % (NSInteger)self.files.count;
    if (next < 0) { next += (NSInteger)self.files.count; }
    self.index = next;
    return YES;
}

- (BOOL)goToIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.files.count) { return NO; }
    if (index == self.index) { return NO; }
    self.index = index;
    return YES;
}

- (NSURL *)urlAtOffset:(NSInteger)delta {
    if (self.files.count == 0) { return nil; }
    NSInteger target = (self.index + delta) % (NSInteger)self.files.count;
    if (target < 0) { target += (NSInteger)self.files.count; }
    if (target == self.index) { return nil; }
    return self.files[(NSUInteger)target];
}

#pragma mark - 目录扫描

+ (NSArray<NSURL *> *)imagesInFolder:(NSURL *)folder {
    NSArray<NSURLResourceKey> *keys = @[NSURLContentTypeKey, NSURLIsRegularFileKey];
    NSArray<NSURL *> *raw = [[NSFileManager defaultManager] contentsOfDirectoryAtURL:folder
                                                         includingPropertiesForKeys:keys
                                                                            options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                              error:NULL];
    if (raw == nil) { return @[]; }

    NSMutableArray<NSURL *> *result = [NSMutableArray array];
    for (NSURL *url in raw) {
        if ([LPImageSet isImageURL:url]) { [result addObject:url]; }
    }
    [result sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
    }];
    return result;
}

+ (BOOL)isImageURL:(NSURL *)url {
    if (!url.isFileURL) { return NO; }

    id isRegular = nil;
    if ([url getResourceValue:&isRegular forKey:NSURLIsRegularFileKey error:NULL]) {
        if ([isRegular isKindOfClass:[NSNumber class]] && ![isRegular boolValue]) { return NO; }
    }

    NSString *ext = url.pathExtension.lowercaseString;
    static NSSet<NSString *> *knownExts = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        knownExts = [NSSet setWithArray:@[
            @"png", @"jpg", @"jpeg", @"jfif", @"jpe", @"gif", @"heic", @"heif",
            @"tif", @"tiff", @"bmp", @"webp", @"avif", @"ico", @"apng",
            @"dng", @"cr2", @"cr3", @"nef", @"arw", @"orf", @"rw2", @"raf"
        ]];
    });
    if (ext.length > 0 && [knownExts containsObject:ext]) {
        return YES;
    }

    id contentType = nil;
    if ([url getResourceValue:&contentType forKey:NSURLContentTypeKey error:NULL]) {
        if ([contentType isKindOfClass:[UTType class]]) {
            return [(UTType *)contentType conformsToType:UTTypeImage];
        }
    }

    if (ext.length == 0) { return NO; }
    UTType *type = [UTType typeWithFilenameExtension:ext];
    return (type != nil) && [type conformsToType:UTTypeImage];
}

- (void)rememberFolder:(NSURL *)folder {
    [[NSUserDefaults standardUserDefaults] setObject:folder.path forKey:LPLastFolderKey];
}

@end
