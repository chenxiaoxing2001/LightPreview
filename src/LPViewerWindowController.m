#import "LPViewerWindowController.h"
#import "LPGlassToggleView.h"
#import "LPImageCanvasView.h"
#import "LPImagePrinter.h"
#import "LPImageSet.h"
#import "LPInfoPanelView.h"
#import "LPLiquidGlassView.h"
#import "LPThumbnailBarView.h"
#import "LPTitleView.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *const LPGlassDefaultsKey = @"LightPreviewLiquidGlass";
static NSString *const LPThumbnailBarDefaultsKey = @"LightPreviewShowThumbnails";

static const CGFloat LPThumbBarHeight = 58.0;
static const CGFloat LPThumbBarBottomMargin = 14.0;

static NSToolbarItemIdentifier const LPItemTitle = @"LightPreview.title";
static NSToolbarItemIdentifier const LPItemPrevious = @"LightPreview.previous";
static NSToolbarItemIdentifier const LPItemNext = @"LightPreview.next";
static NSToolbarItemIdentifier const LPItemRotateLeft = @"LightPreview.rotateLeft";
static NSToolbarItemIdentifier const LPItemRotateRight = @"LightPreview.rotateRight";
static NSToolbarItemIdentifier const LPItemInfo = @"LightPreview.info";
static NSToolbarItemIdentifier const LPItemPrint = @"LightPreview.print";
static NSToolbarItemIdentifier const LPItemFit = @"LightPreview.fit";
static NSToolbarItemIdentifier const LPItemActual = @"LightPreview.actual";
static NSToolbarItemIdentifier const LPItemReveal = @"LightPreview.reveal";
static NSToolbarItemIdentifier const LPItemTrash = @"LightPreview.trash";
static NSToolbarItemIdentifier const LPItemGlass = @"LightPreview.glass";

@interface LPTrashRecord : NSObject
@property (nonatomic, strong) NSURL *originalURL;
@property (nonatomic, strong) NSURL *trashedURL;
@property (nonatomic, assign) NSInteger originalIndex;
@end

@implementation LPTrashRecord
@end

@interface LPViewerWindowController () <NSWindowDelegate, NSToolbarDelegate, LPImageCanvasDelegate, NSMenuItemValidation>
@property (nonatomic, strong) NSView *containerView;
@property (nonatomic, strong) LPLiquidGlassView *glassView;
@property (nonatomic, strong) LPImageCanvasView *canvas;
@property (nonatomic, strong) LPTitleView *titleView;
@property (nonatomic, strong) LPGlassToggleView *glassToggle;
@property (nonatomic, strong) LPInfoPanelView *infoPanel;
@property (nonatomic, strong) LPThumbnailBarView *thumbnailBar;
@property (nonatomic, strong) NSLayoutConstraint *thumbBarWidthConstraint;
@property (nonatomic, strong) NSLayoutConstraint *thumbBarPreferredWidthConstraint;
@property (nonatomic, strong) LPImageSet *imageSet;
@property (nonatomic, strong) NSMutableArray<LPTrashRecord *> *trashUndoStack;
@property (nonatomic, assign) BOOL liquidGlassEnabled;
@property (nonatomic, assign) BOOL infoPanelVisible;
@property (nonatomic, assign) BOOL thumbnailBarEnabled;
@end

@implementation LPViewerWindowController

