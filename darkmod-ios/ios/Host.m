#import <UIKit/UIKit.h>
#import <AVFAudio/AVFAudio.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <QuartzCore/QuartzCore.h>
#import "GameData.h"

extern UIView *TDMNewSurface(void);
extern int TDMStartEngine(const char *path,int training);
extern void TDMTrainingFrame(void);
extern _Bool TDMInsideLoadingUI(void);
extern void TDMEngineFrame(void);

@interface TDMController : UIViewController <UIDocumentPickerDelegate>
@end
@implementation TDMController {
    CADisplayLink *_display;
    BOOL _starting;
    BOOL _training;
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (BOOL)prefersStatusBarHidden { return YES; }
- (void)loadView { self.view=TDMNewSurface(); }
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_display || _starting || self.presentedViewController) return;
#if TARGET_OS_SIMULATOR
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--verify-import-training"]) {
        _starting=YES;
        NSURL *source=[[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
            URLByAppendingPathComponent:@"training-import" isDirectory:YES];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
            NSError *error=nil;
            BOOL ok=TDMImportGameFolder(source,&error);
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_starting=NO;
                if (ok) { [self launch]; return; }
                NSLog(@"Training data import failed: %@",error);
                [self chooseData:error.localizedDescription ?: @"The Training Mission could not be imported."];
            });
        });
        return;
    }
#endif
    [self chooseData:nil];
}
- (void)chooseData:(NSString *)issue {
    NSError *error=nil;
    NSURL *root=TDMGameDirectory(&error);
    if (!issue && TDMHasGameData(root)) { [self launch]; return; }
    NSString *message=issue ?: error.localizedDescription ?: @"Import your Dark Mod installation folder, including its .pk4 files and fms folder. You can also copy it into Documents/darkmod in this app’s LiveContainer guest.";
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"The Dark Mod" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Choose game folder" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
        picker.delegate=self; [self presentViewController:picker animated:YES completion:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Check Documents again" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        dispatch_async(dispatch_get_main_queue(),^{[self chooseData:nil];});
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    dispatch_async(dispatch_get_main_queue(),^{[self chooseData:nil];});
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    _starting=YES;
    UIAlertController *progress=[UIAlertController alertControllerWithTitle:@"Importing game data" message:@"Copying the selected installation into this app." preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:progress animated:YES completion:nil];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSError *error=nil; BOOL ok=TDMImportGameFolder(urls.firstObject,&error);
        dispatch_async(dispatch_get_main_queue(),^{
            [progress dismissViewControllerAnimated:NO completion:^{
                self->_starting=NO;
                [self chooseData:ok?nil:(error.localizedDescription ?: @"Import could not be completed.")];
            }];
        });
    });
}
- (void)launch {
    if (_display || _starting) return;
    _starting=YES;
    NSURL *root=TDMGameDirectory(nil);
    NSURL *shaders=[NSBundle.mainBundle URLForResource:@"z_tdm_ios" withExtension:@"pk4"];
    NSURL *target=[root URLByAppendingPathComponent:@"z_tdm_ios.pk4"];
    NSError *error=nil;
    if (![NSFileManager.defaultManager fileExistsAtPath:target.path]) {
        if (!shaders || ![NSFileManager.defaultManager copyItemAtURL:shaders toURL:target error:&error]) {
            _starting=NO; [self chooseData:error.localizedDescription ?: @"The iOS shader pack could not be installed."]; return;
        }
    } else {
        NSData *pack=[NSData dataWithContentsOfURL:shaders options:0 error:&error];
        if (!pack || ![pack writeToURL:target options:NSDataWritingAtomic error:&error]) {
            _starting=NO; [self chooseData:error.localizedDescription]; return;
        }
    }
#if TARGET_OS_SIMULATOR
    _training = [NSProcessInfo.processInfo.arguments containsObject:@"--verify-import-training"];
#endif
    AVAudioSession *audio=AVAudioSession.sharedInstance;
    NSError *audioError=nil;
    if (![audio setCategory:AVAudioSessionCategoryPlayback error:&audioError] ||
        ![audio setActive:YES error:&audioError]) NSLog(@"Dark Mod audio session: %@",audioError);
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(audioInterrupted:)
        name:AVAudioSessionInterruptionNotification object:audio];
    if (!TDMStartEngine(root.fileSystemRepresentation,_training)) {
        _starting=NO; [self chooseData:@"The engine could not start. Open DarkMod-last-launch.log in this guest’s Documents folder."]; return;
    }
    _display=[CADisplayLink displayLinkWithTarget:self selector:@selector(frame:)];
    [_display addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes]; _starting=NO;
}
- (void)audioInterrupted:(NSNotification *)note {
    NSDictionary *info=note.userInfo;
    if ([info[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue]!=AVAudioSessionInterruptionTypeEnded ||
        !([info[AVAudioSessionInterruptionOptionKey] unsignedIntegerValue]&AVAudioSessionInterruptionOptionShouldResume)) return;
    NSError *error=nil;
    if (![AVAudioSession.sharedInstance setActive:YES error:&error]) NSLog(@"Dark Mod audio resume: %@",error);
}
- (void)frame:(CADisplayLink *)link {
    if (TDMInsideLoadingUI()) return;
    UIApplicationState state=UIApplication.sharedApplication.applicationState;
#if TARGET_OS_SIMULATOR
    static NSInteger previousState=-1;
    static BOOL firstFrame=YES;
    if (_training && previousState!=state) {
        NSLog(@"Training display link, application state %ld", (long)state);
        previousState=state;
    }
#endif
    if (state!=UIApplicationStateActive) return;
    TDMEngineFrame();
#if TARGET_OS_SIMULATOR
    if (_training) {
        if (firstFrame) { NSLog(@"First engine frame completed"); firstFrame=NO; }
        TDMTrainingFrame();
    }
#endif
}
@end
@interface TDMAppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation TDMAppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=[TDMController new]; [self.window makeKeyAndVisible]; return YES;
}
@end
int main(int argc,char **argv) {
    @autoreleasepool { return UIApplicationMain(argc,argv,nil,NSStringFromClass(TDMAppDelegate.class)); }
}
void TDMOpenURL(const char *raw) {
    if (!raw) return;
    NSURL *url=[NSURL URLWithString:[NSString stringWithUTF8String:raw]];
    if (!([url.scheme isEqual:@"http"] || [url.scheme isEqual:@"https"])) return;
    dispatch_async(dispatch_get_main_queue(),^{ [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil]; });
}
