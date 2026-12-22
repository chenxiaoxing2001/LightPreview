#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class LPImageLoader;

/// 底部悬浮多图缩略图导航条（半透明黑/白玻璃风格，跟随系统浅色/深色）。
@interface LPThumbnailBarView : NSVisualEffectView

@property (nonatomic, copy, nullable) void (^onSelectIndex)(NSInteger index);

- (instancetype)initWithFrame:(NSRect)frameRect loader:(LPImageLoader *)loader;
- (void)updateWithFiles:(NSArray<NSURL *> *)files selectedIndex:(NSInteger)selectedIndex;
- (void)setSelectedIndex:(NSInteger)selectedIndex animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
