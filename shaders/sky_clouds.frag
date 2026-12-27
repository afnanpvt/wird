#version 460 core
#include "sky_common.glsl"
#define SCENE clouds
float puff(vec2 q){float a=.5,s=0.;for(int i=0;i<5;i++){s+=a*abs(ns(q)*2.-1.);q=mat2(1.62,1.18,-1.18,1.62)*q+5.1;a*=.5;}return s;}
vec3 clouds(vec2 u,float p){ // first light above the clouds
 vec3 sun=mix(C(255.,176.,120.),C(255.,214.,160.),p);vec2 sp=vec2(.18,mix(.06,.20,p));
 vec3 hor=mix(C(255.,178.,146.),C(255.,216.,176.),p);vec3 c=air(u,mix(C(66.,84.,160.),C(74.,116.,190.),p),mix(C(196.,144.,186.),C(190.,170.,210.),p),hor,sp,sun,1.,.034,.35,0.,0.);
 float h=-.01+.17*ridge(u.x*.8+3.1,2.2,5.6)*S(-.02,-.42,u.x)+.05*S(.3,.9,u.x)*ridge(u.x,3.,9.);float d=u.y-h;float g=ridge(u.x*1.4+u.y*.8,6.,3.);vec3 k=mix(C(126.,104.,150.),C(120.,124.,164.),p);k=mix(k,k*1.5+sun*.1,S(.45,.72,g));c=mix(c,mix(k,hor,S(.10,-.02,u.y)*.75),cv(d));
 for(int i=0;i<7;i++){float I=float(i),f=I/6.,w=mix(.22,1.1,f*f),x=u.x+I*2.31+t*mix(.0012,.008,f)+p*.05*f;
  float b=puff(vec2(x*1.15/w,I*3.7+t*.006));float base=mix(.0,-.52,f*.6+f*f*.4),am=mix(.05,.26,f);float H=base+am*(b-.28)*1.5;float dd=u.y-H,q=max(-dd,0.)/am;
  float n=puff(vec2(x*2.6/w,(u.y-base)*3.6/w+I)),n2=puff(vec2(x*2.6/w-.10*clamp((sp.x-u.x)*3.,-1.,1.),(u.y-base)*3.6/w+.16+I));
  float li=clamp(.92-q*.85+(n-n2)*2.6,0.,1.);vec3 sh=mix(mix(C(178.,120.,158.),C(170.,146.,190.),p),mix(C(70.,62.,124.),C(84.,92.,156.),p),f),hi=mix(mix(C(250.,186.,160.),C(252.,216.,190.),p),mix(C(206.,150.,168.),C(226.,190.,196.),p),f);
  vec3 l=mix(sh,hi,li);l+=sun*.35*exp(-q*7.)*exp(-abs(u.x-sp.x)*2.);l=mix(l,hor,(1.-f)*(1.-f)*.6);c=mix(c,l,S(.012+.03*f,-.012-.02*f,dd+.02*f*(n-.4)));}
 return c;}
#include "sky_main.glsl"
