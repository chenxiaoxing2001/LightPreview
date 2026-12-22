#import "LPAppDelegate.h"
#import "LPImageCanvasView.h"
#import "LPImageSet.h"
#import "LPViewerWindowController.h"

@interface LPAppDelegate ()
@property (nonatomic, strong) LPViewerWindowController *windowController;
@property (nonatomic, strong) NSMutableArray<NSURL *> *pendingURLs;
@end

@implementation LPAppDelegate

- (instancetype)init {
    if ((self = [super init])) {
        _pendingURLs = [NSMutableArray array];
    }
    return self;
}

- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [NSApp setMainMenu:[self buildMainMenu]];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    LPViewerWindowController *controller = [[LPViewerWindowController alloc] init];
    self.windowController = controller;
    [controller showWindow:nil];
    [NSApp activateIgnoringOtherApps:YES];

    NSMutableArray<NSURL *> *urls = [self.pendingURLs mutableCopy];
    [self.pendingURLs removeAllObjects];

    if (urls.count == 0) {
        for (NSString *argument in [[NSProcessInfo processInfo] arguments]) {
            if ([argument hasPrefix:@"-"] || argument == [[NSProcessInfo processInfo] arguments].firstObject) { continue; }
            [urls addObject:[NSURL fileURLWithPath:argument]];
        }
    }

    if (urls.count > 0) {
        [controller openURLs:urls];
    } else {
        [controller showPlaceholder];
    }
}

- (void)application:(NSApplication *)sender openFiles:(NSArray<NSString *> *)filenames {
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    for (NSString *path in filenames) {
        [urls addObject:[NSURL fileURLWithPath:path]];
    }

    if (self.windowController) {
        [self.windowController showWindow:nil];
        [NSApp activateIgnoringOtherApps:YES];
        [self.windowController openURLs:urls];
    } else {
        [self.pendingURLs addObjectsFromArray:urls];
    }
    [sender replyToOpenOrPrint:NSApplicationDelegateReplySuccess];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    return YES;
}

- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app {
    return YES;
}

#pragma mark - 菜单

- (NSMenuItem *)itemWithTitle:(NSString *)title action:(SEL)action key:(NSString *)key {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    item.target = nil;
    return item;
}

