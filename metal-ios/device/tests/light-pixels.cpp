// Offscreen regression for the shipping iPhone scene and depth-pass shaders.
// Build with EGL on Linux, or as Objective-C++ with EAGL on iOS Simulator.
#ifdef __APPLE__
#import <Foundation/Foundation.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES3/gl.h>
#else
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#endif
#include <array>
#include <cstdio>
#include <cstdlib>
#include <cmath>
#ifndef __IPHONEOS__
#define __IPHONEOS__ 1
#endif
#include "phone-shaders.h"

static void check(bool ok, const char *why) {
    if (!ok) { std::fprintf(stderr, "FAIL %s (GL 0x%x)\n", why, glGetError()); std::exit(1); }
}
static void context() {
#ifdef __APPLE__
    static EAGLContext *ctx = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES3];
    check(ctx && [EAGLContext setCurrentContext:ctx], "ES 3 EAGL context");
#else
    EGLDisplay display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    check(eglInitialize(display, nullptr, nullptr), "EGL display");
    const EGLint attrs[] = {EGL_SURFACE_TYPE,EGL_PBUFFER_BIT,EGL_RENDERABLE_TYPE,EGL_OPENGL_ES3_BIT,
                             EGL_RED_SIZE,8,EGL_GREEN_SIZE,8,EGL_BLUE_SIZE,8,EGL_NONE};
    EGLConfig cfg; EGLint count = 0;
    check(eglChooseConfig(display,attrs,&cfg,1,&count) && count == 1, "ES 3 config");
    const EGLint pb[] = {EGL_WIDTH,64,EGL_HEIGHT,64,EGL_NONE};
    const EGLint es[] = {EGL_CONTEXT_CLIENT_VERSION,3,EGL_NONE};
    auto surf = eglCreatePbufferSurface(display,cfg,pb);
    auto ctx = eglCreateContext(display,cfg,EGL_NO_CONTEXT,es);
    check(eglMakeCurrent(display,surf,surf,ctx), "ES 3 context");
