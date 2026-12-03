#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES3/gl.h>
#include <SDL_events.h>
#include <SDL_scancode.h>
#include <algorithm>
#include <cmath>
#include <vector>
#include "PhoneRuntime.h"
#include "TouchInput.h"

static bool servicingLoadingUI;
extern "C" bool TDMInsideLoadingUI() { return servicingLoadingUI; }

// Mission loading is synchronous in the engine. Give UIKit a turn while the progress
// bar is displayed without allowing nested engine input or another simulation frame.
void TDMServiceLoadingUI() {
    static CFTimeInterval previous;
    const CFTimeInterval now = CACurrentMediaTime();
    if (servicingLoadingUI || now - previous < .05 || !NSThread.isMainThread) return;
    previous = now;
    servicingLoadingUI = true;
    [CATransaction flush];
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, .002, false);
    servicingLoadingUI = false;
}
static UIWindow *portWindow;
static UIWindow *gameWindow() { return portWindow; }
#import "phone_overlay.inl"

static UIView *wheelView;
void TDMWheelLabels(const char *const *labels,int count,int selected) {
    [wheelView removeFromSuperview]; wheelView=nil;
    if (!count || !portWindow) return;
    CGRect safe=UIEdgeInsetsInsetRect(portWindow.bounds,portWindow.safeAreaInsets);
    CGFloat radius=MIN(125,CGRectGetHeight(safe)*.31);
    CGPoint center=CGPointMake(CGRectGetMidX(safe),CGRectGetMidY(safe));
    wheelView=[[UIView alloc] initWithFrame:portWindow.bounds]; wheelView.userInteractionEnabled=NO;
    [portWindow addSubview:wheelView];
    for(int i=0;i<count;i++) {
        double a=i*2*M_PI/count;
        UILabel *label=[[UILabel alloc] initWithFrame:CGRectMake(0,0,100,32)];
        label.center=CGPointMake(center.x+radius*sin(a),center.y-radius*cos(a));
        label.text=[NSString stringWithUTF8String:labels[i]];
        label.textColor=(i==selected)?UIColor.yellowColor:UIColor.whiteColor;
        label.textAlignment=NSTextAlignmentCenter; label.adjustsFontSizeToFitWidth=YES;
        label.backgroundColor=[UIColor colorWithWhite:.04 alpha:.76]; label.layer.cornerRadius=6;
        label.clipsToBounds=YES; [wheelView addSubview:label];
    }
}

static Uint32 phoneTicks() { return Uint32(CACurrentMediaTime()*1000); }
static int g_clientWidth=1, g_clientHeight=1, g_width=1, g_height=1, g_buttons;
static void viewport(int &x,int &y,int &w,int &h) { x=y=0; w=g_clientWidth; h=g_clientHeight; }
static int key_scan(SDL_Scancode key) { return key; }
static void DarkInputKey(int,bool down) { TDMPhoneEscape(down); }
static void DarkInputMouseRelative(int dx,int dy,int) { TDMAddLook(dx,dy); }
int PhoneInventoryHit(float,float,int,int) { return -1; }  // Equipment is addressed by the displayed wheel handles.
#define SDL_GetTicks phoneTicks
#include "phone_touch.inl"
#undef SDL_GetTicks

