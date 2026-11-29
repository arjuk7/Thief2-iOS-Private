// SDL delivers normalized contacts. Ownership stays with the first finger in each region.
struct PhoneContact { SDL_FingerID id; int action; float x, y; };
static std::vector<PhoneContact> phoneContacts;
static bool phonePlaying;
static bool walkHeld[4];
static void phoneWalk(float x, float y) {
   const bool next[] = {y < -.045f, y > .045f, x < -.035f, x > .035f};
   const SDL_Scancode keys[] = {SDL_SCANCODE_W, SDL_SCANCODE_S, SDL_SCANCODE_A, SDL_SCANCODE_D};
   for (int i=0;i<4;i++) if(next[i]!=walkHeld[i]) {
      walkHeld[i]=next[i]; DarkInputKey(key_scan(keys[i]),next[i]);
   }
}
static void phoneAction(int action, bool down) {
   if (action==0) { if (!down) phoneWalk(0,0); return; }
   if (action==1) return;
   if (action==6 || action==7) {
      const int logical = action==7 ? 0 : 1;
      const uchar bit=1<<logical;
      if (down) g_buttons|=bit; else g_buttons&=~bit;
      DarkInputMouse(g_width/2,g_height/2,1<<(1+2*logical+!down),g_buttons,0);
   } else {
      const SDL_Scancode keys[]={SDL_SCANCODE_ESCAPE, SDL_SCANCODE_X, SDL_SCANCODE_SPACE, SDL_SCANCODE_2};
      DarkInputKey(key_scan(keys[action-2]),down);
   }
}
static void phoneTouchMode(bool playing) {
   if (phonePlaying!=playing) {
      for (auto c:phoneContacts) phoneAction(c.action,false);
      phoneContacts.clear(); phonePlaying=playing;
   }
   ThiefPhoneOverlay(playing);
}
static bool phoneTouchEvent(const SDL_Event &event) {
   if (event.type==SDL_APP_WILLENTERBACKGROUND || (event.type==SDL_WINDOWEVENT && event.window.event==SDL_WINDOWEVENT_FOCUS_LOST)) {
      phoneTouchMode(false); return false;
   }
   if (!phonePlaying) return false;
   if (event.type==SDL_MOUSEMOTION) return event.motion.which==SDL_TOUCH_MOUSEID;
   if (event.type==SDL_MOUSEBUTTONDOWN || event.type==SDL_MOUSEBUTTONUP) return event.button.which==SDL_TOUCH_MOUSEID;
   if (event.type!=SDL_FINGERDOWN && event.type!=SDL_FINGERUP && event.type!=SDL_FINGERMOTION) return false;
   auto &t=event.tfinger;
   auto it=std::find_if(phoneContacts.begin(),phoneContacts.end(),[&](auto &c){return c.id==t.fingerId;});
   if (event.type==SDL_FINGERDOWN && it==phoneContacts.end()) {
      int action=t.x<.48f ? 0 : 1;
      if(t.y<.18f) { if(t.x<.19f) action=2; else if(t.x<.37f) action=3; else if(t.x>.80f) action=4; }
      if(t.y>.79f) { if(t.x<.19f) action=5; else if(t.x>.81f) action=7; else if(t.x>.62f) action=6; }
      if (std::none_of(phoneContacts.begin(),phoneContacts.end(),[&](auto &c){return c.action==action;})) {
         phoneContacts.push_back({t.fingerId,action,t.x,t.y}); phoneAction(action,true);
      }
   } else if(it!=phoneContacts.end()) {
      if(event.type==SDL_FINGERUP) { phoneAction(it->action,false); phoneContacts.erase(it); }
      else if(it->action==0) phoneWalk(t.x-it->x,t.y-it->y);
      else if(it->action==1) DarkInputMouseRelative(int(t.dx*1000),int(t.dy*650),g_buttons);
   }
   return true;
}
