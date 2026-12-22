#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface LPViewerWindowController : NSWindowController

@property (nonatomic, assign, readonly) BOOL liquidGlassEnabled;

- (void)setLiquidGlassEnabled:(BOOL)enabled animated:(BOOL)animated;

- (void)openURLs:(NSArray<NSURL *> *)urls;
- (void)showCurrentWithDirection:(NSInteger)direction;
- (void)showPlaceholder;

- (void)openDocument:(nullable id)sender;
- (void)revealInFinder:(nullable id)sender;
- (void)printDocument:(nullable id)sender;
- (void)moveCurrentToTrash:(nullable id)sender;
- (void)undoMoveToTrash:(nullable id)sender;
- (void)toggleLiquidGlass:(nullable id)sender;
- (void)toggleInfoPanel:(nullable id)sender;
- (void)toggleThumbnailBar:(nullable id)sender;
- (void)rotateLeftAction:(nullable id)sender;
- (void)rotateRightAction:(nullable id)sender;
- (void)nextImageAction:(nullable id)sender;
- (void)previousImageAction:(nullable id)sender;
- (void)zoomFitAction:(nullable id)sender;
- (void)zoomActualAction:(nullable id)sender;
- (void)zoomInAction:(nullable id)sender;
- (void)zoomOutAction:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
