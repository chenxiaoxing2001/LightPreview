#import <Cocoa/Cocoa.h>

#import "LPAppDelegate.h"

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *application = [NSApplication sharedApplication];
        static LPAppDelegate *delegate = nil;
        delegate = [[LPAppDelegate alloc] init];
        application.delegate = delegate;
        [application run];
    }
    return 0;
}
