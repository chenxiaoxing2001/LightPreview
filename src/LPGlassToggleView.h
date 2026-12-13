#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// 顶部的胶囊开关：左边是滑动开关，右边一行小字说明当前外观。
/// 整个控件都能点，点哪儿都切换。
@interface LPGlassToggleView : NSView

@property (nonatomic, assign, getter=isOn) BOOL on;
@property (nonatomic, copy, nullable) void (^onToggle)(BOOL on);
@property (nonatomic, readonly, copy) NSString *stateText;

- (void)setOn:(BOOL)on animated:(BOOL)animated;

@end

NS_ASSUME_NONNULL_END
