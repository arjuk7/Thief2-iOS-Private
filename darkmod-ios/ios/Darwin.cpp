#include "precompiled.h"
#include "sys/sys_local.h"
#include "framework/Session.h"
#include "sys/posix/posix_public.h"
#include <chrono>
#include <dlfcn.h>
#include <execinfo.h>
#include <mach-o/dyld.h>
#include <sys/sysctl.h>
#include <thread>
#include <vector>
#include <unistd.h>

const char *Sys_EXEPath() {
    static std::string executable=[]{
        uint32_t size=0;
        _NSGetExecutablePath(nullptr,&size);
        std::vector<char> path(size);
        return _NSGetExecutablePath(path.data(),&size)==0 ? std::string(path.data()) : std::string();
    }();
    return executable.c_str();
}
uint64 Sys_GetClockTicks() {
    using namespace std::chrono;
    return duration_cast<nanoseconds>(steady_clock::now().time_since_epoch()).count();
}
uint64 Sys_ClockTicksPerSecond() { return 1000000000; }
void Sys_CPUCount(int &logical,int &physical,int &packages) {
    logical=std::max(1,int(std::thread::hardware_concurrency())); physical=logical; packages=1;
    size_t sz=sizeof(physical);
    sysctlbyname("hw.physicalcpu",&physical,&sz,nullptr,0);
}
THREAD_RETURN_TYPE Sys_AsyncThread(void *) {
    using namespace std::chrono;
    sys->ThreadStartup();
    auto next=steady_clock::now();
    while (!asyncThreadShutdown) {
        common->Async();
        next+=milliseconds(USERCMD_MSEC);
        if (next<steady_clock::now()-milliseconds(128)) next=steady_clock::now();
        std::this_thread::sleep_until(next);
    }
    return nullptr;
}
void Sys_InitScanTable() {}
unsigned char Sys_GetConsoleKey(bool shifted) { return shifted?'~':'`'; }
void Sys_Shutdown() { Posix_Shutdown(); }
void Sys_FPE_handler(int signal,siginfo_t *,void *) { ::signal(signal,SIG_DFL); raise(signal); }
void Sys_CaptureStackTrace(int ignore,uint8_t *data,int &len) {
    void *trace[96];
    int count=backtrace(trace,std::min(96,int(len/sizeof(void *))));
    int first=std::min(count,ignore+1);
    len=(count-first)*sizeof(void *);
    memcpy(data, trace+first,len);
}
int Sys_GetStackTraceFramesCount(uint8_t *,int len) { return len/sizeof(void *); }
void Sys_DecodeStackTrace(uint8_t *data,int len,debugStackFrame_t *frames) {
    for(int n=0;n<Sys_GetStackTraceFramesCount(data,len);++n) {
        auto &frame=frames[n]; frame={};
        memcpy(&frame.pointer,data+n*sizeof(void *),sizeof(void *));
        Dl_info record{};
        if (dladdr(frame.pointer,&record)) {
            idStr::Copynz(frame.functionName,record.dli_sname?record.dli_sname:"?",sizeof(frame.functionName));
            idStr::Copynz(frame.fileName,record.dli_fname?record.dli_fname:"?",sizeof(frame.fileName));
        }
    }
}
void Sys_DoStartProcess(const char *,bool) { common->Warning("External executables are unavailable on iOS"); }
void Sys_DoPreferences() { session->StartMenu(); }
void Sys_ReLaunch() { cmdSystem->BufferCommandText(CMD_EXEC_APPEND,"reloadEngine menu\n"); }
const char *Sys_GetCmdLine() { return ""; }
extern "C" void TDMOpenURL(const char *);
void idSysLocal::OpenURL(const char *url,bool) { TDMOpenURL(url); }