static bool mantleSent;
void TDMRefreshControls() {
    bool playing=TDMMissionHasInput();
    if (!playing && phonePlaying) TDMResetTouchInput();
    phoneTouchMode(playing);
    bool held=false;
    for (const auto &contact:contacts) if(contact.role==kPhoneJump) {
        held=true;
        if(!mantleSent && phoneTicks()-contact.start>=280) { TDMPhoneMantle(); mantleSent=true; }
    }
    if (!held) mantleSent=false;
}
extern "C" void TDMMenuTouch(float x,float y,bool down,bool moving);
// A mission's "click to start" screen is a player overlay, separate from the session menu.
static SDL_FingerID readyContact;
static void routeFinger(const SDL_Event &event) {
    const auto &touch = event.tfinger;
    if (event.type == SDL_FINGERDOWN && TDMWaitingForPlayer()) {
        if (!readyContact) {
            readyContact = touch.fingerId;
            TDMReadyButton(1);
        }
        return;
    }
    if (readyContact && touch.fingerId == readyContact) {
        if (event.type == SDL_FINGERUP) {
            TDMReadyButton(0);
            readyContact = 0;
        }
        return;
    }
    if (!phoneTouchEvent(event))
        TDMMenuTouch(touch.x, touch.y, event.type != SDL_FINGERUP, event.type == SDL_FINGERMOTION);
}
@interface TDMView : UIView
@end
@implementation TDMView
+ (Class)layerClass { return CAEAGLLayer.class; }
- (void)didMoveToWindow { [super didMoveToWindow]; if (self.window) portWindow=self.window; }
- (void)route:(NSSet<UITouch *> *)touches type:(Uint32)type {
    if (servicingLoadingUI) return;
    CGRect bounds=self.bounds;
    if (CGRectIsEmpty(bounds)) return;
    g_width=g_clientWidth=MAX(1,int(bounds.size.width));
    g_height=g_clientHeight=MAX(1,int(bounds.size.height));
    for(UITouch *touch in touches) {
        CGPoint pos=[touch locationInView:self];
        SDL_Event event={}; event.type=type;
        event.tfinger.timestamp=phoneTicks();
        event.tfinger.fingerId=(SDL_FingerID)(uintptr_t)(__bridge void *)touch;
        event.tfinger.x=pos.x/bounds.size.width; event.tfinger.y=pos.y/bounds.size.height;
        routeFinger(event);
    }
}
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event { [self route:touches type:SDL_FINGERDOWN]; }
- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event { [self route:touches type:SDL_FINGERMOTION]; }
- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event { [self route:touches type:SDL_FINGERUP]; }
- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    readyContact=0; phoneTouchMode(false); TDMResetTouchInput(); TDMMenuTouch(0,0,false,false);
}
@end
static TDMView *surface;
static EAGLContext *context;
static GLuint drawableFbo,colorBuffer,depthBuffer;
extern "C" UIView *TDMNewSurface() {
    surface=[TDMView new]; surface.multipleTouchEnabled=YES;
#if TARGET_OS_SIMULATOR
    surface.contentScaleFactor=1;
#else
    surface.contentScaleFactor=UIScreen.mainScreen.scale;
#endif
    CAEAGLLayer *layer=(CAEAGLLayer *)surface.layer; layer.opaque=YES;
    return surface;
}
extern "C" void TDMReleaseSurface() {
    if (!context) return;
    [EAGLContext setCurrentContext:context];
    glDeleteRenderbuffers(1,&colorBuffer); glDeleteRenderbuffers(1,&depthBuffer);
    glDeleteFramebuffers(1,&drawableFbo);
    colorBuffer=depthBuffer=drawableFbo=0;
    [EAGLContext setCurrentContext:nil]; context=nil;
}
extern "C" bool TDMDisplaySize(int *width,int *height) {
    CGRect bounds=surface.bounds;
    *width=int(CGRectGetWidth(bounds)*surface.contentScaleFactor);
    *height=int(CGRectGetHeight(bounds)*surface.contentScaleFactor);
    return *width>0 && *height>0;
}
extern "C" bool TDMCreateSurface(int *width,int *height) {
    if (!surface.window) return false;
    TDMReleaseSurface();
#if TARGET_OS_SIMULATOR
    // The hosted Intel simulator rasterizes fragment shaders on the CPU. Keep
    // UIKit and all gesture bounds at the native point size while testing the scene.
    surface.contentScaleFactor = 256.0 / MAX(1.0, MAX(surface.bounds.size.width, surface.bounds.size.height));
    surface.layer.contentsScale = surface.contentScaleFactor;
#endif
    context=[[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES3];
    if (!context || ![EAGLContext setCurrentContext:context]) return false;
    glGenFramebuffers(1,&drawableFbo); glBindFramebuffer(GL_FRAMEBUFFER,drawableFbo);
    glGenRenderbuffers(1,&colorBuffer); glBindRenderbuffer(GL_RENDERBUFFER,colorBuffer);
    if (![context renderbufferStorage:GL_RENDERBUFFER fromDrawable:(CAEAGLLayer *)surface.layer]) { TDMReleaseSurface(); return false; }
    glGetRenderbufferParameteriv(GL_RENDERBUFFER,GL_RENDERBUFFER_WIDTH,width);
    glGetRenderbufferParameteriv(GL_RENDERBUFFER,GL_RENDERBUFFER_HEIGHT,height);
#if TARGET_OS_SIMULATOR
    NSLog(@"Training drawable %d x %d", *width, *height);
#endif
    glFramebufferRenderbuffer(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_RENDERBUFFER,colorBuffer);
    glGenRenderbuffers(1,&depthBuffer); glBindRenderbuffer(GL_RENDERBUFFER,depthBuffer);
    glRenderbufferStorage(GL_RENDERBUFFER,GL_DEPTH24_STENCIL8,*width,*height);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER,GL_DEPTH_STENCIL_ATTACHMENT,GL_RENDERBUFFER,depthBuffer);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER)!=GL_FRAMEBUFFER_COMPLETE) { TDMReleaseSurface(); return false; }
    return true;
}
extern "C" void TDMReadBuffer(unsigned mode) {
    // EAGL presents a user framebuffer, whose front/back image is color attachment zero.
    glReadBuffer(mode==GL_BACK || mode==GL_FRONT ? GL_COLOR_ATTACHMENT0 : mode);
}
extern "C" unsigned TDMDrawableFBO() { return drawableFbo; }
extern "C" void TDMSetContext(bool active) { [EAGLContext setCurrentContext:active?context:nil]; }
#if TARGET_OS_SIMULATOR
static int sampledColors=-1;
static bool needsSceneSample;
extern "C" int TDMReadScene();
extern "C" int TDMRequestSceneSample() { needsSceneSample=true; return sampledColors; }
#endif
extern "C" void TDMPresentSurface() {
    if (!context) return;
#if TARGET_OS_SIMULATOR
    if (needsSceneSample) { sampledColors=TDMReadScene(); needsSceneSample=false; }
#endif
    glBindRenderbuffer(GL_RENDERBUFFER,colorBuffer);
    [context presentRenderbuffer:GL_RENDERBUFFER];
}

