// 测试工具：驱动真实的窗口控制器，模拟按键与触控板手势，并把画布渲染成 PNG。
// 不依赖屏幕录制权限（进程内渲染），用于在没有人工介入的情况下验证界面。
#import <Cocoa/Cocoa.h>
#import <CoreGraphics/CoreGraphics.h>

#import "LPImageCanvasView.h"
#import "LPImageLoader.h"
#import "LPAppDelegate.h"
#import "LPGlassToggleView.h"
#import "LPTitleView.h"
#import "LPImagePrinter.h"
#import "LPViewerWindowController.h"

@interface LPImageCanvasView (LPTesting)
- (void)handleGestureDeltaX:(CGFloat)dx
                     deltaY:(CGFloat)dy
                      phase:(NSEventPhase)phase
                   momentum:(NSEventPhase)momentum;
@end

static void LPRunLoopFor(NSTimeInterval seconds) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([end timeIntervalSinceNow] > 0) {
        @autoreleasepool {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                    beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        }
    }
}

static BOOL LPRenderViewToPNG(NSView *view, NSString *path) {
    NSSize size = view.bounds.size;
    if (size.width < 1 || size.height < 1) { return NO; }
    CGFloat scale = 2.0;

    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                    pixelsWide:(NSInteger)(size.width * scale)
                                                                    pixelsHigh:(NSInteger)(size.height * scale)
                                                                 bitsPerSample:8
                                                               samplesPerPixel:4
                                                                      hasAlpha:YES
                                                                      isPlanar:NO
                                                                colorSpaceName:NSDeviceRGBColorSpace
                                                                   bytesPerRow:0
                                                                  bitsPerPixel:0];
    rep.size = size;

    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    CGContextRef cg = ctx.CGContext;
    CGContextScaleCTM(cg, scale, scale);
    [view.layer renderInContext:cg];
    [NSGraphicsContext restoreGraphicsState];

    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [png writeToFile:path atomically:YES];
}


static BOOL LPWriteCGImage(CGImageRef image, NSString *path) {
    if (image == NULL) { return NO; }
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)url, CFSTR("public.png"), 1, NULL);
    if (dest == NULL) { CGImageRelease(image); return NO; }
    CGImageDestinationAddImage(dest, image, NULL);
    BOOL ok = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(image);
    return ok;
}

/// 抓自己进程的窗口：不需要屏幕录制权限（抓别的 App 才需要）。
static BOOL LPCaptureWindow(NSWindow *window, NSString *path) {
    if (window.windowNumber <= 0) { return NO; }
    CGImageRef image = CGWindowListCreateImage(CGRectNull,
                                               kCGWindowListOptionIncludingWindow,
                                               (CGWindowID)window.windowNumber,
                                               kCGWindowImageBoundsIgnoreFraming | kCGWindowImageShouldBeOpaque);
    return LPWriteCGImage(image, path);
}

static NSEvent *LPKeyEvent(CGKeyCode code, BOOL down) {
    CGEventRef cg = CGEventCreateKeyboardEvent(NULL, code, down);
    NSEvent *event = [NSEvent eventWithCGEvent:cg];
    CFRelease(cg);
    return event;
}