- (instancetype)init {
    NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                              NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable |
                              NSWindowStyleMaskFullSizeContentView;

    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1080, 720)
                                                   styleMask:style
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.title = @"轻预览";
    window.titleVisibility = NSWindowTitleHidden;
    window.titlebarAppearsTransparent = YES;
    window.minSize = NSMakeSize(560, 400);
    window.toolbarStyle = NSWindowToolbarStyleUnified;
    window.releasedWhenClosed = NO;
    window.tabbingMode = NSWindowTabbingModeDisallowed;

    self = [super initWithWindow:window];
    if (self) {
        _imageSet = [[LPImageSet alloc] init];
        _trashUndoStack = [NSMutableArray array];

        _containerView = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 1080, 720)];
        _containerView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _containerView.wantsLayer = YES;

        _glassView = [[LPLiquidGlassView alloc] initWithFrame:_containerView.bounds];
        _glassView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [_containerView addSubview:_glassView];

        _canvas = [[LPImageCanvasView alloc] initWithFrame:_containerView.bounds];
        _canvas.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _canvas.delegate = self;
        [_containerView addSubview:_canvas];

        __weak typeof(self) weakSelf = self;
        _canvas.neighborProvider = ^NSURL *(NSInteger delta) {
            return [weakSelf.imageSet urlAtOffset:delta];
        };

        // 轻量悬浮信息面板（⌘I）
        _infoPanel = [[LPInfoPanelView alloc] initWithFrame:NSZeroRect];
        _infoPanel.translatesAutoresizingMaskIntoConstraints = NO;
        _infoPanel.hidden = YES;
        [_containerView addSubview:_infoPanel];

        [NSLayoutConstraint activateConstraints:@[
            [_infoPanel.topAnchor constraintEqualToAnchor:_containerView.topAnchor constant:62.0],
            [_infoPanel.trailingAnchor constraintEqualToAnchor:_containerView.trailingAnchor constant:-16.0],
        ]];

        // 底部悬浮多图缩略图导航条（⌘T）
        _thumbnailBar = [[LPThumbnailBarView alloc] initWithFrame:NSZeroRect loader:_canvas.loader];
        _thumbnailBar.translatesAutoresizingMaskIntoConstraints = NO;
        _thumbnailBar.hidden = YES;
        _thumbnailBar.onSelectIndex = ^(NSInteger index) {
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil) { return; }
            NSInteger oldIndex = strongSelf.imageSet.index;
            if ([strongSelf.imageSet goToIndex:index]) {
                [strongSelf showCurrentWithDirection:(index > oldIndex ? 1 : -1)];
            }
        };
        [_containerView addSubview:_thumbnailBar];

        _thumbBarWidthConstraint = [_thumbnailBar.widthAnchor constraintLessThanOrEqualToAnchor:_containerView.widthAnchor constant:-32.0];
        // 低于 NSLayoutPriorityWindowSizeStayPut：宽度只随窗口收缩，不能反过来把窗口撑大。
        _thumbBarPreferredWidthConstraint = [_thumbnailBar.widthAnchor constraintEqualToConstant:_thumbnailBar.preferredWidth];
        _thumbBarPreferredWidthConstraint.priority = NSLayoutPriorityWindowSizeStayPut - 1;
        NSLayoutConstraint *fillWidth = [_thumbnailBar.widthAnchor constraintEqualToAnchor:_containerView.widthAnchor constant:-32.0];
        fillWidth.priority = NSLayoutPriorityWindowSizeStayPut - 2;
        [NSLayoutConstraint activateConstraints:@[
            [_thumbnailBar.centerXAnchor constraintEqualToAnchor:_containerView.centerXAnchor],
            [_thumbnailBar.bottomAnchor constraintEqualToAnchor:_containerView.bottomAnchor constant:-LPThumbBarBottomMargin],
            [_thumbnailBar.heightAnchor constraintEqualToConstant:LPThumbBarHeight],
            _thumbBarWidthConstraint,
            _thumbBarPreferredWidthConstraint,
            fillWidth,
        ]];

        window.delegate = self;
        window.contentView = _containerView;

        _titleView = [[LPTitleView alloc] initWithFrame:NSZeroRect];
        _glassToggle = [[LPGlassToggleView alloc] initWithFrame:NSZeroRect];
        _glassToggle.onToggle = ^(BOOL on) {
            [weakSelf setLiquidGlassEnabled:on animated:YES];
        };

        NSToolbar *toolbar = [[NSToolbar alloc] initWithIdentifier:@"LightPreviewToolbar"];
        toolbar.delegate = self;
        toolbar.displayMode = NSToolbarDisplayModeIconAndLabel;
        toolbar.allowsUserCustomization = NO;
        window.toolbar = toolbar;

        [self applySensibleFrameToWindow:window];

        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        BOOL storedGlass = YES;
        if ([defaults objectForKey:LPGlassDefaultsKey] != nil) {
            storedGlass = [defaults boolForKey:LPGlassDefaultsKey];
        }
        [self setLiquidGlassEnabled:storedGlass animated:NO];

        _thumbnailBarEnabled = YES;
        if ([defaults objectForKey:LPThumbnailBarDefaultsKey] != nil) {
            _thumbnailBarEnabled = [defaults boolForKey:LPThumbnailBarDefaultsKey];
        }

        [window makeFirstResponder:_canvas];
        [self updateChrome];
    }
    return self;
}

