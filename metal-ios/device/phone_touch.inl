#include "PhoneControls.h"
#include <cmath>

struct PhoneContact {
   SDL_FingerID id;
   int role;
   float x, y, lastX, lastY;
   Uint32 start;
   bool moved = false;
   bool handled = false;
   bool bow = false;
   bool nativeHud = false;
};
static std::vector<PhoneContact> contacts;
static bool phonePlaying;
static int leanSide;
static int wheelRing = -1;
static int lastTapRole = -1;
static float lastTapX, lastTapY;
static Uint32 lastTapTime;
static bool phoneInventoryRole(int role) { return role == kPhoneWeapon || role == kPhoneItem; }
static float distance(float x, float y) { return std::hypot(x,y); }
static void wheelBegin(PhoneContact &c) {
   wheelRing = c.role == kPhoneWeapon ? 0 : 1;
   PhoneMove(0,0,0);
   PhoneWheel(wheelRing,0,0,0);
   lastTapRole = -1;
   c.handled = true;
}
static void releaseLean() {
   if (leanSide) PhoneLean(leanSide,0);
   leanSide = 0;
}
static void phoneEnd(PhoneContact &c,bool cancel,Uint32 now) {
   switch (c.role) {
      case kPhoneMove: if (wheelRing < 0) PhoneMove(0,0,0); break;
      case kPhoneAttack: if (!c.handled) PhoneAttack(cancel ? 2 : 1); break;
      case kPhoneJump: PhoneJump(0); break;
      case kPhoneInteract: PhoneUse(cancel ? 2 : 1,0); break;
      case kPhonePause: DarkInputKey(key_scan(SDL_SCANCODE_ESCAPE),false); break;
      default: break;
   }
   if (phoneInventoryRole(c.role) && c.handled && wheelRing >= 0) {
      PhoneWheel(wheelRing,cancel ? 3 : 2,0,0);
      wheelRing = -1;
      return;
   }
   if (cancel || c.moved || c.handled || now-c.start > 330) return;
   if (c.role == kPhoneItem || (c.role == kPhoneStance && c.nativeHud)) { PhoneUse(0,1); PhoneUse(1,1); }
   if (c.role != kPhoneLeanLeft && c.role != kPhoneLeanRight && c.role != kPhoneWeapon) return;
   if (lastTapRole == c.role && now-lastTapTime <= 320 &&
       distance(c.x-lastTapX,c.y-lastTapY) <= 32) {
      if (c.role == kPhoneWeapon) PhoneStow();
      else {
         int side = c.role == kPhoneLeanLeft ? -1 : 1;
         bool switchOn = side != leanSide;
         releaseLean();
         if (switchOn) { leanSide = side; PhoneLean(side,1); }
      }
      lastTapRole = -1;
   } else {
      lastTapRole = c.role; lastTapTime = now; lastTapX = c.x; lastTapY = c.y;
   }
}
static void phoneTouchMode(bool playing) {
   if (!playing && phonePlaying) {
      for (auto &c : contacts) phoneEnd(c,true,SDL_GetTicks());
      contacts.clear(); releaseLean(); lastTapRole = -1;
   }
   phonePlaying = playing;
   ThiefPhoneOverlay(playing);
   if (!playing) return;
   bool drawing = false;
   for (auto &c : contacts) {
      if (c.role == kPhoneStance && c.nativeHud && !c.moved && !c.handled &&
          wheelRing < 0 && SDL_GetTicks()-c.start >= 300 &&
          std::none_of(contacts.begin(),contacts.end(),[](const PhoneContact &other) {
             return phoneInventoryRole(other.role) || other.role==kPhoneAttack || other.role==kPhoneInteract;
          })) c.role = kPhoneItem;
      if (phoneInventoryRole(c.role) && !c.handled && !c.moved && wheelRing < 0 &&
          SDL_GetTicks()-c.start >= 300) wheelBegin(c);
      if (c.role == kPhoneAttack && c.bow && !c.handled) drawing = true;
   }
   PhoneDisplay(PhoneGetWeapon(),PhoneGetPrompt(),drawing,leanSide,wheelRing);
}
static int nativeSlot(float nx,float ny) {
   int x,y,w,h; viewport(x,y,w,h);
   if (!w || !h) return -1;
   return PhoneInventoryHit((nx*g_clientWidth-x)/w,(ny*g_clientHeight-y)/h,g_width,g_height);
}
static void phoneDrag(PhoneContact &c,float x,float y,Uint32 now) {
   float dx=x-c.x, dy=y-c.y;
   float stepX=x-c.lastX, stepY=y-c.lastY;
   c.lastX=x; c.lastY=y;
   float length=distance(dx,dy);
   if (length >= 9) c.moved = true;
   if (phoneInventoryRole(c.role) && !c.handled && c.moved) {
      if (c.nativeHud && now-c.start < 250) c.role = c.role == kPhoneWeapon ? kPhoneMove : kPhoneLook;
      else wheelBegin(c);
   }
   if (wheelRing >= 0) {
      if (phoneInventoryRole(c.role) && c.handled && length >= 12)
         PhoneWheel(wheelRing,1,dx/length,-dy/length);
      return;
   }
   if (c.role == kPhoneMove) {
      // A long, deliberate extension enters run. Near the origin retain a
      // broad quiet range in every direction, including diagonal strafing.
      float magnitude = length < 6 ? 0 : std::min(1.f,(length-6)/94.f);
      if (length > 0) PhoneMove(dx/length*magnitude,-dy/length*magnitude,length<70);
   } else if (c.role == kPhoneStance && !c.handled) {
      if (fabs(dy)>=16 && fabs(dy)>fabs(dx)) {
         PhoneStance(dy>0); c.handled=true;
      }
   } else if (c.role == kPhoneAttack && c.bow && !c.handled && PhoneHit(x,y)==kPhoneCancelBow) {
      PhoneAttack(2); c.handled=true;
   }
   if (c.role==kPhoneLook || (c.role==kPhoneAttack && !c.handled))
      DarkInputMouseRelative(int(std::lround(stepX*2)),int(std::lround(stepY*2)),g_buttons);
}
static bool phoneTouchEvent(const SDL_Event &event) {
   if (event.type==SDL_APP_WILLENTERBACKGROUND ||
       (event.type==SDL_WINDOWEVENT && event.window.event==SDL_WINDOWEVENT_FOCUS_LOST)) {
      phoneTouchMode(false); return false;
   }
   if (!phonePlaying) return false; // SDL absolute pointer handles menus, books and maps.
   if (event.type==SDL_MOUSEMOTION) return event.motion.which==SDL_TOUCH_MOUSEID;
   if (event.type==SDL_MOUSEBUTTONDOWN || event.type==SDL_MOUSEBUTTONUP) return event.button.which==SDL_TOUCH_MOUSEID;
   if (event.type!=SDL_FINGERDOWN && event.type!=SDL_FINGERUP && event.type!=SDL_FINGERMOTION) return false;
   const auto &t=event.tfinger;
   float w,h; PhoneSize(&w,&h);
   float x=t.x*w,y=t.y*h;
   auto it=std::find_if(contacts.begin(),contacts.end(),[&](const PhoneContact &c){return c.id==t.fingerId;});
   if (event.type==SDL_FINGERDOWN) {
      if (it!=contacts.end() || wheelRing>=0) return true;
      int role=PhoneHit(x,y);
      bool native=role==kPhoneStance && nativeSlot(t.x,t.y)==kPhoneItem;
      if (role<0) { role=nativeSlot(t.x,t.y); native=role>=0; }
      if (role<0) role=t.x<.48f ? kPhoneMove : kPhoneLook;
      if (std::any_of(contacts.begin(),contacts.end(),[&](const PhoneContact &c){
         return c.role==role || (phoneInventoryRole(role) && phoneInventoryRole(c.role)) ||
                (phoneInventoryRole(role) && (c.role==kPhoneAttack || c.role==kPhoneInteract)) ||
                (phoneInventoryRole(c.role) && (role==kPhoneAttack || role==kPhoneInteract));
      })) return true;
      contacts.push_back({t.fingerId,role,x,y,x,y,t.timestamp});
      auto &c=contacts.back(); c.nativeHud=native;
      if (role==kPhoneAttack) { c.bow=PhoneGetWeapon()==kPhoneBow; PhoneAttack(0);
         if (c.bow) PhoneDisplay(kPhoneBow,PhoneGetPrompt(),1,leanSide,wheelRing);
      } else if (role==kPhoneInteract) PhoneUse(0,0);
      else if (role==kPhoneJump) PhoneJump(1);
      else if (role==kPhonePause) DarkInputKey(key_scan(SDL_SCANCODE_ESCAPE),true);
   } else if (it!=contacts.end()) {
      if (x!=it->lastX || y!=it->lastY) phoneDrag(*it,x,y,t.timestamp);
      if (event.type==SDL_FINGERUP) {
         phoneEnd(*it,false,t.timestamp); contacts.erase(it);
      }
   }
   return true;
}
