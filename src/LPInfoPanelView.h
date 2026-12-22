#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// 轻量悬浮图片信息面板（⌘I）：半透明黑/白玻璃风格，跟随系统浅色/深色外观。
@interface LPInfoPanelView : NSVisualEffectView

- (void)updateWithMetadata:(nullable NSDictionary<NSString *, id> *)metadata
           rotationDegrees:(NSInteger)rotationDegrees;

@end

NS_ASSUME_NONNULL_END
