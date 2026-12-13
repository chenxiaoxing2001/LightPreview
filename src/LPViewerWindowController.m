#import "LPViewerWindowController.h"
#import "LPGlassToggleView.h"
#import "LPImageCanvasView.h"
#import "LPImagePrinter.h"
#import "LPImageSet.h"
#import "LPLiquidGlassView.h"
#import "LPTitleView.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *const LPGlassDefaultsKey = @"LightPreviewLiquidGlass";

static NSToolbarItemIdentifier const LPItemTitle = @"LightPreview.title";
static NSToolbarItemIdentifier const LPItemPrevious = @"LightPreview.previous";
static NSToolbarItemIdentifier const LPItemNext = @"LightPreview.next";
static NSToolbarItemIdentifier const LPItemPrint = @"LightPreview.print";
static NSToolbarItemIdentifier const LPItemFit = @"LightPreview.fit";
static NSToolbarItemIdentifier const LPItemActual = @"LightPreview.actual";
static NSToolbarItemIdentifier const LPItemReveal = @"LightPreview.reveal";
static NSToolbarItemIdentifier const LPItemTrash = @"LightPreview.trash";
static NSToolbarItemIdentifier const LPItemGlass = @"LightPreview.glass";

@interface LPViewerWindowController () <NSWindowDelegate, NSToolbarDelegate, LPImageCanvasDelegate, NSMenuItemValidation>
@property (nonatomic, strong) NSView *containerView;
@property (nonatomic, strong) LPLiquidGlassView *glassView;
@property (nonatomic, strong) LPImageCanvasView *canvas;
@property (nonatomic, strong) LPTitleView *titleView;
@property (nonatomic, strong) LPGlassToggleView *glassToggle;
@property (nonatomic, strong) LPImageSet *imageSet;
@property (nonatomic, assign) BOOL liquidGlassEnabled;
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
    window.minSize = NSMakeSize(520, 380);
    window.toolbarStyle = NSWindowToolbarStyleUnified;
    window.releasedWhenClosed = NO;
    window.tabbingMode = NSWindowTabbingModeDisallowed;

    self = [super initWithWindow:window];
    if (self) {
        _imageSet = [[LPImageSet alloc] init];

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

        BOOL storedGlass = YES;
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        if ([defaults objectForKey:LPGlassDefaultsKey] != nil) {
            storedGlass = [defaults boolForKey:LPGlassDefaultsKey];
        }
        [self setLiquidGlassEnabled:storedGlass animated:NO];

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

/// 默认尺寸按屏幕算；恢复上次的位置时，如果窗口大到超出屏幕（换过显示器、
/// 之前在大屏上最大化过），就折回一个舒服的大小并居中，避免一打开就满屏。
/// 注意：setFrameAutosaveName: 自己也会把保存过的尺寸套回来，所以校正要放在它之后。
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
    [self showCurrentWithDirection:0];
}

- (void)showCurrentWithDirection:(NSInteger)direction {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) { return; }
    self.canvas.canStep = self.imageSet.canStep;
    [self.canvas showURL:url direction:direction];
    [self updateChrome];
    [self.window makeFirstResponder:self.canvas];
}

- (void)showPlaceholder {
    [self.canvas showPlaceholderWithHint:@"把图片拖到这里\n或用 ⌘O 打开（← → 或双指左右滑动切换）"];
    self.window.title = @"轻预览";
    self.window.subtitle = @"";
    [self.titleView setDetailText:@"把图片拖进来，或按 ⌘O"];
    [self.window makeFirstResponder:self.canvas];
}

- (void)openDocument:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowsMultipleSelection = YES;
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = YES;
    panel.allowedContentTypes = @[UTTypeImage];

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
    // 取消打印不用提示；纸张/缩放的选择由系统打印面板记住。
}

- (void)moveCurrentToTrash:(id)sender {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) {
        NSBeep();
        return;
    }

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

            [strongSelf.imageSet removeCurrentItem];
            if (strongSelf.imageSet.currentURL == nil) {
                [strongSelf showPlaceholder];
            } else {
                [strongSelf showCurrentWithDirection:0];
            }
        });
    }];
}