#pragma mark - 液态玻璃

- (BOOL)liquidGlassEnabled {
    return _liquidGlassEnabled;
}

- (void)setLiquidGlassEnabled:(BOOL)enabled animated:(BOOL)animated {
    _liquidGlassEnabled = enabled;
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:LPGlassDefaultsKey];

    self.glassView.hidden = !enabled;
    self.canvas.drawsOpaqueBackground = !enabled;

    self.window.titlebarAppearsTransparent = enabled;
    if (enabled) {
        self.window.opaque = NO;
        self.window.backgroundColor = [NSColor clearColor];
    } else {
        self.window.opaque = YES;
        self.window.backgroundColor = [NSColor windowBackgroundColor];
    }

    [self.glassToggle setOn:enabled animated:animated];
    [self.window.contentView setNeedsDisplay:YES];
}

#pragma mark - 窗口尺寸

- (void)applySensibleFrameToWindow:(NSWindow *)window {
    NSScreen *screen = [NSScreen mainScreen];
    if (screen == nil) {
        [window center];
        return;
    }
    NSRect visible = screen.visibleFrame;
    CGFloat preferredWidth = MIN(1080.0, NSWidth(visible) * 0.82);
    CGFloat preferredHeight = MIN(720.0, NSHeight(visible) * 0.82);

    BOOL restored = [window setFrameUsingName:@"LightPreviewWindow"];
    [window setFrameAutosaveName:@"LightPreviewWindow"];

    if (!restored) {
        [window setContentSize:NSMakeSize(preferredWidth, preferredHeight)];
        [window center];
    }

    NSRect frame = window.frame;
    BOOL tooBig = NSWidth(frame) > NSWidth(visible) * 0.95 || NSHeight(frame) > NSHeight(visible) * 0.95;
    NSRect overlap = NSIntersectionRect(frame, visible);
    BOOL offScreen = NSWidth(overlap) < 240.0 || NSHeight(overlap) < 160.0;

    if (tooBig || offScreen) {
        [window setContentSize:NSMakeSize(preferredWidth, preferredHeight)];
        [window center];
    }
}

#pragma mark - 打开

- (void)openURLs:(NSArray<NSURL *> *)urls {
    if (urls.count == 0) { return; }
    if (![self.imageSet openURLs:urls]) {
        NSBeep();
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"打不开这个文件";
        alert.informativeText = urls.firstObject.lastPathComponent ?: @"";
        alert.alertStyle = NSAlertStyleWarning;
        [alert runModal];
        return;
    }
    [self updateThumbnailBar];
    [self showCurrentWithDirection:0];
}

- (void)showCurrentWithDirection:(NSInteger)direction {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) { return; }
    self.canvas.canStep = self.imageSet.canStep;
    [self.canvas showURL:url direction:direction];
    [self updateThumbnailBar];
    [self updateChrome];
    [self.window makeFirstResponder:self.canvas];
}

- (void)showPlaceholder {
    [self.canvas showPlaceholderWithHint:@"把图片或文件夹拖到这里\n← → 或双指左右滑动切换 · 空格关闭"];
    self.window.title = @"轻预览";
    self.window.subtitle = @"";
    [self.titleView setDetailText:@""];
    [self updateThumbnailBar];
    [self updateInfoPanel];
    [self.window makeFirstResponder:self.canvas];
}