- (NSMenu *)buildMainMenu {
    NSMenu *mainMenu = [[NSMenu alloc] init];

    // 应用菜单
    NSMenuItem *appMenuItem = [[NSMenuItem alloc] init];
    NSMenu *appMenu = [[NSMenu alloc] initWithTitle:@"轻预览"];
    [appMenu addItem:[self itemWithTitle:@"关于轻预览" action:@selector(orderFrontStandardAboutPanel:) key:@""]];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItem:[self itemWithTitle:@"隐藏轻预览" action:@selector(hide:) key:@"h"]];
    NSMenuItem *hideOthers = [self itemWithTitle:@"隐藏其他" action:@selector(hideOtherApplications:) key:@"h"];
    hideOthers.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
    [appMenu addItem:hideOthers];
    [appMenu addItem:[self itemWithTitle:@"显示全部" action:@selector(unhideAllApplications:) key:@""]];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItem:[self itemWithTitle:@"退出轻预览" action:@selector(terminate:) key:@"q"]];
    appMenuItem.submenu = appMenu;
    [mainMenu addItem:appMenuItem];

    // 文件
    NSMenuItem *fileMenuItem = [[NSMenuItem alloc] init];
    NSMenu *fileMenu = [[NSMenu alloc] initWithTitle:@"文件"];
    [fileMenu addItem:[self itemWithTitle:@"打开…" action:@selector(openDocument:) key:@"o"]];
    [fileMenu addItem:[self itemWithTitle:@"打印…" action:@selector(printDocument:) key:@"p"]];
    [fileMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *trashItem = [self itemWithTitle:@"移到废纸篓"
                                         action:@selector(moveCurrentToTrash:)
                                            key:[NSString stringWithFormat:@"%C", (unichar)NSBackspaceCharacter]];
    trashItem.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    [fileMenu addItem:trashItem];
    [fileMenu addItem:[self itemWithTitle:@"关闭窗口" action:@selector(performClose:) key:@"w"]];
    fileMenuItem.submenu = fileMenu;
    [mainMenu addItem:fileMenuItem];

    // 编辑
    NSMenuItem *editMenuItem = [[NSMenuItem alloc] init];
    NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"编辑"];
    [editMenu addItem:[self itemWithTitle:@"撤销移到废纸篓" action:@selector(undoMoveToTrash:) key:@"z"]];
    [editMenu addItem:[NSMenuItem separatorItem]];
    [editMenu addItem:[self itemWithTitle:@"拷贝图片" action:@selector(copy:) key:@"c"]];
    editMenuItem.submenu = editMenu;
    [mainMenu addItem:editMenuItem];

    // 显示
    NSMenuItem *viewMenuItem = [[NSMenuItem alloc] init];
    NSMenu *viewMenu = [[NSMenu alloc] initWithTitle:@"显示"];
    [viewMenu addItem:[self itemWithTitle:@"上一张" action:@selector(previousImage:) key:@"\uF702"]];
    [viewMenu addItem:[self itemWithTitle:@"下一张" action:@selector(nextImage:) key:@"\uF703"]];
    [viewMenu addItem:[NSMenuItem separatorItem]];
    [viewMenu addItem:[self itemWithTitle:@"适合窗口" action:@selector(zoomFitAction:) key:@"0"]];
    [viewMenu addItem:[self itemWithTitle:@"实际大小" action:@selector(zoomActualAction:) key:@"1"]];
    [viewMenu addItem:[self itemWithTitle:@"放大" action:@selector(zoomInAction:) key:@"="]];
    [viewMenu addItem:[self itemWithTitle:@"缩小" action:@selector(zoomOutAction:) key:@"-"]];
    [viewMenu addItem:[NSMenuItem separatorItem]];
    [viewMenu addItem:[self itemWithTitle:@"向左旋转 90°" action:@selector(rotateLeftAction:) key:@"l"]];
    NSMenuItem *rotRight = [self itemWithTitle:@"向右旋转 90°" action:@selector(rotateRightAction:) key:@"r"];
    rotRight.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
    [viewMenu addItem:rotRight];
    [viewMenu addItem:[NSMenuItem separatorItem]];
    [viewMenu addItem:[self itemWithTitle:@"图片信息" action:@selector(toggleInfoPanel:) key:@"i"]];
    [viewMenu addItem:[self itemWithTitle:@"显示缩略图栏" action:@selector(toggleThumbnailBar:) key:@"t"]];
    [viewMenu addItem:[self itemWithTitle:@"液态玻璃外观" action:@selector(toggleLiquidGlass:) key:@""]];
    [viewMenu addItem:[self itemWithTitle:@"反转滑动方向" action:@selector(toggleSwipeDirection:) key:@""]];
    [viewMenu addItem:[self itemWithTitle:@"在 Finder 中显示" action:@selector(revealInFinder:) key:@"r"]];
    [viewMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *fullScreen = [self itemWithTitle:@"进入全屏幕" action:@selector(toggleFullScreen:) key:@"f"];
    fullScreen.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    [viewMenu addItem:fullScreen];
    viewMenuItem.submenu = viewMenu;
    [mainMenu addItem:viewMenuItem];

    // 窗口
    NSMenuItem *windowMenuItem = [[NSMenuItem alloc] init];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"窗口"];
    [windowMenu addItem:[self itemWithTitle:@"最小化" action:@selector(performMiniaturize:) key:@"m"]];
    [windowMenu addItem:[self itemWithTitle:@"缩放" action:@selector(performZoom:) key:@""]];
    [windowMenu addItem:[NSMenuItem separatorItem]];
    [windowMenu addItem:[self itemWithTitle:@"前置全部窗口" action:@selector(arrangeInFront:) key:@""]];
    windowMenuItem.submenu = windowMenu;
    [mainMenu addItem:windowMenuItem];
    [NSApp setWindowsMenu:windowMenu];

    return mainMenu;
}

@end
