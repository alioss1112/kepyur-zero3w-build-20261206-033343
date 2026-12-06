// SPDX-License-Identifier: GPL-2.0-only
// Native KMSDRM frontend for Kepyur; no window server.
#include <SDL.h>
#include <SDL_ttf.h>
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <string>
#include <stdexcept>
#include <vector>
#include "radio.h"
using Clock=std::chrono::steady_clock;
struct Picture { std::mutex m; std::vector<unsigned char> pixels; int w=0,h=0; unsigned long seq=0; Clock::time_point time{}; };
template<class F> bool complete(const F& f) { if constexpr(requires { f.y1; }) return f.y1>=f.height; else return true; }
static void label(SDL_Renderer* r, TTF_Font* font, const std::string& s,int x,int y) {
 if(!font) return; auto *surface=TTF_RenderUTF8_Blended(font,s.c_str(),SDL_Color{245,245,245,255}); if(!surface)return;
 auto *t=SDL_CreateTextureFromSurface(r,surface); SDL_Rect dst{x,y,surface->w,surface->h}; SDL_FreeSurface(surface);
 if(t){SDL_SetRenderDrawColor(r,0,0,0,220); SDL_Rect bg{x-5,y-3,dst.w+10,dst.h+6};SDL_RenderFillRect(r,&bg);SDL_RenderCopy(r,t,nullptr,&dst);SDL_DestroyTexture(t);}
}
int main(){
 if(SDL_Init(SDL_INIT_VIDEO|SDL_INIT_EVENTS)<0){fprintf(stderr,"SDL: %s\n",SDL_GetError());return 1;}
 TTF_Init(); SDL_ShowCursor(SDL_DISABLE); SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY,"1");
 SDL_DisplayMode dm{}; if(SDL_GetCurrentDisplayMode(0,&dm)!=0){fprintf(stderr,"display: %s\n",SDL_GetError());return 1;}
 SDL_Window* win=SDL_CreateWindow("Kepyur VRX",0,0,dm.w,dm.h,SDL_WINDOW_FULLSCREEN_DESKTOP|SDL_WINDOW_ALLOW_HIGHDPI);
 if(!win){fprintf(stderr,"window: %s\n",SDL_GetError());return 1;}
 SDL_Renderer* renderer=SDL_CreateRenderer(win,-1,SDL_RENDERER_ACCELERATED);
 if(!renderer)renderer=SDL_CreateRenderer(win,-1,SDL_RENDERER_SOFTWARE);
 if(!renderer){fprintf(stderr,"renderer: %s\n",SDL_GetError());return 1;}
 TTF_Font* font=TTF_OpenFont("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",24);
 Picture pic; SDL_Texture* tex=nullptr; int tw=0,th=0; unsigned long shown=0; bool run=true,overlay=true,wide=false; std::string mode="AUTO SCAN";
 auto clear=[&]{std::lock_guard<std::mutex> l(pic.m);pic.pixels.clear();pic.w=pic.h=0;pic.time={};++pic.seq;};
 auto draw=[&](const std::string& message){SDL_SetRenderDrawColor(renderer,0,0,0,255);SDL_RenderClear(renderer);label(renderer,font,message,24,24);SDL_RenderPresent(renderer);};
 draw("KEPYUR VRX | Initializing RTL8812BU...");
 try {
  kp::Radio radio([&](const kp::Frame& f){
   if(!f.data||f.width<=0||f.height<=0||f.width>2048||f.height>2048||!complete(f))return;
   std::lock_guard<std::mutex> l(pic.m);pic.w=f.width;pic.h=f.height;const size_t n=(size_t)f.width*f.height*4;
   pic.pixels.assign(f.data,f.data+n);pic.time=Clock::now();++pic.seq;
  });
  radio.open(-1); if(!radio.superspeed())throw std::runtime_error("RTL8812BU is not connected at USB 3 SuperSpeed");
  radio.set_strips(false);
  radio.set_diversity(kp::Diversity::One); // baseline CPU load; B toggles best antenna
  bool best=false; const int race[]={5658,5695,5732,5769,5806,5843,5880,5917}; int mhz=0;
  auto scan=[&]{radio.scan(kp::kAnalog);clear();mode="AUTO SCAN";mhz=0;};
  auto tune=[&](int f){radio.watch(f*1e6,kp::Kind::Analog);clear();mhz=f;mode=std::to_string(f)+" MHz";};
  if(const char* v=getenv("VRX_FREQUENCY")){int f=atoi(v);if(f>=5645&&f<=5945)tune(f);else scan();}else scan();
  auto next_scan=Clock::now()+std::chrono::seconds(20); auto last_draw=Clock::time_point{}; bool dirty=true;
  while(run){
   SDL_Event e;while(SDL_PollEvent(&e)){
    if(e.type==SDL_QUIT)run=false;
    if(e.type!=SDL_KEYDOWN||e.key.repeat)continue;
    auto k=e.key.keysym.sym; if(k>=SDLK_1&&k<=SDLK_8)tune(race[k-SDLK_1]);
    else if(k==SDLK_s){scan();next_scan=Clock::now()+std::chrono::seconds(20);}
    else if(k==SDLK_UP||k==SDLK_DOWN)tune(std::clamp((mhz?mhz:5800)+(k==SDLK_UP?1:-1),5645,5945));
    else if(k==SDLK_b){best=!best;radio.set_diversity(best?kp::Diversity::Best:kp::Diversity::One);}
    else if(k==SDLK_o)overlay=!overlay;else if(k==SDLK_f)wide=!wide;
    dirty=true;
   }
   auto now=Clock::now(); bool fresh=false;
   {std::lock_guard<std::mutex> l(pic.m);fresh=pic.time!=Clock::time_point{}&&now-pic.time<std::chrono::milliseconds(750);
    if(shown!=pic.seq){shown=pic.seq;dirty=true;if(!pic.pixels.empty()){
     if(!tex||tw!=pic.w||th!=pic.h){if(tex)SDL_DestroyTexture(tex);tw=pic.w;th=pic.h;tex=SDL_CreateTexture(renderer,SDL_PIXELFORMAT_RGBA32,SDL_TEXTUREACCESS_STREAMING,tw,th);}
     if(tex)SDL_UpdateTexture(tex,nullptr,pic.pixels.data(),tw*4);
    }else if(tex){SDL_DestroyTexture(tex);tex=nullptr;}}
   }
   if(mhz==0 && now>=next_scan){if(!fresh)scan();next_scan=now+std::chrono::seconds(20);dirty=true;}
   if(dirty||now-last_draw>std::chrono::milliseconds(200)){
    SDL_SetRenderDrawColor(renderer,0,0,0,255);SDL_RenderClear(renderer);
    int w,h;SDL_GetRendererOutputSize(renderer,&w,&h);double aspect=wide?16.0/9:4.0/3;int dw=w,dh=int(w/aspect);if(dh>h){dh=h;dw=int(h*aspect);}SDL_Rect dst{(w-dw)/2,(h-dh)/2,dw,dh};
    if(tex&&fresh)SDL_RenderCopy(renderer,tex,nullptr,&dst);
    if(!fresh)label(renderer,font,"NO LIVE VIDEO | "+mode,24,24);
    if(overlay){label(renderer,font,mode+" | "+(best?"BEST ANTENNA":"ANTENNA A"),24,65);label(renderer,font,"S scan | 1-8 Raceband | Up/Down 1 MHz | B antenna | O OSD | F aspect",24,std::max(100,h-45));}
    SDL_RenderPresent(renderer);last_draw=now;dirty=false;
   }
   SDL_Delay(2);
  }
  radio.close();
 }catch(const std::exception& e){fprintf(stderr,"VRX: %s\n",e.what());draw(std::string("VRX: ")+e.what());SDL_Delay(2500);return 1;}
 if(tex)SDL_DestroyTexture(tex);if(font)TTF_CloseFont(font);TTF_Quit();SDL_DestroyRenderer(renderer);SDL_DestroyWindow(win);SDL_Quit();return 0;
}