- (void)openDocument:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowsMultipleSelection = YES;
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = YES;

    NSMutableArray<UTType *> *types = [NSMutableArray arrayWithObject:UTTypeImage];
    UTType *jfifType = [UTType typeWithFilenameExtension:@"jfif"];
    if (jfifType) { [types addObject:jfifType]; }
    panel.allowedContentTypes = types;

    NSString *folder = [[NSUserDefaults standardUserDefaults] stringForKey:@"LightPreviewLastFolder"];
    if (folder.length > 0) {
        panel.directoryURL = [NSURL fileURLWithPath:folder];
    }

    __weak typeof(self) weakSelf = self;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response != NSModalResponseOK) { return; }
        [weakSelf openURLs:panel.URLs];
    }];
}

- (void)printDocument:(id)sender {
    CGImageRef image = [self.canvas currentImage];
    if (image == NULL) {
        NSBeep();
        return;
    }

    NSPrintOperation *operation = [LPImagePrinter operationForImage:image
                                                          sourceURL:self.imageSet.currentURL];
    [operation runOperationModalForWindow:self.window
                                 delegate:self
                           didRunSelector:@selector(printOperationDidRun:success:contextInfo:)
                              contextInfo:NULL];
}

- (void)printOperationDidRun:(NSPrintOperation *)operation
                     success:(BOOL)success
                 contextInfo:(void *)contextInfo {
}

#pragma mark - 移到废纸篓 & 撤销

- (void)moveCurrentToTrash:(id)sender {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) {
        NSBeep();
        return;
    }
    NSInteger originalIndex = self.imageSet.index;

    __weak typeof(self) weakSelf = self;
    [[NSWorkspace sharedWorkspace] recycleURLs:@[url] completionHandler:^(NSDictionary<NSURL *, NSURL *> *newURLs, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil) { return; }

            if (error != nil) {
                NSAlert *alert = [[NSAlert alloc] init];
                alert.messageText = @"没能移到废纸篓";
                alert.informativeText = error.localizedDescription ?: url.lastPathComponent;
                alert.alertStyle = NSAlertStyleWarning;
                [alert runModal];
                return;
            }

            NSURL *trashedURL = newURLs[url];
            if (trashedURL == nil) {
                for (NSURL *key in newURLs) {
                    if ([key.path isEqualToString:url.path]) {
                        trashedURL = newURLs[key];
                        break;
                    }
                }
            }
            if (trashedURL != nil) {
                LPTrashRecord *rec = [[LPTrashRecord alloc] init];
                rec.originalURL = url;
                rec.trashedURL = trashedURL;
                rec.originalIndex = originalIndex;
                [strongSelf.trashUndoStack addObject:rec];
            }

            [strongSelf.imageSet removeCurrentItem];
            if (strongSelf.imageSet.currentURL == nil) {
                [strongSelf showPlaceholder];
            } else {
                [strongSelf showCurrentWithDirection:0];
            }
        });
    }];
}

- (void)undoMoveToTrash:(id)sender {
    if (self.trashUndoStack.count == 0) {
        NSBeep();
        return;
    }
    LPTrashRecord *rec = self.trashUndoStack.lastObject;
    NSError *error = nil;
    BOOL ok = [[NSFileManager defaultManager] moveItemAtURL:rec.trashedURL
                                                      toURL:rec.originalURL
                                                      error:&error];
    if (!ok) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"没能撤销删除";
        alert.informativeText = error.localizedDescription ?: rec.originalURL.lastPathComponent;
        alert.alertStyle = NSAlertStyleWarning;
        [alert runModal];
        return;
    }

    [self.trashUndoStack removeLastObject];
    [self.imageSet insertItemAtURL:rec.originalURL index:rec.originalIndex];
    [self showCurrentWithDirection:0];
}

#pragma mark - 面板 / 导航条 / 旋转

- (void)toggleLiquidGlass:(id)sender {
    [self setLiquidGlassEnabled:!self.liquidGlassEnabled animated:YES];
}

