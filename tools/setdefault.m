// 把常用图片类型的默认打开方式设成「轻预览」，并打印设置前后的归属。
//
//   ./build/tools/setdefault --show              查看当前默认
//   ./build/tools/setdefault --set <App 路径>     设置为指定的 App
//
// 用的是 macOS 12 起的 NSWorkspace API，改动由 launchservicesd 落盘（用户级偏好）。
#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSArray<NSString *> *LPCommonImageExtensions(void) {
    // 常用的位图格式；RAW / PSD / SVG 留给各自的专业工具，不动。
    return @[@"jpg", @"jpeg", @"jfif", @"png", @"gif", @"heic", @"heif", @"tif", @"tiff",
             @"bmp", @"webp", @"avif", @"ico"];
}

static NSString *LPAppName(NSURL *appURL) {
    if (appURL == nil) { return @"（无）"; }
    NSBundle *bundle = [NSBundle bundleWithURL:appURL];
    NSString *name = bundle.localizedInfoDictionary[@"CFBundleDisplayName"]
                  ?: bundle.infoDictionary[@"CFBundleDisplayName"]
                  ?: bundle.localizedInfoDictionary[@"CFBundleName"]
                  ?: bundle.infoDictionary[@"CFBundleName"];
    if (name.length > 0) { return name; }
    return appURL.URLByDeletingPathExtension.lastPathComponent ?: appURL.lastPathComponent;
}

static UTType *LPTypeForExtension(NSString *ext) {
    return [UTType typeWithFilenameExtension:ext];
}

static void LPShow(void) {
    NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
    printf("%-6s %-30s %s\n", "扩展名", "类型", "默认打开方式");
    for (NSString *ext in LPCommonImageExtensions()) {
        UTType *type = LPTypeForExtension(ext);
        if (type == nil) { continue; }
        NSURL *appURL = [workspace URLForApplicationToOpenContentType:type];
        printf("%-8s %-30s %s\n", ext.UTF8String, type.identifier.UTF8String, LPAppName(appURL).UTF8String);
    }
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        [NSApplication sharedApplication];

        if (argc < 2 || strcmp(argv[1], "--show") == 0) {
            LPShow();
            return 0;
        }

        if (strcmp(argv[1], "--set") != 0 || argc < 3) {
            fprintf(stderr, "用法: setdefault --show | --set <App 路径>\n");
            return 2;
        }

        NSURL *appURL = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[2]]];
        if (![appURL.pathExtension isEqualToString:@"app"] || ![NSFileManager.defaultManager fileExistsAtPath:appURL.path]) {
            fprintf(stderr, "找不到 App: %s\n", appURL.path.UTF8String);
            return 2;
        }

        printf("目标 App: %s\n\n", appURL.path.UTF8String);
        int failures = 0;

        for (NSString *ext in LPCommonImageExtensions()) {
            UTType *type = LPTypeForExtension(ext);
            if (type == nil) { continue; }

            __block NSError *resultError = nil;
            __block BOOL finished = NO;
            [[NSWorkspace sharedWorkspace] setDefaultApplicationAtURL:appURL
                                                     toOpenContentType:type
                                                    completionHandler:^(NSError *error) {
                resultError = error;
                finished = YES;
            }];

            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
            while (!finished && [deadline timeIntervalSinceNow] > 0) {
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            }

            if (!finished) {
                printf("  %-6s 超时\n", ext.UTF8String);
                failures++;
            } else if (resultError != nil) {
                printf("  %-6s 失败: %s\n", ext.UTF8String, resultError.localizedDescription.UTF8String);
                failures++;
            } else {
                NSURL *now = [[NSWorkspace sharedWorkspace] URLForApplicationToOpenContentType:type];
                BOOL ok = [now.path isEqualToString:appURL.path];
                printf("  %-6s %s → %s%s\n", ext.UTF8String,
                       ok ? "OK  " : "未生效",
                       LPAppName(now).UTF8String,
                       ok ? "" : "（可能被单个文件的“显示简介”覆盖）");
                if (!ok) { failures++; }
            }
        }

        printf("\n失败 %d 项\n", failures);
        return failures == 0 ? 0 : 1;
    }
}