#if TARGET_OS_SIMULATOR
extern "C" void TDMReplayReadyTap(bool pressed) {
    SDL_Event event={};
    event.type=pressed ? SDL_FINGERDOWN : SDL_FINGERUP;
    event.tfinger.fingerId=99; event.tfinger.timestamp=phoneTicks();
    event.tfinger.x=.5f; event.tfinger.y=.5f;
    routeFinger(event);
}
// Feed the same normalized finger events as UIView's touches, against the live overlay geometry.
extern "C" void TDMReplayFinger(int role,int phase,float dx,float dy) {
    if (!phoneHUD || phoneHUD.hidden) return;
    CGFloat w=phoneHUD.bounds.size.width,h=phoneHUD.bounds.size.height;
    CGPoint p=role==kPhoneMove ? CGPointMake(w*.25,h*.60) :
              role==kPhoneLook ? CGPointMake(w*.6,h*.39) :
              CGPointMake(CGRectGetMidX(touchBoxes[role]),CGRectGetMidY(touchBoxes[role]));
    SDL_Event e={};
    e.type=phase==0?SDL_FINGERDOWN:phase==1?SDL_FINGERMOTION:SDL_FINGERUP;
    e.tfinger.fingerId=role+100;
    e.tfinger.timestamp=phoneTicks();
    e.tfinger.x=(p.x+dx)/w; e.tfinger.y=(p.y+dy)/h;
    routeFinger(e);
}
extern "C" int TDMActiveWheel() { return wheelRing; }
extern "C" int TDMReadScene() {
    GLint read=0;
    glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING,&read);
    glBindFramebuffer(GL_READ_FRAMEBUFFER,drawableFbo);
    glReadBuffer(GL_COLOR_ATTACHMENT0);
    int samples=0, varied=0;
    unsigned char first[4]{}, pixel[4]{};
    GLint oldPack=0;
    glGetIntegerv(GL_PIXEL_PACK_BUFFER_BINDING,&oldPack); glBindBuffer(GL_PIXEL_PACK_BUFFER,0);
    for(int y=1;y<=5;y++) for(int x=1;x<=7;x++) {
        glReadPixels(int(CGRectGetWidth(surface.bounds)*surface.contentScaleFactor*x/8),
                     int(CGRectGetHeight(surface.bounds)*surface.contentScaleFactor*y/6),1,1,GL_RGBA,GL_UNSIGNED_BYTE,pixel);
        if (samples++==0) memcpy(first,pixel,4);
        if (abs(int(pixel[0])-first[0])+abs(int(pixel[1])-first[1])+abs(int(pixel[2])-first[2])>12) ++varied;
    }
    glBindBuffer(GL_PIXEL_PACK_BUFFER,oldPack); glBindFramebuffer(GL_READ_FRAMEBUFFER,read);
    return varied;
}
#endif