- (void)toggleInfoPanel:(id)sender {
    self.infoPanelVisible = !self.infoPanelVisible;
    self.infoPanel.hidden = !self.infoPanelVisible;
    if (self.infoPanelVisible) {
        [self updateInfoPanel];
    }
}

- (void)updateInfoPanel {
    if (!self.infoPanelVisible) { return; }
    [self.infoPanel updateWithMetadata:self.canvas.currentMetadata
                       rotationDegrees:self.canvas.rotationDegrees];
}

- (void)toggleThumbnailBar:(id)sender {
    self.thumbnailBarEnabled = !self.thumbnailBarEnabled;
    [[NSUserDefaults standardUserDefaults] setBool:self.thumbnailBarEnabled forKey:LPThumbnailBarDefaultsKey];
    [self updateThumbnailBar];
}

- (void)updateThumbnailBar {
    BOOL shouldShow = self.thumbnailBarEnabled && (self.imageSet.count > 1);
    self.thumbnailBar.hidden = !shouldShow;
    self.canvas.bottomInset = shouldShow ? (LPThumbBarHeight + LPThumbBarBottomMargin + 8.0) : 0.0;
    if (shouldShow) {
        [self.thumbnailBar updateWithFiles:self.imageSet.files selectedIndex:self.imageSet.index];
        self.thumbBarPreferredWidthConstraint.constant = self.thumbnailBar.preferredWidth;
        [self.containerView layoutSubtreeIfNeeded];
        // updateWithFiles 首次设置选中项时底栏宽度还没更新，布局完成后重新居中当前缩略图。
        [self.thumbnailBar setSelectedIndex:self.imageSet.index animated:NO];
    }
}

- (void)rotateLeftAction:(id)sender {
    [self.canvas rotateLeft];
    [self updateInfoPanel];
}

- (void)rotateRightAction:(id)sender {
    [self.canvas rotateRight];
    [self updateInfoPanel];
}

- (void)revealInFinder:(id)sender {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) { return; }
    [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[url]];
}

- (void)updateChrome {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) {
        [self.titleView setDetailText:@""];
        [self.window.toolbar validateVisibleItems];
        return;
    }

    self.window.title = url.lastPathComponent;

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (self.imageSet.count > 1) {
        [parts addObject:[NSString stringWithFormat:@"%ld / %ld",
                          (long)(self.imageSet.index + 1), (long)self.imageSet.count]];
    }
    if (self.canvas.hasImage && !self.canvas.isFit) {
        [parts addObject:[NSString stringWithFormat:@"%ld%%", (long)self.canvas.zoomPercent]];
    }
    if (self.canvas.rotationDegrees != 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld°", (long)self.canvas.rotationDegrees]];
    }
    self.window.subtitle = [parts componentsJoinedByString:@" · "];
    self.window.representedURL = url;

    NSMutableArray<NSString *> *line = [NSMutableArray arrayWithObject:url.lastPathComponent];
    [line addObjectsFromArray:parts];
    [self.titleView setDetailText:[line componentsJoinedByString:@" · "]];
    [self.window.toolbar validateVisibleItems];
}

#pragma mark - 菜单动作

- (void)nextImageAction:(id)sender { [self.canvas nextImage:sender]; }
- (void)previousImageAction:(id)sender { [self.canvas previousImage:sender]; }
- (void)zoomFitAction:(id)sender { [self.canvas zoomFitAction:sender]; }
- (void)zoomActualAction:(id)sender { [self.canvas zoomActualAction:sender]; }
- (void)zoomInAction:(id)sender { [self.canvas zoomInAction:sender]; }
- (void)zoomOutAction:(id)sender { [self.canvas zoomOutAction:sender]; }