- (void)toggleLiquidGlass:(id)sender {
    [self setLiquidGlassEnabled:!self.liquidGlassEnabled animated:YES];
}

- (void)revealInFinder:(id)sender {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) { return; }
    [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[url]];
}

- (void)updateChrome {
    NSURL *url = self.imageSet.currentURL;
    if (url == nil) {
        [self.titleView setDetailText:@"把图片拖进来，或按 ⌘O"];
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
    self.window.subtitle = [parts componentsJoinedByString:@" · "];
    self.window.representedURL = url;

    NSMutableArray<NSString *> *line = [NSMutableArray arrayWithObject:url.lastPathComponent];
    [line addObjectsFromArray:parts];
    [self.titleView setDetailText:[line componentsJoinedByString:@" · "]];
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
    if (menuItem.action == @selector(printDocument:) || menuItem.action == @selector(moveCurrentToTrash:)) {
        return self.canvas.hasImage;
    }
    if (menuItem.action == @selector(toggleLiquidGlass:)) {
        menuItem.state = self.liquidGlassEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    return YES;
}

- (BOOL)validateToolbarItem:(NSToolbarItem *)item {
    if ([item.itemIdentifier isEqualToString:LPItemPrint] || [item.itemIdentifier isEqualToString:LPItemTrash]) {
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
}

- (void)canvasDidChangeZoom:(LPImageCanvasView *)canvas {
    [self updateChrome];
}

#pragma mark - NSToolbarDelegate

- (NSArray<NSToolbarItemIdentifier> *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {
    return @[LPItemTitle, LPItemPrevious, LPItemNext, LPItemPrint, LPItemFit, LPItemActual,
             LPItemReveal, LPItemTrash, LPItemGlass, NSToolbarFlexibleSpaceItemIdentifier];
}

- (NSArray<NSToolbarItemIdentifier> *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar {
    return @[LPItemTitle, NSToolbarFlexibleSpaceItemIdentifier, LPItemPrevious, LPItemNext,
             LPItemPrint, LPItemFit, LPItemActual, LPItemReveal, LPItemTrash, LPItemGlass];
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
    } else if ([itemIdentifier isEqualToString:LPItemPrint]) {
        item.label = @"打印";
        item.paletteLabel = @"打印";
        item.toolTip = @"打印当前图片（⌘P）";
        item.image = [self symbolNamed:@"printer"];
        item.target = self;
        item.action = @selector(printDocument:);
    } else if ([itemIdentifier isEqualToString:LPItemFit]) {
        item.label = @"适合窗口";
        item.paletteLabel = @"适合窗口";
        item.toolTip = @"适合窗口（⌘0）";
        item.image = [self symbolNamed:@"arrow.up.left.and.arrow.down.right"];
        item.target = self;
        item.action = @selector(zoomFitAction:);
    } else if ([itemIdentifier isEqualToString:LPItemActual]) {
        item.label = @"实际大小";
        item.paletteLabel = @"实际大小";
        item.toolTip = @"实际大小（⌘1）";
        item.image = [self symbolNamed:@"1.magnifyingglass"];
        item.target = self;
        item.action = @selector(zoomActualAction:);
    } else if ([itemIdentifier isEqualToString:LPItemTrash]) {
        item.label = @"废纸篓";
        item.paletteLabel = @"移到废纸篓";
        item.toolTip = @"把这张图移到废纸篓（⌘⌫）";
        item.image = [self symbolNamed:@"trash"];
        item.target = self;
        item.action = @selector(moveCurrentToTrash:);
    } else if ([itemIdentifier isEqualToString:LPItemReveal]) {
        item.label = @"显示位置";
        item.paletteLabel = @"在 Finder 中显示";
        item.toolTip = @"在 Finder 中显示";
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

- (void)windowWillClose:(NSNotification *)notification {
    [NSApp terminate:nil];
}

@end
