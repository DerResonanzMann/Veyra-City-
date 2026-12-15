// Veyra City: GIF aus der Sofortwiederholung (siehe GifMaker.h).
//
// Ablauf:
//  1. Durchgang: das Ende des Videos dekodieren, nur Zeitstempel merken und aus einigen Bildern
//     ein Farb-Histogramm sammeln.
//  2. Palette: Median-Cut ueber das Histogramm -> 255 Farben fuer alle Bilder (Index 255 = durchsichtig).
//  3. Durchgang: dieselbe Stelle noch einmal dekodieren; die passenden Bilder verkleinern,
//     mit geordnetem Dithering (Bayer 8x8) auf die Palette bringen und ins GIF schreiben.
//     Bildpunkte, die sich zum vorherigen Bild nicht aendern, werden durchsichtig - das macht
//     die Datei deutlich kleiner.
#include "veyra/engine/GifMaker.h"
#include "veyra/engine/CaptureScale.h"

#include <algorithm>
#include <array>
#include <climits>
#include <cstdint>
#include <chrono>
#include <cmath>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>

#ifndef VEYRA_GIF_CORE_ONLY
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include "veyra/Log.h"
#include <format>
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/pixdesc.h>
}
#endif

namespace veyra::engine {
namespace gifcore {

// --- Verkleinern -------------------------------------------------------------------------------
// Flaechen-Mittelwert (Box-Filter mit Bruchteil-Gewichten), getrennt nach Zeilen und Spalten.
struct Taps {
    std::vector<int> first,count;
    std::vector<float> weight;   // je Ausgabepunkt count Gewichte hintereinander
    std::vector<int> offset;     // Beginn in weight
};

inline Taps makeTaps(int src,int dst){
    Taps t;
    t.first.resize(size_t(dst));t.count.resize(size_t(dst));t.offset.resize(size_t(dst));
    const double scale=double(src)/double(dst);
    for(int i=0;i<dst;++i){
        double a=i*scale,b=(i+1)*scale;
        if(scale<1.0){
            // Vergroessern (nur Farbebenen): linear zwischen den beiden Nachbarn.
            const double c=(i+0.5)*scale-0.5;
            int j=int(std::floor(c));const double f=c-j;
            const int j0=std::clamp(j,0,src-1),j1=std::clamp(j+1,0,src-1);
            t.first[size_t(i)]=j0;t.offset[size_t(i)]=int(t.weight.size());
            if(j1==j0){t.count[size_t(i)]=1;t.weight.push_back(1.0f);}
            else{t.count[size_t(i)]=2;t.weight.push_back(float(1.0-f));t.weight.push_back(float(f));}
            continue;
        }
        const int j0=std::clamp(int(std::floor(a)),0,src-1);
        const int j1=std::clamp(int(std::ceil(b))-1,j0,src-1);
        t.first[size_t(i)]=j0;t.count[size_t(i)]=j1-j0+1;t.offset[size_t(i)]=int(t.weight.size());
        double sum=0;
        std::vector<double> w;
        for(int j=j0;j<=j1;++j){
            const double lo=std::max(a,double(j)),hi=std::min(b,double(j+1));
            const double v=std::max(0.0,hi-lo);
            w.push_back(v);sum+=v;
        }
        if(sum<=0){w.assign(w.size(),1.0);sum=double(w.size());}
        for(double v:w)t.weight.push_back(float(v/sum));
    }
    return t;
}

// Eine Ebene (8 oder 16 Bit, mit Schrittweite fuer NV12/P010) auf dstW x dstH verkleinern.
// shift: P010 traegt die 10 Bit oben im 16-Bit-Wort.
template<class T>
void scalePlane(const uint8_t* base,int strideBytes,int step,int srcW,int srcH,int shift,
                const Taps& tx,const Taps& ty,int dstW,int dstH,std::vector<float>& tmp,float* out){
    tmp.resize(size_t(srcH)*size_t(dstW));
    for(int y=0;y<srcH;++y){
        const T* row=reinterpret_cast<const T*>(base+size_t(y)*size_t(strideBytes));
        float* o=tmp.data()+size_t(y)*size_t(dstW);
        for(int x=0;x<dstW;++x){
            const int f=tx.first[size_t(x)],n=tx.count[size_t(x)];
            const float* w=tx.weight.data()+tx.offset[size_t(x)];
            float s=0;
            for(int k=0;k<n;++k)s+=w[k]*float(unsigned(row[size_t(f+k)*size_t(step)])>>shift);
            o[x]=s;
        }
    }
    (void)srcW;
    for(int y=0;y<dstH;++y){
        const int f=ty.first[size_t(y)],n=ty.count[size_t(y)];
        const float* w=ty.weight.data()+ty.offset[size_t(y)];
        float* o=out+size_t(y)*size_t(dstW);
        std::fill(o,o+dstW,0.0f);
        for(int k=0;k<n;++k){
            const float* r=tmp.data()+size_t(f+k)*size_t(dstW);
            const float wk=w[k];
            for(int x=0;x<dstW;++x)o[x]+=wk*r[x];
        }
    }
}

// --- Farben ------------------------------------------------------------------------------------
struct ColorInfo {
    int bits=8;
    bool fullRange=false;
    double kr=0.2126,kb=0.0722;   // BT.709
    bool pq=false;                // HDR (PQ, BT.2020) -> auf SDR abbilden
};

// PQ -> Licht (in Vielfachen von 203 nits = SDR-Weiss) und Licht -> sRGB, beide als Tabellen.
struct HdrTables {
    std::array<float,4096> pqToLinear{};
    std::array<float,4096> toSrgb{};
    HdrTables(){
        const double m1=2610.0/16384,m2=2523.0/4096*128,c1=3424.0/4096,c2=2413.0/4096*32,c3=2392.0/4096*32;
        for(int i=0;i<4096;++i){
            const double e=i/4095.0,p=std::pow(e,1/m2);
            const double l=std::pow(std::max(p-c1,0.0)/(c2-c3*p),1/m1)*10000.0;
            pqToLinear[size_t(i)]=float(l/203.0);
            const double v=i/4095.0;
            toSrgb[size_t(i)]=float(v<=0.0031308?12.92*v:1.055*std::pow(v,1/2.4)-0.055);
        }
    }
};
inline const HdrTables& hdrTables(){static const HdrTables t;return t;}

// Y/U/V (verkleinert, Rohwerte) -> RGB 0..1.
inline void yuvToRgb(const ColorInfo& c,const float* y,const float* u,const float* v,size_t n,float* rgb){
    const double s=double(1<<(c.bits-8));
    const double yOff=c.fullRange?0.0:16.0*s,yScale=c.fullRange?255.0*s:219.0*s;
    const double cOff=128.0*s,cScale=c.fullRange?255.0*s:224.0*s;
    const double kg=1.0-c.kr-c.kb;
    const float crR=float(2*(1-c.kr)),cbB=float(2*(1-c.kb));
    const float gCr=float(2*(1-c.kr)*c.kr/kg),gCb=float(2*(1-c.kb)*c.kb/kg);
    const HdrTables* hdr=c.pq?&hdrTables():nullptr;
    for(size_t i=0;i<n;++i){
        const float Y=float((y[i]-yOff)/yScale),Cb=float((u[i]-cOff)/cScale),Cr=float((v[i]-cOff)/cScale);
        float r=Y+crR*Cr,g=Y-gCb*Cb-gCr*Cr,b=Y+cbB*Cb;
        if(hdr){
            auto lin=[&](float e){return hdr->pqToLinear[size_t(std::clamp(int(e*4095.0f+0.5f),0,4095))];};
            const float R=lin(r),G=lin(g),B=lin(b);
            // BT.2020 -> BT.709
            float r7=1.6605f*R-0.5876f*G-0.0728f*B,g7=-0.1246f*R+1.1329f*G-0.0083f*B,b7=-0.0182f*R-0.1006f*G+1.1187f*B;
            // Lichter weich abrunden (Reinhard, Weisspunkt 4 = ca. 800 nits).
            auto tone=[](float x){x=std::max(x,0.0f);return x*(1.0f+x/16.0f)/(1.0f+x);};
            r7=tone(r7);g7=tone(g7);b7=tone(b7);
            auto enc=[&](float x){return hdr->toSrgb[size_t(std::clamp(int(x*4095.0f+0.5f),0,4095))];};
            r=enc(r7);g=enc(g7);b=enc(b7);
        }
        rgb[i*3]=r;rgb[i*3+1]=g;rgb[i*3+2]=b;
    }
}

// Histogramm mit 5 Bit je Kanal; je Fach Anzahl und Summe der echten Farben.
struct Histogram {
    std::vector<uint64_t> count=std::vector<uint64_t>(32768,0);
    std::vector<uint64_t> sum=std::vector<uint64_t>(32768*3,0);
    uint64_t total=0;
    void add(const float* rgb,int w,int h,int stepPx){
        for(int y=0;y<h;y+=stepPx)for(int x=0;x<w;x+=stepPx){
            const float* p=rgb+(size_t(y)*size_t(w)+size_t(x))*3;
            const int r=std::clamp(int(p[0]*255.0f+0.5f),0,255),g=std::clamp(int(p[1]*255.0f+0.5f),0,255),b=std::clamp(int(p[2]*255.0f+0.5f),0,255);
            const size_t k=size_t((r>>3)<<10|(g>>3)<<5|(b>>3));
            ++count[k];sum[k*3]+=unsigned(r);sum[k*3+1]+=unsigned(g);sum[k*3+2]+=unsigned(b);++total;
        }
    }
};

using Palette=std::array<std::array<uint8_t,3>,256>;

// Median-Cut: teilt immer die Kiste mit der groessten (Anzahl x Spannweite) entlang ihrer
// laengsten Achse am gewichteten Median. Ergebnis: bis zu `colors` Farben (Mittel der echten Farben).
inline int medianCut(const Histogram& h,int colors,Palette& pal){
    for(auto& c:pal)c={0,0,0};
    std::vector<int> bins;
    for(int k=0;k<32768;++k)if(h.count[size_t(k)])bins.push_back(k);
    if(bins.empty())return 1;
    struct Box{int begin,end;uint64_t count;int lo[3],hi[3];};
    auto chan=[](int k,int c){return c==0?(k>>10)&31:c==1?(k>>5)&31:k&31;};
    auto measure=[&](Box& b){
        b.count=0;for(int c=0;c<3;++c){b.lo[c]=31;b.hi[c]=0;}
        for(int i=b.begin;i<b.end;++i){
            const int k=bins[size_t(i)];b.count+=h.count[size_t(k)];
            for(int c=0;c<3;++c){b.lo[c]=std::min(b.lo[c],chan(k,c));b.hi[c]=std::max(b.hi[c],chan(k,c));}
        }
    };
    std::vector<Box> boxes;
    Box first{0,int(bins.size()),0,{},{}};measure(first);boxes.push_back(first);
    // Grün wiegt fuer das Auge am meisten, dann Rot, dann Blau.
    const double axisWeight[3]={1.0,1.2,0.8};
    while(int(boxes.size())<colors){
        int best=-1;double bestScore=0;int bestAxis=0;
        for(size_t i=0;i<boxes.size();++i){
            const Box& b=boxes[i];
            if(b.end-b.begin<2)continue;
            int axis=0;double range=0;
            for(int c=0;c<3;++c){const double r=(b.hi[c]-b.lo[c])*axisWeight[c];if(r>range){range=r;axis=c;}}
            if(range<=0)continue;
            const double score=std::sqrt(double(b.count))*range;
            if(score>bestScore){bestScore=score;best=int(i);bestAxis=axis;}
        }
        if(best<0)break;
        Box b=boxes[size_t(best)];
        std::sort(bins.begin()+b.begin,bins.begin()+b.end,[&](int x,int y){return chan(x,bestAxis)<chan(y,bestAxis);});
        uint64_t acc=0;int cut=b.begin+1;
        for(int i=b.begin;i<b.end-1;++i){acc+=h.count[size_t(bins[size_t(i)])];cut=i+1;if(acc*2>=b.count)break;}
        Box a{b.begin,cut,0,{},{}},c{cut,b.end,0,{},{}};
        measure(a);measure(c);
        boxes[size_t(best)]=a;boxes.push_back(c);
    }
    int n=0;
    for(const Box& b:boxes){
        uint64_t s[3]={0,0,0},cnt=0;
        for(int i=b.begin;i<b.end;++i){const size_t k=size_t(bins[size_t(i)]);cnt+=h.count[k];for(int c=0;c<3;++c)s[c]+=h.sum[k*3+size_t(c)];}
        if(!cnt)continue;
        for(int c=0;c<3;++c)pal[size_t(n)][size_t(c)]=uint8_t(std::clamp<uint64_t>((s[c]+cnt/2)/cnt,0,255));
        ++n;
    }
    return std::max(n,1);
}

// Naechste Palettenfarbe, zwischengespeichert in 6 Bit je Kanal.
struct Nearest {
    const Palette& pal;int colors;
    std::vector<uint16_t> cache=std::vector<uint16_t>(262144,0xFFFF);
    Nearest(const Palette& p,int n):pal(p),colors(n){}
    uint8_t find(int r,int g,int b){
        const size_t k=size_t((r>>2)<<12|(g>>2)<<6|(b>>2));
        uint16_t& v=cache[k];
        if(v!=0xFFFF)return uint8_t(v);
        const int cr=(r&~3)+2,cg=(g&~3)+2,cb=(b&~3)+2;
        int best=0,bestD=INT32_MAX;
        for(int i=0;i<colors;++i){
            const int dr=cr-pal[size_t(i)][0],dg=cg-pal[size_t(i)][1],db=cb-pal[size_t(i)][2];
            const int d=2*dr*dr+4*dg*dg+3*db*db;
            if(d<bestD){bestD=d;best=i;}
        }
        v=uint16_t(best);
        return uint8_t(best);
    }
};

// Geordnetes Dithering (Bayer 8x8): bei stehenden Bildteilen in jedem Bild dasselbe Muster.
inline void quantize(const float* rgb,int w,int h,Nearest& lookup,float strength,std::vector<uint8_t>& out){
    static const int bayer[8][8]={{0,32,8,40,2,34,10,42},{48,16,56,24,50,18,58,26},{12,44,4,36,14,46,6,38},{60,28,52,20,62,30,54,22},
                                  {3,35,11,43,1,33,9,41},{51,19,59,27,49,17,57,25},{15,47,7,39,13,45,5,37},{63,31,55,23,61,29,53,21}};
    out.resize(size_t(w)*size_t(h));
    for(int y=0;y<h;++y)for(int x=0;x<w;++x){
        const float d=(float(bayer[y&7][x&7])+0.5f)/64.0f-0.5f;
        const float* p=rgb+(size_t(y)*size_t(w)+size_t(x))*3;
        const float o=d*strength;
        const int r=std::clamp(int(p[0]*255.0f+o+0.5f),0,255),g=std::clamp(int(p[1]*255.0f+o+0.5f),0,255),b=std::clamp(int(p[2]*255.0f+o+0.5f),0,255);
        out[size_t(y)*size_t(w)+size_t(x)]=lookup.find(r,g,b);
    }
}

// --- GIF schreiben -----------------------------------------------------------------------------
class GifWriter {
public:
    static constexpr uint8_t kTransparent=255;
    bool open(const std::filesystem::path& path,int w,int h,const Palette& pal){
        f_.open(path,std::ios::binary|std::ios::trunc);
        if(!f_)return false;
        w_=w;h_=h;
        canvas_.assign(size_t(w)*size_t(h),0);
        put("GIF89a",6);u16(uint16_t(w));u16(uint16_t(h));
        put8(0xF7);put8(0);put8(0);                       // globale Farbtabelle, 256 Eintraege
        for(const auto& c:pal){put8(c[0]);put8(c[1]);put8(c[2]);}
        // NETSCAPE2.0: endlos wiederholen.
        put8(0x21);put8(0xFF);put8(11);put("NETSCAPE2.0",11);put8(3);put8(1);u16(0);put8(0);
        return bool(f_);
    }
    // idx: volles Bild (w x h) als Palettenindizes; delayCs in Hundertstelsekunden.
    bool frame(const std::vector<uint8_t>& idx,int delayCs){
        int x0=0,y0=0,x1=w_-1,y1=h_-1;
        const bool firstFrame=frames_==0;
        if(!firstFrame){
            x0=w_;y0=h_;x1=-1;y1=-1;
            for(int y=0;y<h_;++y){
                const uint8_t* a=idx.data()+size_t(y)*size_t(w_);const uint8_t* c=canvas_.data()+size_t(y)*size_t(w_);
                for(int x=0;x<w_;++x)if(a[x]!=c[x]){x0=std::min(x0,x);x1=std::max(x1,x);y0=std::min(y0,y);y1=std::max(y1,y);}
            }
            if(x1<0){x0=y0=x1=y1=0;}   // nichts geaendert: ein durchsichtiger Punkt traegt die Zeit
        }
        const int fw=x1-x0+1,fh=y1-y0+1;
        // Grafiksteuerung: nicht entfernen (1), ab dem zweiten Bild mit Durchsichtigkeit.
        put8(0x21);put8(0xF9);put8(4);put8(uint8_t((1<<2)|(firstFrame?0:1)));u16(uint16_t(std::clamp(delayCs,1,65535)));
        put8(firstFrame?0:kTransparent);put8(0);
        put8(0x2C);u16(uint16_t(x0));u16(uint16_t(y0));u16(uint16_t(fw));u16(uint16_t(fh));put8(0);
        px_.resize(size_t(fw)*size_t(fh));
        bool changed=false;
        for(int y=0;y<fh;++y)for(int x=0;x<fw;++x){
            const size_t s=size_t(y0+y)*size_t(w_)+size_t(x0+x);
            uint8_t v=idx[s];
            if(!firstFrame){
                if(v==canvas_[s])v=kTransparent;else{canvas_[s]=v;changed=true;}
            }else canvas_[s]=v;
            px_[size_t(y)*size_t(fw)+size_t(x)]=v;
        }
        (void)changed;
        lzw(px_);
        ++frames_;
        return bool(f_);
    }
    bool close(){put8(0x3B);f_.close();return !f_.fail();}
    int frames() const{return frames_;}
private:
    std::ofstream f_;
    int w_=0,h_=0,frames_=0;
    std::vector<uint8_t> canvas_,px_;
    // Ausgabe der LZW-Daten in Bloecken zu 255 Bytes.
    std::vector<uint8_t> block_;
    uint32_t bitBuf_=0;int bitCount_=0;
    void put(const char* s,size_t n){f_.write(s,std::streamsize(n));}
    void put8(uint8_t b){f_.put(char(b));}
    void u16(uint16_t v){put8(uint8_t(v&255));put8(uint8_t(v>>8));}
    void flushBlock(){if(block_.empty())return;put8(uint8_t(block_.size()));f_.write(reinterpret_cast<const char*>(block_.data()),std::streamsize(block_.size()));block_.clear();}
    void code(int c,int size){
        bitBuf_|=uint32_t(c)<<bitCount_;bitCount_+=size;
        while(bitCount_>=8){block_.push_back(uint8_t(bitBuf_&255));bitBuf_>>=8;bitCount_-=8;if(block_.size()==255)flushBlock();}
    }
    // LZW wie in gif.h (Charlie Tangora, Public Domain), Woerterbuch als kleine Hash-Tabelle.
    void lzw(const std::vector<uint8_t>& px){
        constexpr int kMin=8,kClear=1<<kMin;
        constexpr int kSlots=1<<13;
        std::vector<uint32_t> keys(kSlots,0xFFFFFFFFu);std::vector<uint16_t> vals(kSlots,0);
        auto reset=[&]{std::fill(keys.begin(),keys.end(),0xFFFFFFFFu);};
        auto slot=[&](uint32_t key){uint32_t hsh=(key*2654435761u)>>19;while(keys[hsh]!=0xFFFFFFFFu&&keys[hsh]!=key)hsh=(hsh+1)&(kSlots-1);return hsh;};
        put8(kMin);
        bitBuf_=0;bitCount_=0;block_.clear();
        int size=kMin+1,maxCode=kClear+1;
        code(kClear,size);
        int cur=-1;
        for(uint8_t v:px){
            if(cur<0){cur=v;continue;}
            const uint32_t key=uint32_t(cur)<<8|v;
            const uint32_t s=slot(key);
            if(keys[s]==key){cur=vals[s];continue;}
            code(cur,size);
            keys[s]=key;vals[s]=uint16_t(++maxCode);
            if(maxCode>=(1<<size))++size;
            if(maxCode==4095){code(kClear,size);reset();size=kMin+1;maxCode=kClear+1;}
            cur=v;
        }
        if(cur>=0)code(cur,size);
        code(kClear,size);
        code(kClear+1,kMin+1);
        if(bitCount_>0){block_.push_back(uint8_t(bitBuf_&255));bitBuf_=0;bitCount_=0;}
        flushBlock();
        put8(0);
    }
};

// Verzoegerung von Bild k (Hundertstel), ohne dass sich Rundungsfehler aufsummieren.
inline int delayCs(int k,int fps){return int(std::lround(100.0*(k+1)/fps)-std::lround(100.0*k/fps));}

}  // namespace gifcore

#ifndef VEYRA_GIF_CORE_ONLY
namespace {
using namespace gifcore;

std::string utf8(const std::wstring& w){
    if(w.empty())return {};
    const int n=WideCharToMultiByte(CP_UTF8,0,w.c_str(),int(w.size()),nullptr,0,nullptr,nullptr);
    std::string s(size_t(std::max(n,0)),'\0');
    if(n>0)WideCharToMultiByte(CP_UTF8,0,w.c_str(),int(w.size()),s.data(),n,nullptr,nullptr);
    return s;
}

// Ein Video oeffnen und Bild fuer Bild dekodieren (Software-Decoder, nie die Grafikkarte).
struct Decoder {
    AVFormatContext* fmt=nullptr;
    AVCodecContext* ctx=nullptr;
    AVFrame* frame=nullptr;
    AVPacket* pkt=nullptr;
    int stream=-1;
    AVRational tb{1,1};
    int64_t startPts=0,durationPts=0;
    std::wstring error;
    std::string detail;   // fuer das Log
    ~Decoder(){
        if(pkt)av_packet_free(&pkt);
        if(frame)av_frame_free(&frame);
        if(ctx)avcodec_free_context(&ctx);
        if(fmt)avformat_close_input(&fmt);
    }
    bool open(const std::wstring& path){
        const std::string p=utf8(path);
        if(avformat_open_input(&fmt,p.c_str(),nullptr,nullptr)<0){error=L"Wiederholung konnte nicht gelesen werden";detail="open";return false;}
        if(avformat_find_stream_info(fmt,nullptr)<0){error=L"Wiederholung konnte nicht gelesen werden";detail="stream-info";return false;}
        const AVCodec* codec=nullptr;
        stream=av_find_best_stream(fmt,AVMEDIA_TYPE_VIDEO,-1,-1,&codec,0);
        if(stream<0||!codec){error=L"Wiederholung konnte nicht gelesen werden";detail="no-video-stream";return false;}
        AVStream* st=fmt->streams[stream];
        tb=st->time_base;
        startPts=st->start_time!=AV_NOPTS_VALUE?st->start_time:0;
        if(st->duration!=AV_NOPTS_VALUE&&st->duration>0)durationPts=st->duration;
        else if(fmt->duration>0)durationPts=av_rescale_q(fmt->duration,AVRational{1,AV_TIME_BASE},tb);
        ctx=avcodec_alloc_context3(codec);
        if(!ctx||avcodec_parameters_to_context(ctx,st->codecpar)<0){error=L"Wiederholung konnte nicht gelesen werden";detail="codec-context";return false;}
        ctx->thread_count=4;   // die Konsole spielt, der PC rechnet die Effekte - nicht alles belegen
        ctx->pkt_timebase=tb;
        if(avcodec_open2(ctx,codec,nullptr)<0){error=L"Wiederholung konnte nicht gelesen werden";detail="codec-open";return false;}
        frame=av_frame_alloc();pkt=av_packet_alloc();
        if(!frame||!pkt){error=L"Wiederholung konnte nicht gelesen werden";detail="alloc";return false;}
        return true;
    }
    void seekTo(int64_t pts){
        if(pts<=startPts)return;
        if(av_seek_frame(fmt,stream,pts,AVSEEK_FLAG_BACKWARD)>=0)avcodec_flush_buffers(ctx);
    }
    // onFrame(frame, pts) -> false bricht ab.
    template<class F> bool run(F&& onFrame,const std::atomic<bool>* cancel){
        auto drain=[&]()->int{
            for(;;){
                const int r=avcodec_receive_frame(ctx,frame);
                if(r==AVERROR(EAGAIN)||r==AVERROR_EOF)return 0;
                if(r<0)return r;
                const int64_t pts=frame->best_effort_timestamp!=AV_NOPTS_VALUE?frame->best_effort_timestamp:frame->pts;
                const bool go=pts==AV_NOPTS_VALUE||onFrame(frame,pts);
                av_frame_unref(frame);
                if(!go)return 1;
                if(cancel&&cancel->load())return 1;
            }
        };
        for(;;){
            const int r=av_read_frame(fmt,pkt);
            if(r<0)break;
            if(pkt->stream_index==stream){
                const int s=avcodec_send_packet(ctx,pkt);
                av_packet_unref(pkt);
                if(s<0&&s!=AVERROR(EAGAIN)){
                    // Ein kaputtes Paket ueberspringen statt alles abzubrechen.
                    continue;
                }
                const int d=drain();
                if(d==1)return !(cancel&&cancel->load());
                if(d<0){error=L"Wiederholung konnte nicht gelesen werden";detail="decode";return false;}
            }else av_packet_unref(pkt);
        }
        avcodec_send_packet(ctx,nullptr);
        const int d=drain();
        if(d<0){error=L"Wiederholung konnte nicht gelesen werden";detail="decode";return false;}
        return !(cancel&&cancel->load());
    }
};

// Bildformat des Decoders -> wie die Ebenen gelesen werden.
struct Layout {
    bool ok=false,nv=false,wide=false;int shift=0;
};
Layout layoutOf(int format){
    Layout l;
    switch(format){
    case AV_PIX_FMT_YUV420P:l.ok=true;break;   // Vollbereich (frueher yuvj420p) kommt ueber color_range
    case AV_PIX_FMT_YUV420P10LE:l.ok=true;l.wide=true;break;
    case AV_PIX_FMT_NV12:l.ok=true;l.nv=true;break;
    case AV_PIX_FMT_P010LE:l.ok=true;l.nv=true;l.wide=true;l.shift=6;break;
    default:break;
    }
    return l;
}

ColorInfo colorOf(const AVFrame* f){
    ColorInfo c;
    const Layout l=layoutOf(f->format);
    c.bits=l.wide?10:8;
    c.fullRange=f->color_range==AVCOL_RANGE_JPEG;
    switch(f->colorspace){
    case AVCOL_SPC_BT2020_NCL:case AVCOL_SPC_BT2020_CL:c.kr=0.2627;c.kb=0.0593;break;
    case AVCOL_SPC_BT709:c.kr=0.2126;c.kb=0.0722;break;
    case AVCOL_SPC_SMPTE170M:case AVCOL_SPC_BT470BG:c.kr=0.299;c.kb=0.114;break;
    default:if(f->height<720){c.kr=0.299;c.kb=0.114;}break;
    }
    c.pq=f->color_trc==AVCOL_TRC_SMPTE2084;
    return c;
}

// Ein dekodiertes Bild -> RGB (0..1) in Zielgroesse.
struct Converter {
    int dstW=0,dstH=0,srcW=0,srcH=0;
    // Veyra City: Hochformat - nur die Spalten cropLeft .. cropLeft+cropW (gerade; cropW 0 = ganze Breite).
    int cropLeft=0,cropW=0;
    Taps lx,ly,cx,cy;
    std::vector<float> y,u,v,tmp,rgb;
    bool convert(const AVFrame* f){
        const Layout l=layoutOf(f->format);
        if(!l.ok)return false;
        const int left=(cropW>0&&cropLeft+cropW<=f->width)?cropLeft:0;
        const int width=(cropW>0&&cropLeft+cropW<=f->width)?cropW:f->width;
        if(width!=srcW||f->height!=srcH){
            srcW=width;srcH=f->height;
            lx=makeTaps(srcW,dstW);ly=makeTaps(srcH,dstH);
            cx=makeTaps((srcW+1)/2,dstW);cy=makeTaps((srcH+1)/2,dstH);
        }
        const size_t n=size_t(dstW)*size_t(dstH);
        y.resize(n);u.resize(n);v.resize(n);rgb.resize(n*3);
        const int cw=(srcW+1)/2,ch=(srcH+1)/2;
        const size_t lo=size_t(left),co=size_t(left/2);   // Versatz in Bildpunkten (Helligkeit / Farbe)
        if(l.wide){
            const size_t b=sizeof(uint16_t);
            scalePlane<uint16_t>(f->data[0]+lo*b,f->linesize[0],1,srcW,srcH,l.shift,lx,ly,dstW,dstH,tmp,y.data());
            if(l.nv){
                scalePlane<uint16_t>(f->data[1]+co*2*b,f->linesize[1],2,cw,ch,l.shift,cx,cy,dstW,dstH,tmp,u.data());
                scalePlane<uint16_t>(f->data[1]+co*2*b+b,f->linesize[1],2,cw,ch,l.shift,cx,cy,dstW,dstH,tmp,v.data());
            }else{
                scalePlane<uint16_t>(f->data[1]+co*b,f->linesize[1],1,cw,ch,0,cx,cy,dstW,dstH,tmp,u.data());
                scalePlane<uint16_t>(f->data[2]+co*b,f->linesize[2],1,cw,ch,0,cx,cy,dstW,dstH,tmp,v.data());
            }
        }else{
            scalePlane<uint8_t>(f->data[0]+lo,f->linesize[0],1,srcW,srcH,0,lx,ly,dstW,dstH,tmp,y.data());
            if(l.nv){
                scalePlane<uint8_t>(f->data[1]+co*2,f->linesize[1],2,cw,ch,0,cx,cy,dstW,dstH,tmp,u.data());
                scalePlane<uint8_t>(f->data[1]+co*2+1,f->linesize[1],2,cw,ch,0,cx,cy,dstW,dstH,tmp,v.data());
            }else{
                scalePlane<uint8_t>(f->data[1]+co,f->linesize[1],1,cw,ch,0,cx,cy,dstW,dstH,tmp,u.data());
                scalePlane<uint8_t>(f->data[2]+co,f->linesize[2],1,cw,ch,0,cx,cy,dstW,dstH,tmp,v.data());
            }
        }
        yuvToRgb(colorOf(f),y.data(),u.data(),v.data(),n,rgb.data());
        return true;
    }
};

}  // namespace

GifResult makeGifFromVideo(const std::wstring& video,const std::wstring& gif,const GifSettings& settings,const std::atomic<bool>* cancel){
    using clock=std::chrono::steady_clock;
    const auto began=clock::now();
    GifResult res;res.path=gif;
    const double want=std::clamp(settings.seconds,0.5,60.0);
    const int fps=std::clamp(settings.fps,1,50);
    auto cancelled=[&]{return cancel&&cancel->load();};

    // --- 1. Durchgang: Zeitstempel und Farben -----------------------------------------------
    std::vector<int64_t> picks;   // Videobilder, die ins GIF kommen (Zeitstempel, aufsteigend)
    std::vector<int> delays;      // ihre Verzoegerung in Hundertstelsekunden
    Histogram hist;
    Converter conv;
    int64_t seekPts=0;
    {
        Decoder d;
        if(!d.open(video)){res.error=d.error;veyra::log::warn("gif",std::format("open failed detail={}",d.detail));return res;}
        const int srcW=d.ctx->width,srcH=d.ctx->height;
        if(srcW<=0||srcH<=0){res.error=L"Wiederholung konnte nicht gelesen werden";return res;}
        if(settings.vertical){
            // Hochformat 9:16: Streifen um settings.center; "Groesse" ist dann die kurze Seite (480 -> 480x854).
            uint32_t left=0,width=uint32_t(srcW);
            verticalCropSpan(uint32_t(srcW),uint32_t(srcH),settings.center,left,width);
            if(width<uint32_t(srcW)){conv.cropLeft=int(left);conv.cropW=int(width);}
            const int cropW=int(width);
            conv.dstW=std::max(2,std::clamp(std::min(settings.height,cropW),16,cropW)&~1);
            conv.dstH=std::max(2,int(std::lround(double(srcH)*conv.dstW/cropW))&~1);
        }else{
            conv.dstH=std::max(2,std::clamp(std::min(settings.height,srcH),16,srcH)&~1);
            conv.dstW=std::max(2,int(std::lround(double(srcW)*conv.dstH/srcH))&~1);
        }
        const double tbs=av_q2d(d.tb);
        const int64_t endPts=d.startPts+d.durationPts;
        seekPts=d.durationPts>0?std::max<int64_t>(d.startPts,endPts-int64_t((want+1.5)/tbs)):d.startPts;
        d.seekTo(seekPts);
        // Farben aus etwa 24 Bildern im geschaetzten Bereich, jedes 2. Pixel.
        const int64_t histStep=std::max<int64_t>(1,int64_t(want/24.0/tbs));
        int64_t nextHist=d.durationPts>0?endPts-int64_t(want/tbs):INT64_MIN;
        std::vector<int64_t> stamps;
        bool badFormat=false;
        const bool ok=d.run([&](AVFrame* f,int64_t pts){
            stamps.push_back(pts);
            if(pts>=nextHist){
                if(!conv.convert(f)){badFormat=true;return false;}
                hist.add(conv.rgb.data(),conv.dstW,conv.dstH,2);
                nextHist=(nextHist==INT64_MIN?pts:nextHist)+histStep;
                if(nextHist<=pts)nextHist=pts+histStep;
            }
            return true;
        },cancel);
        if(badFormat){res.error=L"Bildformat der Wiederholung wird nicht unterstützt";return res;}
        if(!ok){res.error=cancelled()?L"Abgebrochen":d.error;veyra::log::warn("gif",std::format("pass1 failed detail={}",d.detail));return res;}
        if(stamps.empty()||hist.total==0){res.error=L"Wiederholung konnte nicht gelesen werden";return res;}
        std::sort(stamps.begin(),stamps.end());
        stamps.erase(std::unique(stamps.begin(),stamps.end()),stamps.end());
        // Abstand der Videobilder (Median).
        double frameDur=1.0/30;
        if(stamps.size()>1){
            std::vector<int64_t> diffs;
            for(size_t i=1;i<stamps.size();++i)diffs.push_back(stamps[i]-stamps[i-1]);
            std::nth_element(diffs.begin(),diffs.begin()+ptrdiff_t(diffs.size()/2),diffs.end());
            frameDur=std::max(1e-3,double(diffs[diffs.size()/2])*tbs);
        }
        // Die letzten `want` Sekunden: GIF-Bild k zeigt das letzte Videobild bis zu seinem Zeitpunkt.
        // Gleiche Videobilder hintereinander (GIF schneller als das Video) werden zusammengelegt.
        const double tEnd=double(stamps.back())*tbs+frameDur;
        const double length=std::min(want,tEnd-double(stamps.front())*tbs);
        const int count=std::max(1,int(std::lround(length*fps)));
        res.seconds=double(count)/fps;
        for(int k=0;k<count;++k){
            const double t=tEnd-double(count)/fps+double(k)/fps+frameDur*0.25;
            auto it=std::upper_bound(stamps.begin(),stamps.end(),int64_t(std::floor(t/tbs)));
            const int64_t pick=it==stamps.begin()?stamps.front():*(it-1);
            const int dl=delayCs(k,fps);
            if(!picks.empty()&&picks.back()==pick)delays.back()+=dl;
            else{picks.push_back(pick);delays.push_back(dl);}
        }
    }

    // --- 2. Palette ------------------------------------------------------------------------
    gifcore::Palette pal;
    const int colors=medianCut(hist,255,pal);
    Nearest lookup(pal,colors);

    // --- 3. Durchgang: Bilder schreiben ---------------------------------------------------
    {
        Decoder d;
        if(!d.open(video)){res.error=d.error;return res;}
        d.seekTo(seekPts);
        GifWriter w;
        std::error_code ec;
        std::filesystem::create_directories(std::filesystem::path(gif).parent_path(),ec);
        if(!w.open(std::filesystem::path(gif),conv.dstW,conv.dstH,pal)){res.error=L"GIF-Datei konnte nicht geschrieben werden";return res;}
        size_t next=0;
        std::vector<uint8_t> idx;
        int carry=0;   // Zeit von Bildern, die im 2. Durchgang fehlen, geht an das naechste
        const bool ok=d.run([&](AVFrame* f,int64_t pts){
            while(next<picks.size()&&picks[next]<pts){carry+=delays[next];++next;}
            if(next>=picks.size())return false;
            if(picks[next]!=pts)return true;
            if(!conv.convert(f))return false;
            quantize(conv.rgb.data(),conv.dstW,conv.dstH,lookup,20.0f,idx);
            const int dl=delays[next]+carry;carry=0;++next;
            if(!w.frame(idx,dl))return false;
            return next<picks.size();
        },cancel);
        const int written=w.frames();
        const bool closed=w.close();
        if(!ok||!closed||written==0){
            std::filesystem::remove(std::filesystem::path(gif),ec);
            res.error=cancelled()?L"Abgebrochen":(!d.error.empty()?d.error:L"GIF-Datei konnte nicht geschrieben werden");
            return res;
        }
        res.ok=true;res.frames=written;res.width=conv.dstW;res.height=conv.dstH;
        res.bytes=uint64_t(std::filesystem::file_size(std::filesystem::path(gif),ec));
    }
    res.ms=std::chrono::duration_cast<std::chrono::milliseconds>(clock::now()-began).count();
    veyra::log::info("gif",std::format("gif saved path={} {}x{} frames={} seconds={:.2f} fps={} bytes={} ms={}",
        utf8(gif),res.width,res.height,res.frames,res.seconds,fps,res.bytes,res.ms));
    return res;
}

struct GifJob::Shared {
    mutable std::mutex m;
    std::atomic<bool> cancel{false};
    bool done=false;
    GifResult result;
};

GifJob::GifJob(std::wstring video,std::wstring gif,GifSettings settings,bool removeVideo):s_(std::make_shared<Shared>()){
    auto s=s_;
    try{
        std::thread([s,video=std::move(video),gif=std::move(gif),settings,removeVideo]{
            SetThreadPriority(GetCurrentThread(),THREAD_PRIORITY_BELOW_NORMAL);
            GifResult r;
            try{r=makeGifFromVideo(video,gif,settings,&s->cancel);}
            catch(...){r.ok=false;r.error=L"GIF konnte nicht erstellt werden";}
            if(!r.ok)veyra::log::warn("gif",std::format("gif failed path={} error={}",utf8(gif),utf8(r.error)));
            if(removeVideo){std::error_code ec;std::filesystem::remove(std::filesystem::path(video),ec);}
            std::lock_guard lock(s->m);
            s->result=std::move(r);s->done=true;
        }).detach();
    }catch(...){
        std::lock_guard lock(s->m);
        s->result.error=L"GIF konnte nicht erstellt werden";s->done=true;
    }
}
GifJob::~GifJob(){s_->cancel=true;}
bool GifJob::done() const{std::lock_guard lock(s_->m);return s_->done;}
GifResult GifJob::result() const{std::lock_guard lock(s_->m);return s_->result;}
#endif

}
