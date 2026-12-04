#import <UIKit/UIKit.h>
#import "PhoneResources.h"

static UIWindow *gameWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes)
        if ([scene isKindOfClass:UIWindowScene.class])
            for (UIWindow *w in ((UIWindowScene *)scene).windows)
                if (w.isKeyWindow) return w;
    for (UIWindow *w in UIApplication.sharedApplication.windows) if (w.isKeyWindow) return w;
    return nil;
}

enum PhoneRenderer { PhoneOriginal = 0, PhoneTraced, PhoneEnhanced };

static NSInteger chooseShadowQuality(UIViewController *root) {
    NSArray<NSString *> *keys = @[@"low", @"balanced", @"high"];
    NSArray<NSString *> *titles = @[@"Low · 4 lights", @"Balanced · 8 lights", @"High · 12 lights"];
    NSString *previous = [NSUserDefaults.standardUserDefaults stringForKey:@"ThiefEnhancedQuality"] ?: @"balanced";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Enhanced Lighting"
        message:@"Higher settings draw more lights and sharper shadows."
        preferredStyle:UIAlertControllerStyleAlert];
    __block NSInteger choice = -1;
    for (NSInteger i = 0; i < (NSInteger)keys.count; ++i) {
        UIAlertAction *action = [UIAlertAction actionWithTitle:titles[i] style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *sender) { choice = i; }];
        [alert addAction:action];
        if ([previous isEqualToString:keys[i]]) alert.preferredAction = action;
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Back" style:UIAlertActionStyleCancel
        handler:^(UIAlertAction *sender) { choice = -2; }]];
    [root presentViewController:alert animated:NO completion:nil];
    while (choice == -1 || alert.presentingViewController)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    if (choice >= 0) {
        [NSUserDefaults.standardUserDefaults setObject:keys[choice] forKey:@"ThiefEnhancedQuality"];
        setenv("THIEF_PHONE_LIGHT_QUALITY", keys[choice].UTF8String, 1);
    }
    return choice;
}

double ThiefPhoneScreenScale(void *metalView) {
    UIView *view = (__bridge UIView *)metalView;
    return view.window.screen.nativeScale;
}

int ThiefPhoneSetup(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *docs = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *log = [docs URLByAppendingPathComponent:@"Thief2-last-launch.log"];
    // Give each launch a fresh inode so the previous renderer's hard link
    // keeps its log after switching modes or restarting a frozen guest.
    [fm removeItemAtURL:log error:nil];
    freopen(log.fileSystemRepresentation,"w",stderr);
    setvbuf(stderr,NULL,_IOLBF,0);
    NSURL *gameLink = [docs URLByAppendingPathComponent:@"Thief2" isDirectory:YES];
    [fm createDirectoryAtURL:gameLink withIntermediateDirectories:YES attributes:nil error:nil];
    UIWindow *setupWindow;
    UIWindowScene *scene=(UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    if ([scene isKindOfClass:UIWindowScene.class]) setupWindow=[[UIWindow alloc] initWithWindowScene:scene];
    else setupWindow=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    setupWindow.rootViewController=[UIViewController new];
    setupWindow.windowLevel=UIWindowLevelAlert;
    [setupWindow makeKeyAndVisible];
    BOOL ready = NO;
    for (;;) {
        NSURL *game = gameLink.URLByResolvingSymlinksInPath;
        NSString *issue = ThiefPhoneDataIssue(game);
        ready = issue == nil;
        fprintf(stderr, "[iphone data] root=%s; %s\n", game.fileSystemRepresentation,
            issue ? issue.UTF8String : "configuration and interface resources found");
        NSString *message = ready
            ? @"Enhanced Lighting adds realtime lights and shadows without path tracing.\n\nIn a mission, drag left to walk and right to look. Hold Attack and drag to aim. Hold equipment for its wheel. Swipe anywhere in the lower-right rectangle. Swipe down to crouch. Swipe up to stand, or jump if already standing. Hold after the upward jump swipe to mantle. Double-tap a top corner to lean."
            : [NSString stringWithFormat:@"%@\n\nCopy the complete installed PC game into Thief2, including its res folder. cam.cfg, dark.cfg and miss8.mis belong directly inside Thief2. In LiveContainer, use this app's existing data folder. Then tap Check Again.", issue];
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Thief II Metal" message:message preferredStyle:UIAlertControllerStyleAlert];
        __block int selection = -1;
        [alert addAction:[UIAlertAction actionWithTitle:ready ? @"Play · Original Lighting" : @"Check Again" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){selection=PhoneOriginal;}]];
        if (ready)
            [alert addAction:[UIAlertAction actionWithTitle:@"Play · Enhanced Lighting" style:UIAlertActionStyleDefault
                handler:^(UIAlertAction *sender) { selection = PhoneEnhanced; }]];
        if (ready && [fm fileExistsAtPath:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks/RTGL1.framework/RTGL1"]])
            [alert addAction:[UIAlertAction actionWithTitle:@"Play · Path Tracing" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){selection=PhoneTraced;}]];
        UIViewController *root = setupWindow.rootViewController;
        if (!root) return 0;
#if TARGET_OS_SIMULATOR
        // Automated guest-data launch still goes through the normal import check.
        const char *testMode = getenv("THIEF_TEST_RENDERER");
        if (ready && getenv("THIEF_VERIFY_ARCHIVE_FONT")) selection = PhoneOriginal;
        if (ready && testMode && !strcmp(testMode, "original")) selection = PhoneOriginal;
        if (ready && testMode && !strcmp(testMode, "enhanced")) selection = PhoneEnhanced;
#endif
        if (selection < 0) [root presentViewController:alert animated:NO completion:nil];
        while (selection < 0) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        while (alert.presentingViewController) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        if (ready) {
            setenv("DARK_GAME_PATH",game.fileSystemRepresentation,1);
            unsetenv("THIEF_PHONE_LIGHT_QUALITY");
            if (selection == PhoneEnhanced) {
#if TARGET_OS_SIMULATOR
                if (testMode && !strcmp(testMode, "enhanced"))
                    setenv("THIEF_PHONE_LIGHT_QUALITY", "balanced", 1);
                else
#endif
                if (chooseShadowQuality(root) < 0) continue;
            }
            NSString *modeLog = selection == PhoneTraced ? @"Thief2-path-tracing.log" :
                selection == PhoneEnhanced ? @"Thief2-enhanced.log" : @"Thief2-original.log";
            NSURL *saved = [docs URLByAppendingPathComponent:modeLog];
            [fm removeItemAtURL:saved error:nil];
            NSError *linkError = nil;
            if (![fm linkItemAtURL:log toURL:saved error:&linkError])
                fprintf(stderr, "[iphone] Could not keep per-mode log: %s\n", linkError.localizedDescription.UTF8String);
            setenv("THIEF_RT", selection == PhoneTraced ? "1" : "0", 1);
            fprintf(stderr, "[iphone] Selected %s\n",
                selection == PhoneTraced ? "Path Tracing" : selection == PhoneEnhanced ? "Enhanced Lighting" : "Original Lighting");
            setupWindow.hidden=YES;
            return 1;
        }
    }
}
#include "phone_overlay.inl"
