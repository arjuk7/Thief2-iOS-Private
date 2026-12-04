#import "PhoneControls.h"
#import "PhoneStanceZone.h"

static UIView *phoneHUD;
static UIImageView *icons[kPhoneControlCount];
static UILabel *hint;
static UIView *stanceZone;
static CGRect touchBoxes[kPhoneControlCount];
static int shownWeapon, shownPrompt, activeLean, activeRing = -1;
static BOOL showingCancel;
static NSString *const controlNames[] = {@"", @"", @"attack", @"interact", @"weapon",
    @"item", @"stance", @"left", @"right", @"pause", @"cancel"};

static void positionIcon(int role, CGFloat x, CGFloat y, CGFloat hitWidth, CGFloat hitHeight, CGFloat size)
{
    touchBoxes[role] = CGRectMake(x-hitWidth/2,y-hitHeight/2,hitWidth,hitHeight);
    CGRect frame = CGRectMake(x-size/2,y-size/2,size,size);
    if (!CGRectEqualToRect(icons[role].frame,frame)) {
        icons[role].frame = frame;
        icons[role].layer.cornerRadius = size/2;
    }
}
static UIImage *controlImage(NSString *name)
{
    static NSMutableDictionary *cache;
    if (!cache) cache = [NSMutableDictionary new];
    if (!cache[name]) {
        NSString *path = [NSBundle.mainBundle pathForResource:name ofType:@"png" inDirectory:@"glyphs"];
        if (path) cache[name] = [UIImage imageWithContentsOfFile:path];
    }
    return cache[name];
}
void PhoneDisplay(int weapon, int prompt, int drawing, int lean, int ring)
{
    shownWeapon = weapon; shownPrompt = prompt; showingCancel = drawing;
    activeLean = lean; activeRing = ring;
    if (!phoneHUD || phoneHUD.hidden) return;
    NSString *const prompts[] = {@"interact", @"open", @"take", @"read", @"pick", @"use", @"open"};
    NSString *const labels[] = {@"", @"Open", @"Take", @"Read", @"Pick lock", @"Use item", @"Close"};
    icons[kPhoneAttack].image = controlImage(weapon == kPhoneBow ? @"bow" : weapon == kPhoneSword ? @"sword" : @"attack");
    icons[kPhoneInteract].image = controlImage(prompts[prompt]);
    hint.text = labels[prompt];
    hint.hidden = ring >= 0;
    stanceZone.hidden = ring >= 0;
    for (int i=kPhoneAttack; i<kPhoneControlCount; ++i) {
        icons[i].hidden = ring >= 0 || (i == kPhoneCancelBow && !drawing);
        icons[i].alpha = (i == kPhoneLeanLeft || i == kPhoneLeanRight) ?
            ((i == kPhoneLeanLeft && lean < 0) || (i == kPhoneLeanRight && lean > 0) ? 1 : .52) : .85;
    }
}
void ThiefPhoneOverlay(int visible)
{
    if (!visible) { phoneHUD.hidden = YES; return; }
    UIWindow *w = gameWindow();
    if (!w) return;
    if (phoneHUD.superview != w) {
        [phoneHUD removeFromSuperview];
        phoneHUD = [[UIView alloc] initWithFrame:w.bounds];
        phoneHUD.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        phoneHUD.userInteractionEnabled = NO;
        [w addSubview:phoneHUD];
        stanceZone = [UIView new];
        stanceZone.backgroundColor = [UIColor colorWithWhite:0 alpha:.08];
        stanceZone.layer.borderWidth = 1;
        stanceZone.layer.borderColor = [UIColor colorWithWhite:.85 alpha:.27].CGColor;
        stanceZone.layer.cornerRadius = 8;
        [phoneHUD addSubview:stanceZone];
        for (int i=kPhoneAttack; i<kPhoneControlCount; ++i) {
            UIImageView *icon = [[UIImageView alloc] initWithImage:controlImage(controlNames[i])];
            icon.contentMode = UIViewContentModeScaleAspectFit;
            icon.backgroundColor = [UIColor colorWithWhite:.08 alpha:.55];
            icon.layer.borderWidth = 1;
            icon.layer.borderColor = [UIColor colorWithWhite:.85 alpha:.38].CGColor;
            if (i == kPhoneStance) {
                icon.backgroundColor = UIColor.clearColor;
                icon.layer.borderWidth = 0;
            }
            icons[i] = icon;
            [phoneHUD addSubview:icon];
        }
        hint = [UILabel new]; hint.textAlignment = NSTextAlignmentCenter;
        hint.font = [UIFont boldSystemFontOfSize:12]; hint.textColor = UIColor.whiteColor;
        hint.shadowColor = UIColor.blackColor; hint.shadowOffset = CGSizeMake(0,1);
        [phoneHUD addSubview:hint];
    }
    phoneHUD.hidden = NO;
    CGRect safe = UIEdgeInsetsInsetRect(w.bounds,w.safeAreaInsets);
    CGFloat l=CGRectGetMinX(safe), r=CGRectGetMaxX(safe), t=CGRectGetMinY(safe), b=CGRectGetMaxY(safe);
    positionIcon(kPhoneLeanLeft,l+25,t+24,50,48,25);
    positionIcon(kPhoneLeanRight,r-25,t+24,50,48,25);
    positionIcon(kPhonePause,l+83,t+24,48,46,25);
    PhoneStanceRect zone = PhoneStanceZone(CGRectGetMaxX(w.bounds),CGRectGetMaxY(w.bounds),w.bounds.size.width,w.bounds.size.height);
    CGRect zoneFrame = CGRectMake(zone.x,zone.y,zone.width,zone.height);
    stanceZone.frame = zoneFrame;
    touchBoxes[kPhoneStance] = zoneFrame;
    icons[kPhoneStance].frame = CGRectMake(CGRectGetMidX(zoneFrame)-12,CGRectGetMidY(zoneFrame)-12,24,24);

    CGFloat attackX = MIN(r-47, zone.x-38); // Keep the whole action hitbox clear of the swipe zone.
    CGFloat useX = attackX-86;
    positionIcon(kPhoneAttack,attackX,zone.y-64,60,60,51);
    positionIcon(kPhoneInteract,useX,zone.y-42,54,54,43);
    positionIcon(kPhoneWeapon,l+30,b-30,54,54,26);
    positionIcon(kPhoneItem,zone.x-28,b-26,50,46,26);
    positionIcon(kPhoneCancelBow,attackX-95,zone.y-115,54,54,40);
    hint.frame=CGRectMake(useX-41,zone.y-19,83,17);
    PhoneDisplay(shownWeapon,shownPrompt,showingCancel,activeLean,activeRing);
}
void PhoneSize(float *width,float *height)
{
    *width = MAX(phoneHUD.bounds.size.width,1);
    *height = MAX(phoneHUD.bounds.size.height,1);
}
int PhoneHit(float x,float y)
{
    CGPoint p = CGPointMake(x,y);
    for (int i=kPhoneAttack; i<kPhoneControlCount; ++i)
        if (!icons[i].hidden && CGRectContainsPoint(touchBoxes[i],p)) return i;
    return -1;
}
