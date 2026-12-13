#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// 工具栏左侧的品牌区：「轻预览」+ 小号版本号 + 当前文件与页码，排成一行。
@interface LPTitleView : NSView

/// 第二行的文字，例如「01-横图-blue.png · 3 / 6」。
- (void)setDetailText:(nullable NSString *)detail;

/// 便于自测取值。
@property (nonatomic, readonly, copy) NSString *brandText;
@property (nonatomic, readonly, copy) NSString *versionText;
@property (nonatomic, readonly, copy) NSString *detailText;

@end

NS_ASSUME_NONNULL_END