#endif
    std::printf("GPU: %s | %s\n", glGetString(GL_RENDERER), glGetString(GL_VERSION));
}
static GLuint shader(GLenum stage, const char *body) {
    GLuint id = glCreateShader(stage);
    const char *parts[] = {kShaderPreambleLights,body};
    glShaderSource(id,2,parts,nullptr); glCompileShader(id);
    GLint ok; glGetShaderiv(id,GL_COMPILE_STATUS,&ok);
    if (!ok) { char log[8192]{}; glGetShaderInfoLog(id,sizeof log,nullptr,log); std::fputs(log,stderr); }
    check(ok, "compile game shader"); return id;
}
static GLuint program(const char *vs, const char *fs) {
    GLuint id=glCreateProgram();
    glAttachShader(id,shader(GL_VERTEX_SHADER,vs));
    glAttachShader(id,shader(GL_FRAGMENT_SHADER,fs));
    glLinkProgram(id);
    GLint ok; glGetProgramiv(id,GL_LINK_STATUS,&ok);
    if (!ok) { char log[8192]{}; glGetProgramInfoLog(id,sizeof log,nullptr,log); std::fputs(log,stderr); }
    check(ok,"link game program"); return id;
}
using V = std::array<float,3>;
constexpr int side = 128;
static GLuint scene, depthPass, sceneFbo, depthFbo, worldMap, objectMap, buffer;
static GLint loc(GLuint pg, const char *name) { return glGetUniformLocation(pg,name); }
static GLuint maps(int unit) {
    GLuint tex; glGenTextures(1,&tex);
    glActiveTexture(GL_TEXTURE0+unit);
    glBindTexture(GL_TEXTURE_2D_ARRAY,tex);
    glTexImage3D(GL_TEXTURE_2D_ARRAY,0,GL_DEPTH_COMPONENT16,side,side,12,0,GL_DEPTH_COMPONENT,GL_UNSIGNED_SHORT,nullptr);
    for (GLenum f : {GL_TEXTURE_MIN_FILTER,GL_TEXTURE_MAG_FILTER})
        glTexParameteri(GL_TEXTURE_2D_ARRAY,f,GL_LINEAR);
    for (GLenum f : {GL_TEXTURE_WRAP_S,GL_TEXTURE_WRAP_T})
        glTexParameteri(GL_TEXTURE_2D_ARRAY,f,GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_COMPARE_MODE,GL_COMPARE_REF_TO_TEXTURE);
    glTexParameteri(GL_TEXTURE_2D_ARRAY,GL_TEXTURE_COMPARE_FUNC,GL_LEQUAL);
    return tex;
}
static void solid(int unit, unsigned char brightness) {
    GLuint tex; glGenTextures(1,&tex);
    glActiveTexture(GL_TEXTURE0+unit); glBindTexture(GL_TEXTURE_2D,tex);
    unsigned char pixel[]={brightness,brightness,brightness,255};
    glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,1,1,0,GL_RGBA,GL_UNSIGNED_BYTE,pixel);
    glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
}
static void setup() {
    scene=program(kSceneVertexShader,kSceneFragmentShader);
    depthPass=program(kShadowVertex,kShadowFragment);
    GLuint vao; glGenVertexArrays(1,&vao); glBindVertexArray(vao);
    glGenBuffers(1,&buffer); glBindBuffer(GL_ARRAY_BUFFER,buffer);
    glGenFramebuffers(1,&sceneFbo); glBindFramebuffer(GL_FRAMEBUFFER,sceneFbo);
    GLuint color; glGenRenderbuffers(1,&color); glBindRenderbuffer(GL_RENDERBUFFER,color);
    glRenderbufferStorage(GL_RENDERBUFFER,GL_RGBA8,64,64);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_RENDERBUFFER,color);
    check(glCheckFramebufferStatus(GL_FRAMEBUFFER)==GL_FRAMEBUFFER_COMPLETE,"receiver framebuffer");
    glGenFramebuffers(1,&depthFbo);
    solid(0,255); solid(1,0); solid(4,128);
    worldMap=maps(2); objectMap=maps(3);
    glUseProgram(scene);
    glUniform1i(loc(scene,"texture0"),0); glUniform1i(loc(scene,"texture1"),1);
    glUniform1i(loc(scene,"dynShadowMaps"),2); glUniform1i(loc(scene,"dynCasterMaps"),3);
    glUniform1i(loc(scene,"dynNormalMap"),4); glUniform1i(loc(scene,"dynCount"),1);
    glUniform1f(loc(scene,"dynEnabled"),1); glUniform1f(loc(scene,"useTexture1"),1);
    glUniform2f(loc(scene,"viewportSize"),64,64);
    glUniform4f(loc(scene,"dynPos[0]"),0,0,0,10);
    glUniform4f(loc(scene,"dynCol[0]"),1,1,1,1024);
    glUniform4f(loc(scene,"dynSpot[0]"),0,0,0,1);
    glUniform4f(loc(scene,"dynPar[0]"),0,0,-2,-2);
    check(glGetError()==GL_NO_ERROR,"initialize light uniforms");
}
// Use the basis from the real face matrix, including face orientation.
static V point(int face, float x, float y, float z) {
    float m[16], origin[3]={}; face_matrix(m,origin,face,0.05f,10);
    V p{};
    for (int i=0;i<3;++i) p[i]=m[i*4]*x+m[i*4+1]*y+m[i*4+3]*z;
    return p;
}
static constexpr int corners[][2]={{-1,-1},{1,-1},{1,1},{-1,-1},{1,1},{-1,1}};
static void renderShadowFace(GLuint map, int slot, int face, float offset, bool blocked) {
    glBindFramebuffer(GL_FRAMEBUFFER,depthFbo);
    GLenum none=GL_NONE; glDrawBuffers(1,&none); glReadBuffer(GL_NONE);
    glFramebufferTextureLayer(GL_FRAMEBUFFER,GL_DEPTH_ATTACHMENT,map,0,slot*6+face);
    check(glCheckFramebufferStatus(GL_FRAMEBUFFER)==GL_FRAMEBUFFER_COMPLETE,"shadow layer");
    glViewport(0,0,side,side); glEnable(GL_DEPTH_TEST); glClear(GL_DEPTH_BUFFER_BIT);
    if (!blocked) return;
    glUseProgram(depthPass);
    float m[16], origin[3]={}; face_matrix(m,origin,face,0.05f,10);
    glUniformMatrix4fv(loc(depthPass,"viewProj"),1,GL_FALSE,m);
    glUniform1f(loc(depthPass,"far"),10);
    V vertices[6];
    for(int i=0;i<6;++i) vertices[i]=point(face,offset+corners[i][0]*0.22f,0.35f+corners[i][1]*0.36f,2);
    glBufferData(GL_ARRAY_BUFFER,sizeof vertices,vertices,GL_STREAM_DRAW);
    glDisableVertexAttribArray(5); glEnableVertexAttribArray(0);
    glVertexAttribPointer(0,3,GL_FLOAT,GL_FALSE,sizeof(V),nullptr);
    glDrawArrays(GL_TRIANGLES,0,6);
}
static std::array<int,2> receiver(int face, int world, int object, bool model = false, float valid = 1.0f) {
    glBindFramebuffer(GL_FRAMEBUFFER,sceneFbo); glViewport(0,0,64,64);
    glDisable(GL_DEPTH_TEST); glClear(GL_COLOR_BUFFER_BIT);
    glUseProgram(scene);
    glUniform1f(loc(scene,"useTexture1"),model ? 0.0f : 1.0f);
    glUniform4f(loc(scene,"dynShadow[0]"),float(world),10,2.5f/side,float(object));
    struct Vertex { float xyzw[4], world[4]; };
    Vertex vertices[6];
    for(int i=0;i<6;++i) {
        float x=corners[i][0], y=corners[i][1]; auto p=point(face,1+x,0.7f+y*0.5f,4);
        vertices[i]={{32*(x+1),32*(1-y),0.5f,1},{p[0],p[1],p[2],valid}};
    }
    glBufferData(GL_ARRAY_BUFFER,sizeof vertices,vertices,GL_STREAM_DRAW);
    glEnableVertexAttribArray(0); glEnableVertexAttribArray(5);
    glVertexAttribPointer(0,4,GL_FLOAT,GL_FALSE,sizeof(Vertex),nullptr);
    glVertexAttribPointer(5,4,GL_FLOAT,GL_FALSE,sizeof(Vertex),reinterpret_cast<void*>(4*sizeof(float)));
    glVertexAttrib4f(1,1,1,1,1);
    glDrawArrays(GL_TRIANGLES,0,6);
    std::array<int,2> values{};
    for(int i=0;i<2;++i){unsigned char rgb[4]{}; glReadPixels(16+i*32,32,1,1,GL_RGBA,GL_UNSIGNED_BYTE,rgb); values[i]=rgb[0];}
    check(glGetError()==GL_NO_ERROR,"render and read scene"); return values;
}
int main() {
    context(); setup();
    for(int face=0;face<6;++face) {
        int w=1, o=0;
        // Clear the other faces. A wrong layer will leave the blocker invisible.
        for(int i=0;i<6;++i) {renderShadowFace(worldMap,w,i,0,false);renderShadowFace(objectMap,o,i,0,false);}
        auto lit=receiver(face,w,o);
        renderShadowFace(worldMap,w,face,0.25f,true);
        auto wall=receiver(face,w,o);
        renderShadowFace(worldMap,w,face,0,false); renderShadowFace(objectMap,o,face,0.75f,true);
        auto moved=receiver(face,w,o);
        auto prop=receiver(face,w,o,true);
        auto hud=receiver(face,w,o,true,0);
        check(prop[0]>240 && prop[1]<65, "model receives a moving object's shadow");
        check(hud[0]>240 && hud[1]>240, "HUD excluded from scene shadows");

        // A fixed lamp already contributes to the baked map. Only its occluded
        // portion should change when a guard moves in front of it.
        solid(1,140);
        glUseProgram(scene); glUniform4f(loc(scene,"dynPar[0]"),2,0,-2,-2);
        auto fixed=receiver(face,w,o);
        check(std::abs(fixed[0]-140)<=1 && fixed[1]<50, "fixed lamp shadows preserve unblocked baked lighting");
        auto fixedProp=receiver(face,w,o,true);
        check(fixedProp[0]>240 && fixedProp[1]<70, "fixed lamp casts onto model");
        renderShadowFace(worldMap,w,face,0.75f,true);
        auto behindWall=receiver(face,w,o);
        check(std::abs(behindWall[1]-140)<=1, "lamp behind a wall cannot darken another room");
        glUseProgram(scene); glUniform4f(loc(scene,"dynPar[0]"),0,0,-2,-2);
        solid(1,0);
        std::printf("face %d  lit %d/%d  wall %d/%d  object %d/%d\n",face,lit[0],lit[1],wall[0],wall[1],moved[0],moved[1]);
        check(lit[0]>100 && lit[1]>100 && wall[0]<30 && wall[1]>100 &&
              moved[0]>100 && moved[1]<30, "visible light and displaced cast shadow");
    }
    std::puts("PASS enhanced lighting, world shadows and object shadows on six faces"); return 0;
}
