#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// 模拟的“液态玻璃”背景：窗口后面的内容做真模糊，再叠上缓慢流动的
/// 彩色光斑、顶部高光和一条玻璃边缘反光。没上 macOS 26 的真 API，
/// 用 Core Animation 手工凑出来的近似效果。
@interface LPLiquidGlassView : NSVisualEffectView

/// 关掉动画（截图、离开窗口时用）。
- (void)setAnimationsEnabled:(BOOL)enabled;

@end

NS_ASSUME_NONNULL_END
