#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class LPImageCanvasView;
@class LPImageLoader;

@protocol LPImageCanvasDelegate <NSObject>
- (void)canvas:(LPImageCanvasView *)canvas requestStep:(NSInteger)delta;
- (void)canvas:(LPImageCanvasView *)canvas openURLs:(NSArray<NSURL *> *)urls;
- (void)canvas:(LPImageCanvasView *)canvas didShowURL:(nullable NSURL *)url;
- (void)canvasDidChangeZoom:(LPImageCanvasView *)canvas;
- (void)canvasRequestClose:(LPImageCanvasView *)canvas;
- (void)canvasRequestOpenPanel:(LPImageCanvasView *)canvas;
@end

/// 图片画布：绘制、动图播放、无损旋转、缩放、平移，以及键盘 / 触控板手势。
@interface LPImageCanvasView : NSView <NSMenuItemValidation>

@property (nonatomic, weak, nullable) id<LPImageCanvasDelegate> delegate;
@property (nonatomic, strong, readonly) LPImageLoader *loader;

@property (nonatomic, readonly, nullable) NSURL *currentURL;
@property (nonatomic, readonly) BOOL hasImage;
@property (nonatomic, readonly) BOOL isFit;
@property (nonatomic, readonly) NSInteger zoomPercent;
@property (nonatomic, readonly) NSInteger rotationDegrees;
@property (nonatomic, readonly, nullable) NSDictionary<NSString *, id> *currentMetadata;

/// 玻璃模式下让背景透明，露出下面的液态玻璃。
@property (nonatomic, assign) BOOL drawsOpaqueBackground;
/// 底部缩略图条可见时预留的高度。
@property (nonatomic, assign) CGFloat bottomInset;
/// 当前目录里还有没有别的图片（由窗口控制器维护）。
@property (nonatomic, assign) BOOL canStep;
/// 预加载用：返回相对当前位置偏移 delta 的图片。
@property (nonatomic, copy, nullable) NSURL * _Nullable (^neighborProvider)(NSInteger delta);
@property (nonatomic, readonly) BOOL swipeInverted;

/// 当前显示的图片（不转移所有权），打印用。
- (nullable CGImageRef)currentImage CF_RETURNS_NOT_RETAINED;

- (void)showURL:(NSURL *)url direction:(NSInteger)direction;
- (void)showPlaceholderWithHint:(NSString *)hint;

- (void)zoomToFit;
- (void)zoomToActualSize;
- (void)zoomBy:(CGFloat)factor;
- (void)zoomInAction:(nullable id)sender;
- (void)zoomOutAction:(nullable id)sender;
- (void)zoomFitAction:(nullable id)sender;
- (void)zoomActualAction:(nullable id)sender;

- (void)rotateLeft;
- (void)rotateRight;
- (void)resetRotation;

- (void)copy:(nullable id)sender;
- (void)nextImage:(nullable id)sender;
- (void)previousImage:(nullable id)sender;
- (void)toggleSwipeDirection:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
