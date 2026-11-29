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

int ThiefPhoneSetup(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *docs = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *log = [docs URLByAppendingPathComponent:@"Thief2-last-launch.log"];
    freopen(log.fileSystemRepresentation,"w",stderr);
    setvbuf(stderr,NULL,_IOLBF,0);
    NSURL *game = [docs URLByAppendingPathComponent:@"Thief2" isDirectory:YES];
    [fm createDirectoryAtURL:game withIntermediateDirectories:YES attributes:nil error:nil];
    UIWindow *setupWindow;
    UIWindowScene *scene=(UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    if ([scene isKindOfClass:UIWindowScene.class]) setupWindow=[[UIWindow alloc] initWithWindowScene:scene];
    else setupWindow=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    setupWindow.rootViewController=[UIViewController new];
    setupWindow.windowLevel=UIWindowLevelAlert;
    [setupWindow makeKeyAndVisible];
    BOOL ready = NO;
    for (;;) {
        NSString *issue = ThiefPhoneDataIssue(game);
        ready = issue == nil;
        fprintf(stderr, "[iphone data] root=%s; %s\n", game.fileSystemRepresentation,
            issue ? issue.UTF8String : "configuration and interface resources found");
        NSString *message = ready
            ? @"Original Lighting uses the game's original lighting. Path Tracing uses Metal. Enhanced realtime lighting without path tracing is not available yet.\n\nIn a mission, drag left to walk and right to look. Use the labeled action buttons."
            : [NSString stringWithFormat:@"%@\n\nCopy the complete installed PC game into Thief2, including its res folder. cam.cfg, dark.cfg and miss8.mis belong directly inside Thief2. In LiveContainer, use this app's existing data folder. Then tap Check Again.", issue];
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Thief II Metal" message:message preferredStyle:UIAlertControllerStyleAlert];
        __block int selection = -1;
        [alert addAction:[UIAlertAction actionWithTitle:ready ? @"Play · Original Lighting" : @"Check Again" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){selection=0;}]];
        if (ready && [fm fileExistsAtPath:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks/RTGL1.framework/RTGL1"]])
            [alert addAction:[UIAlertAction actionWithTitle:@"Play · Path Tracing" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){selection=1;}]];
        UIViewController *root = setupWindow.rootViewController;
        if (!root) return 0;
        [root presentViewController:alert animated:NO completion:nil];
        while (selection < 0) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        while (alert.presentingViewController) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        if (ready) {
            setenv("DARK_GAME_PATH",game.fileSystemRepresentation,1);
            setenv("THIEF_RT",selection == 1 ? "1" : "0",1);
            setupWindow.hidden=YES;
            return 1;
        }
    }
}
void ThiefPhoneOverlay(int visible) {
    static UIView *hud;
    UIWindow *w=gameWindow();
    if (!w || !visible) { hud.hidden=YES; return; }
    if (hud.superview!=w) {
        [hud removeFromSuperview]; hud=[[UIView alloc] initWithFrame:w.bounds];
        hud.userInteractionEnabled=NO; hud.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        [w addSubview:hud];
        NSArray *titles=@[@"Menu",@"Crouch",@"Jump",@"Weapon",@"Use",@"Attack"];
        for (NSString *title in titles) {
            UILabel *l=[UILabel new]; l.text=title; l.textAlignment=NSTextAlignmentCenter;
            l.font=[UIFont boldSystemFontOfSize:14]; l.textColor=UIColor.whiteColor;
            l.backgroundColor=[UIColor colorWithWhite:0 alpha:0.42]; [hud addSubview:l];
        }
    }
    hud.hidden=NO;
    CGFloat width=hud.bounds.size.width, height=hud.bounds.size.height;
    CGFloat xs[]={.10,.28,.90,.10,.72,.90}; CGFloat ys[]={.09,.09,.09,.89,.89,.89};
    for (NSUInteger i=0;i<hud.subviews.count;i++) hud.subviews[i].frame=CGRectMake(width*xs[i]-37,height*ys[i]-15,74,30);
}
