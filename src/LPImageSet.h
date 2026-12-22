#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 打开某个图片时，把它同目录下所有图片收集成一个有序序列，
/// 左右键 / 双指滑动就是在这组图片之间切换。
@interface LPImageSet : NSObject

@property (nonatomic, copy, readonly) NSArray<NSURL *> *files;
@property (nonatomic, assign, readonly) NSInteger index;
@property (nonatomic, readonly, nullable) NSURL *currentURL;
@property (nonatomic, readonly) BOOL canStep;
@property (nonatomic, readonly) NSInteger count;

- (BOOL)openURL:(NSURL *)url;
- (BOOL)openURLs:(NSArray<NSURL *> *)urls;

/// 文件已经进废纸篓之后，把它从序列里去掉，选中项落到下一张。
- (BOOL)removeCurrentItem;

/// 撤销移到废纸篓后，把文件插回原来的位置并选中它。
- (BOOL)insertItemAtURL:(NSURL *)url index:(NSInteger)index;

- (BOOL)step:(NSInteger)delta;
- (BOOL)goToIndex:(NSInteger)index;

/// 相对当前位置偏移 delta 的图片，越界返回 nil（用于预加载）。
- (nullable NSURL *)urlAtOffset:(NSInteger)delta;

+ (BOOL)isImageURL:(NSURL *)url;
+ (NSArray<NSURL *> *)imagesInFolder:(NSURL *)folder;

@end

NS_ASSUME_NONNULL_END
