#include "precompiled.h"
#include "renderer/tr_local.h"
#include "framework/KeyInput.h"
#include "framework/Session.h"
#include "sys/posix/posix_public.h"
#include "PhoneRuntime.h"
#include <string>
#include <cstdarg>
#include <cstdio>
#include <mutex>
#include <dlfcn.h>
#include <unistd.h>

extern "C" void TDMReadBuffer(unsigned);
extern "C" bool TDMDisplaySize(int *,int *);
bool Sys_GetCurrentMonitorResolution(int &w,int &h) { return TDMDisplaySize(&w,&h); }
extern "C" bool TDMCreateSurface(int *,int *);
extern "C" void TDMReleaseSurface();
extern "C" void TDMSetContext(bool);
extern "C" void TDMPresentSurface();

idCVar r_customMonitor("r_customMonitor","0",CVAR_RENDERER|CVAR_INTEGER,"iPhone display");
bool GLimp_Init(glimpParms_t parms) {
    if (!TDMCreateSurface(&glConfig.vidWidth,&glConfig.vidHeight)) return false;
    glConfig.isFullscreen=true;
    GLimp_LoadFunctions();
    // The desktop GL loader assigns these to later desktop versions. They are core in ES 3.0.
#define TDM_ES_PROC(name) do { \
        qgl##name = reinterpret_cast<decltype(qgl##name)>(dlsym(RTLD_DEFAULT, "gl" #name)); \
        if (!qgl##name) common->FatalError("OpenGLES is missing gl%s", #name); \
    } while (false)
    TDM_ES_PROC(ClearDepthf);
    TDM_ES_PROC(ClientWaitSync);
    TDM_ES_PROC(DeleteSync);
    TDM_ES_PROC(DepthRangef);
    TDM_ES_PROC(DrawElementsInstanced);
    TDM_ES_PROC(FenceSync);
    TDM_ES_PROC(GetUniformBlockIndex);
    TDM_ES_PROC(TexStorage2D);
    TDM_ES_PROC(UniformBlockBinding);
#undef TDM_ES_PROC
    qglReadBuffer=TDMReadBuffer;
    return true;
}
bool GLimp_SetScreenParms(glimpParms_t parms) { return false; }
void GLimp_Shutdown() { TDMReleaseSurface(); }
void GLimp_SwapBuffers() { TDMPresentSurface(); }
void GLimp_ActivateContext() { TDMSetContext(true); }
void GLimp_DeactivateContext() { TDMSetContext(false); }
void GLimp_SetGamma(unsigned short[256],unsigned short[256],unsigned short[256]) {}
void GLimp_RestoreGamma() {}
void Posix_PollInput() {}  // UIKit delivers events on the main thread.
void Sys_InitInput() {}
void Sys_ShutdownInput() {}
void Sys_GrabMouseCursor(bool) {}
void Sys_AdjustMouseMovement(float &,float &) {}
unsigned char Sys_MapCharForKey(int key) { return key; }

static std::string dataPath,missionPath;
static FILE *launchLog;
static std::mutex logMutex;
extern "C" int TDMConsolePrint(const char *format,va_list args) {
    std::lock_guard<std::mutex> lock(logMutex);
    if (launchLog) {
        va_list copy;
        va_copy(copy,args);
        vfprintf(launchLog,format,copy);
        va_end(copy);
    }
    return vprintf(format,args);
}
const char *Sys_DefaultBasePath() { return dataPath.c_str(); }
const char *Sys_DefaultSavePath() { return dataPath.c_str(); }
const char *Sys_ModSavePath() { return missionPath.c_str(); }

extern "C" void TDMMenuTouch(float x,float y,bool down,bool moving) {
    if (!session) return;
    auto *gui=session->GetGui(idSession::gtActive);
    if (!gui) return;
    gui->SetCursor(x*640,y*480);
    Posix_QueEvent(SE_MOUSE,0,0,0,nullptr);
    if (!moving) Posix_QueEvent(SE_KEY,K_MOUSE1,down,0,nullptr);
}
extern "C" int TDMStartEngine(const char *path,int training) {
    dataPath=path; missionPath=dataPath+"/fms";
    if (chdir(path)!=0) return 0;
    {
        std::lock_guard<std::mutex> lock(logMutex);
        if (launchLog) fclose(launchLog);
        launchLog=fopen("../DarkMod-last-launch.log","w");
        if (launchLog) setvbuf(launchLog,nullptr,_IOLBF,0);
    }
    Posix_EarlyInit();
    const char *args[]={"+set","fs_basepath",dataPath.c_str(),"+set","fs_savepath",dataPath.c_str(),
                        "+set","r_fullscreen","1","+set","r_multiSamples","0",
                        "+set","s_noSound","1", // Headless simulator replay has no physical audio route.
                        "+set","fs_currentfm","training_mission","+map","training_mission"};
    common->Init(int(sizeof(args)/sizeof(args[0])) - (training ? 0 : 8),args,nullptr);
    Posix_LateInit();
    return common->IsInitialized();
}
extern "C" void TDMEngineFrame() { TDMRefreshControls(); common->Frame(); }