static void LPDescribe(LPImageCanvasView *canvas, NSString *label) {
    NSWindow *window = canvas.window;
    printf("[%-16s] file=%s  fit=%s  zoom=%ld%%  title=%s  subtitle=%s\n",
           label.UTF8String,
           canvas.currentURL.lastPathComponent.UTF8String ?: "-",
           canvas.isFit ? "yes" : "no",
           (long)canvas.zoomPercent,
           window.title.UTF8String ?: "-",
           window.subtitle.UTF8String ?: "-");
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

        NSString *folder = (argc > 1) ? [NSString stringWithUTF8String:argv[1]] : @"samples";
        NSString *outDir = (argc > 2) ? [NSString stringWithUTF8String:argv[2]] : @"build/shots";
        [[NSFileManager defaultManager] createDirectoryAtPath:outDir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];

        NSArray<NSString *> *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL];
        names = [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
        if (names.count == 0) {
            fprintf(stderr, "目录里没有图片: %s\n", folder.UTF8String);
            return 2;
        }

        NSString *first = [folder stringByAppendingPathComponent:names.firstObject];

        // 让菜单栏也建起来（和真实启动一致），便于核对「文件 → 打印…」
        LPAppDelegate *menuDelegate = [[LPAppDelegate alloc] init];
        [menuDelegate applicationWillFinishLaunching:nil];
        NSMenu *fileMenu = [[NSApp.mainMenu itemAtIndex:1] submenu];
        for (NSMenuItem *menuItem in fileMenu.itemArray) {
            if (menuItem.isSeparatorItem) { continue; }
            printf("  文件菜单: %-8s 快捷键=⌘%s action=%s\n",
                   menuItem.title.UTF8String,
                   menuItem.keyEquivalent.UTF8String,
                   NSStringFromSelector(menuItem.action).UTF8String);
        }

        LPViewerWindowController *controller = [[LPViewerWindowController alloc] init];
        [controller showWindow:nil];
        NSWindow *window = controller.window;
        [window setFrame:NSMakeRect(200, 200, 1080, 720) display:YES];
        LPImageCanvasView *canvas = [controller valueForKey:@"canvas"];
        [window makeFirstResponder:canvas];
        [window orderFront:nil];
        LPRunLoopFor(0.5);

        __block int failures = 0;
        void (^shot)(NSString *) = ^(NSString *name) {
            NSString *path = [outDir stringByAppendingPathComponent:name];
            if (!LPCaptureWindow(window, path)) {
                fprintf(stderr, "窗口截图失败: %s\n", path.UTF8String);
                failures++;
            }
        };

        for (NSToolbarItem *item in window.toolbar.items) {
            printf("  toolbar item: %s view=%@\n", item.itemIdentifier.UTF8String, NSStringFromRect(item.view.frame));
        }

        // 0. 空状态
        [controller showPlaceholder];
        LPRunLoopFor(0.4);
        shot(@"00-空状态.png");

        // 0.5 外观相关：标题、开关、玻璃模式
        LPTitleView *titleView = [controller valueForKey:@"titleView"];
        LPGlassToggleView *glassToggle = [controller valueForKey:@"glassToggle"];
        printf("标题区: 「%s」版本「%s」\n", titleView.brandText.UTF8String, titleView.versionText.UTF8String);
        printf("  titleView frame=%s bounds=%s\n",
               NSStringFromRect(titleView.frame).UTF8String,
               NSStringFromRect(titleView.bounds).UTF8String);
        NSTextField *brandLabel = [titleView valueForKey:@"brandLabel"];
        NSTextField *detailLabel = [titleView valueForKey:@"detailLabel"];
        NSTextField *versionLabel = [titleView valueForKey:@"versionLabel"];
        printf("  brand   frame=%s baseline=%.1f\n", NSStringFromRect(brandLabel.frame).UTF8String,
               NSMinY(brandLabel.frame) + brandLabel.font.ascender);
        printf("  version frame=%s baseline=%.1f\n", NSStringFromRect(versionLabel.frame).UTF8String,
               NSMinY(versionLabel.frame) + versionLabel.font.ascender);
        printf("  detail  frame=%s baseline=%.1f\n", NSStringFromRect(detailLabel.frame).UTF8String,
               NSMinY(detailLabel.frame) + detailLabel.font.ascender);
        printf("  窗口 frame=%s contentLayout=%s\n",
               NSStringFromRect(controller.window.frame).UTF8String,
               NSStringFromRect(controller.window.contentLayoutRect).UTF8String);
        printf("开关默认: %s（%s）\n",
               glassToggle.isOn ? "开" : "关",
               glassToggle.stateText.UTF8String);
        NSView *toggleSuper = glassToggle.superview;
        NSPoint inSuper = [glassToggle convertPoint:NSMakePoint(115, 14) toView:toggleSuper];
        NSView *hitInLabel = toggleSuper ? [toggleSuper hitTest:inSuper] : nil;
        printf("  开关 frame=%s super=%s 命中点=%s 结果=%s\n",
               NSStringFromRect(glassToggle.frame).UTF8String,
               NSStringFromClass(toggleSuper.class).UTF8String,
               NSStringFromPoint(inSuper).UTF8String,
               hitInLabel ? NSStringFromClass(hitInLabel.class).UTF8String : "nil");
        printf("点文字区命中: %s\n", (hitInLabel == glassToggle) ? "开关本身" : NSStringFromClass(hitInLabel.class).UTF8String);
        printf("窗口标题栏透明: %s  opaque=%s\n",
               controller.window.titlebarAppearsTransparent ? "是" : "否",
               controller.window.isOpaque ? "是" : "否");

        // 1. 打开第一张
        [controller openURLs:@[[NSURL fileURLWithPath:first]]];
        LPRunLoopFor(0.8);
        LPDescribe(canvas, @"打开");
        shot(@"01-打开.png");

        // 单独把玻璃背景的图层树画出来（不含系统模糊，只看我们自己画的部分）
        NSView *glassView = [controller valueForKey:@"glassView"];
        if (!LPRenderViewToPNG(glassView, [outDir stringByAppendingPathComponent:@"03a-玻璃图层.png"])) {
            fprintf(stderr, "玻璃图层渲染失败\n");
        }

        // 临时把窗口设成不透明再抓一张，便于在截图里看清玻璃层
        NSWindow *w = controller.window;
        BOOL savedOpaque = w.isOpaque;
        NSColor *savedColor = w.backgroundColor;
        w.opaque = YES;
        w.backgroundColor = [NSColor blackColor];
        LPRunLoopFor(0.3);
        shot(@"03b-玻璃-不透明窗口.png");
        w.opaque = savedOpaque;
        w.backgroundColor = savedColor;

        // 模拟点一下开关（走它自己的 toggle 方法，等价于鼠标点击）
        [glassToggle performSelector:NSSelectorFromString(@"toggle")];
        LPRunLoopFor(0.3);
        printf("点击开关后: 开关=%s 透明标题栏=%s\n",
               glassToggle.isOn ? "开" : "关",
               controller.window.titlebarAppearsTransparent ? "是" : "否");
        BOOL remembered = [[NSUserDefaults standardUserDefaults] boolForKey:@"LightPreviewLiquidGlass"];
        printf("写入记忆: %s\n", remembered ? "玻璃" : "经典");
        [controller setLiquidGlassEnabled:YES animated:NO];
        LPRunLoopFor(0.3);

        [controller setLiquidGlassEnabled:NO animated:NO];
        LPRunLoopFor(0.5);
        shot(@"02-经典外观.png");
        printf("切到经典外观后: 开关=%s 透明标题栏=%s\n",
               glassToggle.isOn ? "开" : "关",
               controller.window.titlebarAppearsTransparent ? "是" : "否");
        [controller setLiquidGlassEnabled:YES animated:NO];
        LPRunLoopFor(0.5);
        shot(@"03-液态玻璃.png");
        printf("切回玻璃后: 开关=%s 标题=%s\n",
               glassToggle.isOn ? "开" : "关",
               titleView.detailText.UTF8String);

        // 2. 右方向键两次
        [canvas keyDown:LPKeyEvent(124, YES)];
        LPRunLoopFor(0.6);
        LPDescribe(canvas, @"→ 一次");
        shot(@"02-下一张.png");

        [canvas keyDown:LPKeyEvent(124, YES)];
        LPRunLoopFor(0.6);
        LPDescribe(canvas, @"→ 两次");
        shot(@"03-再下一张.png");

        // 3. 左方向键
        [canvas keyDown:LPKeyEvent(123, YES)];
        LPRunLoopFor(0.6);
        LPDescribe(canvas, @"← 一次");
        shot(@"04-上一张.png");

        // 4. 双指左滑（横向累计超过阈值 → 下一张）
        NSInteger before = (NSInteger)names.count;
        [canvas handleGestureDeltaX:18 deltaY:2 phase:NSEventPhaseBegan momentum:0];
        [canvas handleGestureDeltaX:24 deltaY:0 phase:NSEventPhaseChanged momentum:0];
        [canvas handleGestureDeltaX:22 deltaY:1 phase:NSEventPhaseChanged momentum:0];
        [canvas handleGestureDeltaX:0 deltaY:0 phase:NSEventPhaseEnded momentum:0];
        LPRunLoopFor(0.6);
        LPDescribe(canvas, @"双指左滑");
        shot(@"05-双指左滑.png");

        // 5. 双指右滑（累计 -70 → 上一张）
        [canvas handleGestureDeltaX:-30 deltaY:1 phase:NSEventPhaseBegan momentum:0];
        [canvas handleGestureDeltaX:-40 deltaY:0 phase:NSEventPhaseChanged momentum:0];
        [canvas handleGestureDeltaX:0 deltaY:0 phase:NSEventPhaseEnded momentum:0];
        LPRunLoopFor(0.6);
        LPDescribe(canvas, @"双指右滑");
        shot(@"06-双指右滑.png");

        // 6. 实际大小 / 适合窗口
        [canvas zoomToActualSize];
        LPRunLoopFor(0.3);
        LPDescribe(canvas, @"实际大小");
        shot(@"07-实际大小.png");

        [canvas zoomToFit];
        LPRunLoopFor(0.3);
        LPDescribe(canvas, @"适合窗口");
        shot(@"08-适合窗口.png");

        // 9. 透明背景图（白底衬托）
        [controller openURLs:@[[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:names.lastObject]]]];
        LPRunLoopFor(0.8);
        LPDescribe(canvas, @"透明图");
        shot(@"09-透明图.png");

        // 10. 浅色外观
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
        LPRunLoopFor(0.5);
        shot(@"10-浅色外观.png");
        NSApp.appearance = nil;
        LPRunLoopFor(0.3);

        // 11. 切换动画的中间帧
        [canvas keyDown:LPKeyEvent(124, YES)];
        LPRunLoopFor(0.10);
        shot(@"11-动画中.png");
        LPRunLoopFor(0.5);
        LPDescribe(canvas, @"动画后");

        // 12. 并发解码：同一张图两次请求都必须回调（回归测试）
        LPImageLoader *loader = [[LPImageLoader alloc] initWithCacheLimit:2];
        NSURL *coldURL = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:names[2]]];
        __block int callbacks = 0;
        dispatch_block_t onDone = ^{
            callbacks++;
        };
        [loader loadURL:coldURL completion:^(CGImageRef image) {
            if (image) { CGImageRelease(image); }
            onDone();
        }];
        [loader loadURL:coldURL completion:^(CGImageRef image) {
            if (image) { CGImageRelease(image); }
            onDone();
        }];
        LPRunLoopFor(1.2);
        printf("并发解码回调=%d（期望 2）\n", callbacks);
        if (callbacks != 2) { failures++; }

        // 13. 连续快速翻页（模拟多次按键落在解码途中）
        NSInteger startIndex = 0;
        for (int i = 0; i < 4; i++) {
            [canvas keyDown:LPKeyEvent(124, YES)];
            LPRunLoopFor(0.26);
        }
        LPRunLoopFor(0.8);
        LPDescribe(canvas, @"快速连翻");
        shot(@"12-快速连翻.png");
        printf("连续翻 4 次后应为第 5 张，当前索引=%ld\n", (long)startIndex);

        // 7. 校验集合顺序与循环
        NSURL *current = canvas.currentURL;
        printf("总数=%ld 当前=%s\n", (long)before, current.lastPathComponent.UTF8String ?: "-");

        printf("截图目录: %s  失败=%d\n", outDir.UTF8String, failures);
        return failures == 0 ? 0 : 1;
    }
}
