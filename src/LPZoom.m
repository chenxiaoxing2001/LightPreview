#import "LPZoom.h"
#import <Foundation/Foundation.h>
#import <math.h>

static const CGFloat LPMinScale = 0.02;
static const CGFloat LPMaxScale = 16.0;

CGFloat LPFitScale(CGSize imageSize, CGSize viewSize) {
    if (imageSize.width <= 0 || imageSize.height <= 0 || viewSize.width <= 0 || viewSize.height <= 0) {
        return 1.0;
    }
    CGFloat raw = MIN(viewSize.width / imageSize.width, viewSize.height / imageSize.height);
    return MIN(raw, 1.0);   // 小图不放大，和“预览”的 100% 封顶一致
}

CGPoint LPCenteredOrigin(CGSize imageSize, CGSize viewSize, CGFloat scale) {
    CGFloat w = imageSize.width * scale;
    CGFloat h = imageSize.height * scale;
    return CGPointMake((viewSize.width - w) / 2.0, (viewSize.height - h) / 2.0);
}

CGPoint LPClampedOrigin(CGPoint origin, CGSize imageSize, CGSize viewSize, CGFloat scale) {
    CGFloat w = imageSize.width * scale;
    CGFloat h = imageSize.height * scale;
    CGFloat x = origin.x;
    CGFloat y = origin.y;

    if (w <= viewSize.width) {
        x = (viewSize.width - w) / 2.0;
    } else {
        x = MIN(MAX(x, viewSize.width - w), 0);
    }
    if (h <= viewSize.height) {
        y = (viewSize.height - h) / 2.0;
    } else {
        y = MIN(MAX(y, viewSize.height - h), 0);
    }
    return CGPointMake(x, y);
}

CGPoint LPOriginKeepingAnchor(CGPoint anchor, CGPoint origin, CGFloat oldScale, CGFloat newScale) {
    if (oldScale <= 0) { return origin; }
    CGFloat dx = (anchor.x - origin.x) / oldScale;
    CGFloat dy = (anchor.y - origin.y) / oldScale;
    return CGPointMake(anchor.x - dx * newScale, anchor.y - dy * newScale);
}

CGFloat LPClampScale(CGFloat scale) {
    return MIN(MAX(scale, LPMinScale), LPMaxScale);
}
