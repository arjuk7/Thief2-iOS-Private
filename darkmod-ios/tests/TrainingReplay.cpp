#include <TargetConditionals.h>
#if TARGET_OS_SIMULATOR
#include "precompiled.h"
#include "framework/Session.h"
#include "framework/Session_local.h"
#include "PhoneControls.h"
#include "PhoneRuntime.h"
#include <cstdio>
#include "sound/snd_local.h"
#include <cmath>
extern "C" void TDMReplayFinger(int role,int phase,float x,float y);
extern "C" int TDMActiveWheel();
extern "C" void TDMReplayReadyTap(bool pressed);
extern "C" int TDMRequestSceneSample();

extern "C" void TDMTrainingFrame() {
    static int frame=0, initialTick=0, colors=0;
    static idVec3 start; static float yaw, travel=0, turn=0;
    static bool attack=false, crouch=false, stood=false, jumped=false, frob=false;
    static bool weaponWheel=false,itemWheel=false,leanLeft=false,leanRight=false;
    auto *p=gameLocal.GetLocalPlayer();
    static int callbacks=0;
    if (++callbacks==1 || callbacks%20==0)
        common->Printf("Training replay callback %d, control frame %d, map %s, player %d, ready %d, input %d\n",
            callbacks,frame,session->GetCurrentMapName(),p!=nullptr,p && p->IsReady(),TDMMissionHasInput());
    if (!p || !strstr(session->GetCurrentMapName(),"training_mission") || frame>=180) return;
    static int waitingFrames=0;
    static bool readyPressed=false;
    if (readyPressed) { TDMReplayReadyTap(false); readyPressed=false; }
    if (TDMWaitingForPlayer()) {
        if (++waitingFrames % 30 == 1) { TDMReplayReadyTap(true); readyPressed=true; }
        return;
    }
    static int pauseFrames=0, pausedTick=0;
    static bool menuOpened=false, resumed=false;
    auto *activeMenu=session->GetGui(idSession::gtActive);
    if (frame==176 && activeMenu && activeMenu==session->GetGui(idSession::gtMainMenu)) {
        menuOpened=true;
        if (++pauseFrames==3) sessLocal.DispatchCommand(activeMenu,"close");
        return;
    }
    if (!TDMMissionHasInput()) return;
    if (menuOpened && gameLocal.framenum>pausedTick) resumed=true;
    static float offsets[256];
    static bool playingAudio=false;
    for (int i=0; !playingAudio && i<soundSystemLocal.openalSourceCount; ++i) {
        ALuint source=soundSystemLocal.openalSources[i].handle;
        ALint state=0;
        alGetSourcei(source,AL_SOURCE_STATE,&state);
        if (state!=AL_PLAYING) { offsets[i]=0; continue; }
        ALfloat offset=0,gain=0;
        alGetSourcef(source,AL_SEC_OFFSET,&offset);
        alGetSourcef(source,AL_GAIN,&gain);
        playingAudio=gain>0 && offsets[i]>0 && offset>offsets[i];
        offsets[i]=offset;
    }
    ++frame;
    auto origin=p->GetPhysics()->GetOrigin();
    if(frame==1) {start=origin; yaw=p->viewAngles.yaw; initialTick=gameLocal.framenum;}
    if(frame<=68) {
        idVec3 delta=origin-start;delta.z=0;
        travel=std::max(travel,delta.Length());turn=std::max(turn,fabsf(idMath::AngleNormalize180(p->viewAngles.yaw-yaw)));
    }
    if(frame>=18&&frame<=40) attack |= (p->usercmd.buttons & BUTTON_ATTACK)!=0;
    if(frame>=50&&frame<=68) crouch |= p->GetPlayerPhysics()->IsCrouching();
    if(frame>=72&&frame<=90) stood |= crouch && !p->GetPlayerPhysics()->IsCrouching();
    if(frame>=95&&frame<=108) jumped |= p->usercmd.upmove>0;
    if(frame>=90&&frame<=103) frob |= p->usercmd.impulse==IMPULSE_FROB;
    if(frame>=151&&frame<=157) leanLeft |= p->usercmd.impulse==IMPULSE_LEAN_LEFT;
    if(frame>=168&&frame<=176) leanRight |= p->usercmd.impulse==IMPULSE_LEAN_RIGHT;
    if(frame==110||frame==120||frame==130) colors=std::max(colors,TDMRequestSceneSample());
    auto finger=[](int role,int phase,float dx=0,float dy=0){TDMReplayFinger(role,phase,dx,dy);};
    switch(frame) {
    case 8: finger(kPhoneMove,0); finger(kPhoneMove,1,0,-75); break;
    case 18: finger(kPhoneAttack,0); finger(kPhoneAttack,1,35,2); break;
    case 32: finger(kPhoneAttack,2,35,2); finger(kPhoneMove,2,0,-75); break;
    case 36: finger(kPhoneLook,0); finger(kPhoneLook,1,-22,5); finger(kPhoneLook,2,-22,5); break;
    case 50: finger(kPhoneStance,0); finger(kPhoneStance,1,0,22); finger(kPhoneStance,2,0,22); break;
    case 70: finger(kPhoneStance,0); finger(kPhoneStance,1,0,-22); finger(kPhoneStance,2,0,-22); break;
    case 90: finger(kPhoneInteract,0); break;
    case 94: finger(kPhoneInteract,2); finger(kPhoneStance,0); finger(kPhoneStance,1,0,-22); break;
    case 109: finger(kPhoneStance,2,0,-22); break;
    case 116: finger(kPhoneWeapon,0); finger(kPhoneWeapon,1,24,-22); weaponWheel=TDMActiveWheel()==0; break;
    case 120: finger(kPhoneWeapon,2,24,-22); break;
    case 125: finger(kPhoneItem,0); finger(kPhoneItem,1,28,0); itemWheel=TDMActiveWheel()==1; break;
    case 129: finger(kPhoneItem,2,28,0); break;
    case 150: finger(kPhoneLeanLeft,0); finger(kPhoneLeanLeft,2); finger(kPhoneLeanLeft,0); finger(kPhoneLeanLeft,2); break;
    case 167: finger(kPhoneLeanRight,0); finger(kPhoneLeanRight,2); finger(kPhoneLeanRight,0); finger(kPhoneLeanRight,2); break;
    case 176: pausedTick=gameLocal.framenum; finger(kPhonePause,0); finger(kPhonePause,2); break;
    case 180: {
        int ticks=gameLocal.framenum-initialTick;
        bool entities=idClass::GetClass("CTarget_AddObjectives") && idClass::GetClass("idTarget_EndLevel")
                      && idClass::GetClass("idSecurityCamera");
        bool pass=playingAudio && entities && travel>1 && turn>1 && attack && crouch && stood && jumped && frob &&
                  weaponWheel && itemWheel && leanLeft && leanRight && menuOpened && resumed && ticks>60 && colors>3;
        FILE *f=fopen("training-replay.tmp","w"); if (!f) return;
        fprintf(f,"mission_audio_advancing=%d\n",playingAudio);
        fprintf(f,"map=%s\ngame_ticks=%d\nmission_classes=%d\nscene_colored_samples=%d\ntravel=%.2f\nturn=%.2f\nattack=%d\ncrouched=%d\nstood=%d\njump=%d\nfrob=%d\nweapon_wheel=%d\nitem_wheel=%d\nlean_left=%d\nlean_right=%d\nmenu_opened=%d\nmenu_resumed=%d\nresult=%s\n",
            session->GetCurrentMapName(),ticks,entities,colors,travel,turn,attack,crouch,stood,jumped,frob,weaponWheel,itemWheel,leanLeft,leanRight,menuOpened,resumed,pass?"pass":"fail");
        fclose(f);rename("training-replay.tmp","training-replay.txt");break;
    }
    }
}
#endif