#pragma mark - NSMenuItemValidation

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    SEL action = menuItem.action;
    if (action == @selector(printDocument:) || action == @selector(moveCurrentToTrash:) ||
        action == @selector(rotateLeftAction:) || action == @selector(rotateRightAction:) ||
        action == @selector(revealInFinder:)) {
        return self.canvas.hasImage;
    }
    if (action == @selector(undoMoveToTrash:)) {
        return self.trashUndoStack.count > 0;
    }
    if (action == @selector(toggleLiquidGlass:)) {
        menuItem.state = self.liquidGlassEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (action == @selector(toggleInfoPanel:)) {
        menuItem.state = self.infoPanelVisible ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (action == @selector(toggleThumbnailBar:)) {
        menuItem.state = self.thumbnailBarEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    return YES;
}

/// 修复：完整校验所有工具栏按钮的可用状态。
- (BOOL)validateToolbarItem:(NSToolbarItem *)item {
    NSToolbarItemIdentifier identifier = item.itemIdentifier;
    if ([identifier isEqualToString:LPItemPrevious] || [identifier isEqualToString:LPItemNext]) {
        return self.imageSet.canStep;
    }
    if ([identifier isEqualToString:LPItemPrint] ||
        [identifier isEqualToString:LPItemTrash] ||
        [identifier isEqualToString:LPItemFit] ||
        [identifier isEqualToString:LPItemActual] ||
        [identifier isEqualToString:LPItemReveal] ||
        [identifier isEqualToString:LPItemRotateLeft] ||
        [identifier isEqualToString:LPItemRotateRight] ||
        [identifier isEqualToString:LPItemInfo]) {
        return self.canvas.hasImage;
    }
    return YES;
}

#pragma mark - LPImageCanvasDelegate

- (void)canvas:(LPImageCanvasView *)canvas requestStep:(NSInteger)delta {
    if (labs(delta) > 1000) {
        NSInteger target = (delta > 0) ? (self.imageSet.count - 1) : 0;
        if (![self.imageSet goToIndex:target]) { return; }
        [self showCurrentWithDirection:(delta > 0 ? 1 : -1)];
        return;
    }
    if (![self.imageSet step:delta]) { return; }
    [self showCurrentWithDirection:delta];
}

- (void)canvas:(LPImageCanvasView *)canvas openURLs:(NSArray<NSURL *> *)urls {
    [self openURLs:urls];
}

- (void)canvas:(LPImageCanvasView *)canvas didShowURL:(NSURL *)url {
    [self updateChrome];
    [self updateInfoPanel];
}

- (void)canvasDidChangeZoom:(LPImageCanvasView *)canvas {
    [self updateChrome];
}

- (void)canvasRequestClose:(LPImageCanvasView *)canvas {
    [self.window performClose:nil];
}

- (void)canvasRequestOpenPanel:(LPImageCanvasView *)canvas {
    [self openDocument:nil];
}

#pragma mark - NSToolbarDelegate

- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {
    return @[LPItemTitle, LPItemPrevious, LPItemNext, LPItemRotateLeft, LPItemRotateRight,
             LPItemInfo, LPItemPrint, LPItemFit, LPItemActual, LPItemReveal, LPItemTrash,
             LPItemGlass, NSToolbarFlexibleSpaceItemIdentifier];
}

- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar {
    return @[LPItemTitle, NSToolbarFlexibleSpaceItemIdentifier,
             LPItemPrevious, LPItemNext, LPItemRotateLeft, LPItemRotateRight,
             LPItemInfo, LPItemPrint, LPItemFit, LPItemActual, LPItemReveal, LPItemTrash, LPItemGlass];
}

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar
     itemForItemIdentifier:(NSToolbarItemIdentifier)itemIdentifier
 willBeInsertedIntoToolbar:(BOOL)flag {
    NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier:itemIdentifier];

    if ([itemIdentifier isEqualToString:LPItemTitle]) {
        item.view = self.titleView;
        item.label = @"";
        item.paletteLabel = @"标题";
        return item;
    }
    if ([itemIdentifier isEqualToString:LPItemGlass]) {
        item.view = self.glassToggle;
        item.label = @"";
        item.paletteLabel = @"外观";
        return item;
    }

    if ([itemIdentifier isEqualToString:LPItemPrevious]) {
        item.label = @"上一张";
        item.paletteLabel = @"上一张";
        item.toolTip = @"上一张（←）";
        item.image = [self symbolNamed:@"chevron.backward"];
        item.target = self;
        item.action = @selector(previousImageAction:);
    } else if ([itemIdentifier isEqualToString:LPItemNext]) {
        item.label = @"下一张";
        item.paletteLabel = @"下一张";
        item.toolTip = @"下一张（→）";
        item.image = [self symbolNamed:@"chevron.forward"];
        item.target = self;
        item.action = @selector(nextImageAction:);
    } else if ([itemIdentifier isEqualToString:LPItemRotateLeft]) {
        item.label = @"左转";
        item.paletteLabel = @"向左旋转";
        item.toolTip = @"向左旋转 90°（⌘L）";
        item.image = [self symbolNamed:@"rotate.left"];
        item.target = self;
        item.action = @selector(rotateLeftAction:);
    } else if ([itemIdentifier isEqualToString:LPItemRotateRight]) {
        item.label = @"右转";
        item.paletteLabel = @"向右旋转";
        item.toolTip = @"向右旋转 90°（⌥⌘R）";
        item.image = [self symbolNamed:@"rotate.right"];
        item.target = self;
        item.action = @selector(rotateRightAction:);
    } else if ([itemIdentifier isEqualToString:LPItemInfo]) {
        item.label = @"信息";
        item.paletteLabel = @"图片信息";
        item.toolTip = @"图片信息（⌘I）";
        item.image = [self symbolNamed:@"info.circle"];
        item.target = self;
        item.action = @selector(toggleInfoPanel:);
    } else if ([itemIdentifier isEqualToString:LPItemPrint]) {
        item.label = @"打印";
        item.paletteLabel = @"打印";
        item.toolTip = @"打印当前图片（⌘P）";
        item.image = [self symbolNamed:@"printer"];
        item.target = self;
        item.action = @selector(printDocument:);
    } else if ([itemIdentifier isEqualToString:LPItemFit]) {
        item.label = @"适合";
        item.paletteLabel = @"适合窗口";
        item.toolTip = @"适合窗口（⌘0）";
        item.image = [self symbolNamed:@"arrow.up.left.and.arrow.down.right"];
        item.target = self;
        item.action = @selector(zoomFitAction:);
    } else if ([itemIdentifier isEqualToString:LPItemActual]) {
        item.label = @"1:1";
        item.paletteLabel = @"实际大小";
        item.toolTip = @"实际大小（⌘1）";
        item.image = [self symbolNamed:@"1.magnifyingglass"];
        item.target = self;
        item.action = @selector(zoomActualAction:);
    } else if ([itemIdentifier isEqualToString:LPItemTrash]) {
        item.label = @"废纸篓";
        item.paletteLabel = @"移到废纸篓";
        item.toolTip = @"移到废纸篓（⌘⌫，可 ⌘Z 撤销）";
        item.image = [self symbolNamed:@"trash"];
        item.target = self;
        item.action = @selector(moveCurrentToTrash:);
    } else if ([itemIdentifier isEqualToString:LPItemReveal]) {
        item.label = @"位置";
        item.paletteLabel = @"在 Finder 中显示";
        item.toolTip = @"在 Finder 中显示（⌘R）";
        item.image = [self symbolNamed:@"folder"];
        item.target = self;
        item.action = @selector(revealInFinder:);
    } else {
        return nil;
    }
    return item;
}

- (NSImage *)symbolNamed:(NSString *)name {
    NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    if (image == nil) {
        image = [NSImage imageWithSystemSymbolName:@"photo" accessibilityDescription:nil];
    }
    return image;
}

#pragma mark - NSWindowDelegate

- (void)windowDidResize:(NSNotification *)notification {
    if (!self.thumbnailBar.hidden) {
        [self.containerView layoutSubtreeIfNeeded];
        [self.thumbnailBar setSelectedIndex:self.imageSet.index animated:NO];
    }
}

- (void)windowWillClose:(NSNotification *)notification {
    [NSApp terminate:nil];
}

@end
