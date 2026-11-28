#include "rtgl1.cpp"
#define CHECK(expr) do { if (!(expr)) { fprintf(stderr,"FAIL line %d: %s\n", __LINE__, #expr); exit(1); } } while(false)

// Link-only doubles for unrelated desktop panel rows (audio and sky).
extern "C" {
int g_PlayerShadowAlert = 0;
int SkyRendererUseEnhanced() { return 0; }
int GetSkyMode() { return 0; }
void RenderRTGameObjectName(uint32_t,char *,int) { abort(); }
void RenderRTGameDescribeNearby(const float[3],float,void (*)(const char *,void *),void *) { abort(); }
int ObjAnimLightDescribe(int,char *,int) { abort(); }
int ObjAnimLightOwner(int) { abort(); }
int IsSimTimePassing() { return 1; }
void SetSimTimePassing(int) {}
int Acoustics_Enabled() { abort(); }
void Acoustics_SetEnabled(int) { abort(); }
void Acoustics_SetHrtfMode(int) { abort(); }
int SkyRendererGetCelestialDir(float[3]) { return 0; }
const char *Acoustics_Status() { return ""; }
int Acoustics_HrtfMode() { return 0; }
const char *OpenALHrtfStatus() { return ""; }
}
int main() {
    load_settings();
    CHECK(g_cfg.outputHeight == 540 && g_cfg.frameCap == 30 && g_cfg.dynres == 30);
    CHECK(!g_cfg.rtDetection);
    g_cfg.rtDetection = true;
    apply_preset(2);
    CHECK(g_cfg.rtDetection && g_cfg.outputHeight == 900);
    g_cfg.frameCap = 40;
    g_cfg.bloom = false;
    save_settings();
    g_cfg = kDefaults;
    load_settings();
    CHECK(g_cfg.rtDetection && g_cfg.frameCap == 40 && g_cfg.outputHeight == 900 && !g_cfg.bloom);
    CHECK(mobile_cells(844,390).at(0).action == kOpenGraphics);
    g_active = true;
    g_ui.open = true;
    CHECK(darkrt::MobileGraphicsCount() == 14);
    const auto cells = mobile_cells(844,390);
    CHECK(std::any_of(cells.begin(),cells.end(),[](const auto &c){return c.action==kLater;}));
    for (const auto &c:cells) CHECK(c.x>=0 && c.y>=0 && c.x+c.w<=844 && c.y+c.h<=390);
    setenv("SDL_VIDEODRIVER","dummy",1);
    CHECK(SDL_Init(SDL_INIT_VIDEO)==0);
    g_sdlWindow = SDL_CreateWindow("settings",0,0,844,390,SDL_WINDOW_HIDDEN);
    CHECK(g_sdlWindow);
    g_ui.open = false;
    auto tap=[&](float x,float y){
        CHECK(darkrt::MobileTouch(SDL_FINGERDOWN, 3, x/844, y/390));
        CHECK(darkrt::MobileTouch(SDL_FINGERUP, 3, x/844, y/390));
    };
    tap(422,20);
    CHECK(g_ui.open);
    auto hit=[&](int action) {
        for(const auto &c:mobile_cells(844,390)) if(c.action==action) {
            tap(c.x+c.w/2,c.y+c.h/2);return;
        }
        CHECK(false);
    };
    hit(6);
    CHECK(g_cfg.frameCap==60);
    load_settings();
    CHECK(g_cfg.frameCap==60);
    hit(kLater);
    CHECK(g_mobilePage==1);
    hit(kEarlier);
    CHECK(g_mobilePage==0);
    hit(kCloseGraphics);
    CHECK(!g_ui.open);
    SDL_DestroyWindow(g_sdlWindow);
    SDL_Quit();
    printf("PASS touches open panel, change frame cap, reload, page and close\n");
    printf("PASS default RT profile, classic visibility, preset isolation, disk round-trip, 14 settings, phone page layout\n");
}
