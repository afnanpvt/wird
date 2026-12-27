// Shared by every reading-timer place (see lib/widgets/sky_scene.dart).
#include <flutter/runtime_effect.glsl>
precision highp float;
uniform vec2 res;  // size being painted
uniform float p;   // 0..1 through this place, moves the light
uniform float k;   // 0..1 dissolve in over whatever is underneath
uniform float t;   // seconds, drifts clouds and water
uniform sampler2D nz; // 256x256 random values; r,g,b = this texel, right, below
out vec4 fragColor;
#define px (1./res.y)
float h1(vec2 q){q=fract(q*vec2(123.34,456.21));q+=dot(q,q+45.32);return fract(q.x*q.y);}
float ns(vec2 q){vec2 i=floor(q),f=q-i;f=f*f*f*(f*(f*6.-15.)+10.);vec2 c=fract((i+.5)/256.);vec3 n=texture(nz,c).rgb;float w=texture(nz,fract((i+1.5)/256.)).r;return mix(mix(n.x,n.y,f.x),mix(n.z,w,f.x),f.y);}
float fbm(vec2 q){float a=.5,s=0.;for(int i=0;i<5;i++){s+=a*ns(q);q=mat2(1.62,1.18,-1.18,1.62)*q+3.7;a*=.5;}return s;}
float ridge(float x,float f,float o){float s=0.,a=.55;for(int i=0;i<5;i++){float n=ns(vec2(x*f+o,o*1.7));s+=a*(1.-abs(n*2.-1.));f*=2.07;o+=13.1;a*=.42;}return s;}
vec3 C(float r,float g,float b){return pow(vec3(r,g,b)/255.,vec3(2.2));}
// smoothstep spelled out: edges are often passed high-to-low, which the built-in leaves undefined
float S(float a,float b,float x){x=clamp((x-a)/(b-a),0.,1.);return x*x*(3.-2.*x);}
float cv(float d){return S(px*.8,-px*.8,d);}
float box(vec2 q,vec2 c,vec2 s){vec2 d=abs(q-c)-s;return length(max(d,0.))+min(max(d.x,d.y),0.);}
float mosque(vec2 q){float d=box(q,vec2(0.,.010),vec2(.034,.014));d=min(d,max(length((q-vec2(0.,.026))*vec2(1.,.86))-.0215,-(q.y-.022)));d=min(d,box(q,vec2(0.,.0505),vec2(.0008,.007)));
 for(int i=0;i<2;i++){float s=i==0?-1.:1.;vec2 e=q-vec2(s*.045,0.);d=min(d,box(e,vec2(0.,.034),vec2(.0033,.036)));d=min(d,box(e,vec2(0.,.056),vec2(.0055,.0013)));float j=(e.y-.07)/.017;d=min(d,max(abs(e.x)-.0036*(1.-j),max(.07-e.y,e.y-.087)));}
 d=min(d,length((q-vec2(-.026,.024))*vec2(1.,.9))-.009);d=min(d,length((q-vec2(.026,.024))*vec2(1.,.9))-.009);return d;}
// a row of firs standing on y=0
float firs(vec2 q,float f,float hm,float o){float d=1.,c=floor(q.x*f);for(int i=-1;i<=1;i++){float id=c+float(i),r=h1(vec2(id,o)),r2=h1(vec2(id,o+3.));float hh=hm*(.45+.55*r),x=abs(q.x-(id+.5+(r2-.5)*.7)/f),y=q.y/hh;float tier=fract(y*(5.+3.*r2));float w=hh*.23*max(1.-y,0.)*(1.18-.5*tier)+.0008;d=min(d,max(x-w,(y-1.)*hh));}return d;}
vec3 air(vec2 u,vec3 zen,vec3 mid,vec3 ho,vec2 sp,vec3 sun,float glow,float R,float cl,float star,float moon){
 float y=max(u.y,0.);vec3 c=mix(ho,mid,S(0.,.2,y));c=mix(c,zen,S(.1,.62,y));vec2 sd=u-sp;float d=length(sd);c+=sun*glow*(.55*exp(-d*9.)+.22*exp(-d*3.));
 if(star>0.){vec2 g=u*70.,i=floor(g);float h=h1(i);if(h>.93){vec2 o=vec2(h1(i+7.),h1(i+19.))*.7+.15;float r=length(fract(g)-o)/70./px;c+=vec3(.85,.9,1.)*star*S(1.3,.2,r)*(.25+.75*fract(h*771.))*S(.03,.2,u.y)*(.8+.2*sin(t*2.+h*4000.));}}
 float D=S(R+px,R-px,d);if(moon>.5){float mr=fbm(sd*46.+4.);c=mix(c,vec3(.97,.95,.88)*(.74+.4*S(.3,.62,mr)),D);}else c=mix(c,sun*.35+vec3(1.1,1.02,.86),D);
 vec2 cu=vec2(u.x*1.5-t*.008,u.y*6.);float w=fbm(cu*1.2+t*.004),dn=fbm(cu*1.7+w*1.5),dl=fbm((cu+vec2(-.1*clamp(sd.x*4.,-1.,1.),-.16))*1.7+w*1.5);float co=S(.46,.76,dn)*S(.03,.14,u.y)*cl,lit=clamp((dn-dl)*3.6+.45,0.,1.);
 vec3 hi=mix(vec3(1.),ho*1.1,.35)*mix(1.,.45,moon)+sun*glow*.45*exp(-d*3.);return mix(c,mix(mix(mid,zen,.35)*.95,hi,lit),co*.85);}

// one crest near x: height (falls below 0 past its foot), distance from its top, its own random value.
// j runs 0..5: odd crests first, then even ones, so overlaps always stack the same way
vec4 crest(float x,float w,float o,int j){int q=j<3?j:j-3;float id=floor(x/w)+float(q)-1.,odd=mod(id,2.);float a=h1(vec2(id,o)),b=h1(vec2(id+3.,o+5.));float dx=x-(id+.5+(b-.5)*.6)*w;return vec4((.5+.5*a)*(1.-abs(dx)/(w*1.2)),dx,a,(j<3?odd:1.-odd));}
