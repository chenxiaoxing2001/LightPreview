#import <CoreGraphics/CoreGraphics.h>

/// 视图 / 图片尺寸与缩放之间的纯计算，便于单独验证。
CGFloat LPFitScale(CGSize imageSize, CGSize viewSize);
CGPoint LPCenteredOrigin(CGSize imageSize, CGSize viewSize, CGFloat scale);
CGPoint LPClampedOrigin(CGPoint origin, CGSize imageSize, CGSize viewSize, CGFloat scale);
CGPoint LPOriginKeepingAnchor(CGPoint anchor, CGPoint origin, CGFloat oldScale, CGFloat newScale);
CGFloat LPClampScale(CGFloat scale);
