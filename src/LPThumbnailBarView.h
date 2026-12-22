#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class LPImageLoader;

/// 底部悬浮多图缩略图导航条（半透明黑/白玻璃风格，跟随系统浅色/深色）。
@interface LPThumbnailBarView : NSVisualEffectView

@property (nonatomic, copy, nullable) void (^onSelectIndex)(NSInteger index);
/// 正好容纳全部缩略图的宽度；图片较多时由外部按可用宽度截断并横向滚动。
@property (nonatomic, readonly) CGFloat preferredWidth;

- (instancetype)initWithFrame:(NSRect)frameRect loader:(LPImageLoader *)loader;
- (void)updateWithFiles:(NSArray<NSURL *> *)files selectedIndex:(NSInteger)selectedIndex;
- (void)setSelectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
