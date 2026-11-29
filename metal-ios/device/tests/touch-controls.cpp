// Exercise the shipping SDL gesture handler against observed engine calls.
#include <algorithm>
#include <cassert>
#include <vector>
#include <SDL.h>
#include "../PhoneControls.h"

static Uint32 clockMs;
extern "C" Uint32 SDL_GetTicks() { return clockMs; }
static int g_clientWidth=900,g_clientHeight=440,g_width=900,g_height=440,g_buttons;
static int motion, downAttacks, aborts, releases, wheelOpens, wheelCommits, stows;
static int posture,side,selectedRing=-1,heldItem,worldInteractions,drawn;
static float axis;
static int weapon=kPhoneBlackjack;
static void viewport(int &x,int &y,int &w,int &h) {x=y=0;w=900;h=440;}
static int key_scan(SDL_Scancode c) {return c;}
static void DarkInputKey(int,bool) {}
static void DarkInputMouseRelative(int dx,int,int) {motion+=dx;}
static void ThiefPhoneOverlay(int) {}
void PhoneMove(float x,float,int) {axis=x;}
void PhoneAttack(int phase) {
   if (phase==0) ++downAttacks;
   if (phase==1) ++releases;
   if (phase==2) ++aborts;
}
void PhoneJump(int) {}
void PhoneStance(int crouch) {posture=crouch;}
void PhoneLean(int direction,int down) {side=down ? direction : 0;}
void PhoneUse(int phase,int onlyItem) {
   if (!phase) {if (onlyItem) ++heldItem; else ++worldInteractions;}
}
int PhoneGetPrompt() {return kPhoneGeneric;}
int PhoneGetWeapon() {return weapon;}
void PhoneSize(float *w,float *h) {*w=900;*h=440;}
int PhoneHit(float x,float y) {
   if(y<50) return x<450?kPhoneLeanLeft:kPhoneLeanRight;
   if(x>850 && y>335) return kPhoneStance;
   if(x>770 && x<850 && y>230 && y<315) return kPhoneAttack;
   if(x>660 && x<748 && y>170 && y<228 && drawn) return kPhoneCancelBow;
   if(x<65 && y>360) return kPhoneWeapon;
   if(x>680 && x<760 && y>360) return kPhoneItem;
   if(x>620 && x<690 && y>295 && y<355) return kPhoneInteract;
   return -1;
}
int PhoneInventoryHit(float,float,int,int) {return -1;}
void PhoneDisplay(int,int,int drawing,int,int) {drawn=drawing;}
void PhoneWheel(int ring,int phase,float,float) {
   if(phase==0) ++wheelOpens;
   if(phase==1) selectedRing=ring;
   if(phase==2) ++wheelCommits;
}
void PhoneStow() {++stows;}
#include "../phone_touch.inl"
static void contact(int type,int id,float x,float y,unsigned advance=10) {
   SDL_Event event{}; event.type=type;
   event.tfinger.timestamp=clockMs+=advance;
   event.tfinger.fingerId=id; event.tfinger.x=x/900; event.tfinger.y=y/440;
   assert(phoneTouchEvent(event));
}
static void tap(int id,float x,float y) {
   contact(SDL_FINGERDOWN,id,x,y); contact(SDL_FINGERUP,id,x,y);
}
int main() {
   phoneTouchMode(true);
   contact(SDL_FINGERDOWN,1,200,250); contact(SDL_FINGERMOTION,1,230,245);
   contact(SDL_FINGERDOWN,2,801,267); contact(SDL_FINGERMOTION,2,825,250);
   assert(axis>0 && downAttacks==1 && motion>0);
   contact(SDL_FINGERUP,2,825,250); assert(axis>0 && releases==1);
   contact(SDL_FINGERUP,1,230,245); assert(axis==0);
   contact(SDL_FINGERDOWN,1,620,228); contact(SDL_FINGERMOTION,1,810,263);
   contact(SDL_FINGERUP,1,810,263); assert(downAttacks==1);
   weapon=kPhoneBow;
   contact(SDL_FINGERDOWN,1,800,260); contact(SDL_FINGERMOTION,1,705,200);
   contact(SDL_FINGERUP,1,705,200); assert(aborts==1 && releases==1);
   for(int i=0;i<2;++i) {
      contact(SDL_FINGERDOWN,1,871,360);contact(SDL_FINGERUP,1,871,393);assert(posture==1);
   }
   contact(SDL_FINGERDOWN,1,871,393);contact(SDL_FINGERUP,1,871,360);assert(posture==0);
   tap(1,35,30);tap(1,35,30);assert(side==-1);
   tap(1,860,33);tap(1,860,33);assert(side==1);
   tap(1,30,395);tap(1,30,395);assert(stows==1 && !wheelOpens);
   contact(SDL_FINGERDOWN,1,723,395);clockMs+=335;phoneTouchMode(true);
   contact(SDL_FINGERMOTION,1,701,355);contact(SDL_FINGERUP,1,701,355);
   assert(selectedRing==1 && wheelOpens==1 && wheelCommits==1 && !heldItem);
   tap(1,723,395);tap(1,645,333);assert(heldItem==1 && worldInteractions==1);
   contact(SDL_FINGERDOWN,1,800,260);phoneTouchMode(false);
   assert(side==0 && aborts==2 && releases==1);
   SDL_Event e{}; e.type=SDL_FINGERDOWN; assert(!phoneTouchEvent(e));
}
