#version 460 core
#include "sky_common.glsl"
#define SCENE sand
vec3 sand(vec2 u,float p){ // the desert as the afternoon turns gold
 vec3 sun=mix(C(255.,226.,170.),C(255.,172.,96.),p);vec2 sp=vec2(-.5,mix(.4,.15,p));
 vec3 hor=mix(C(246.,228.,196.),C(255.,204.,134.),p);vec3 c=air(u,mix(C(72.,140.,196.),C(92.,118.,176.),p),mix(C(166.,204.,214.),C(232.,182.,150.),p),hor,sp,sun,.8,.030,.55,0.,0.);
 for(int i=0;i<5;i++){float I=float(i),f=I/4.,w=mix(.36,1.15,f*f),x=u.x+p*.05*f+I*1.37+.2;x+=.05*w*sin(x*5./w+I);float am=mix(.06,.31,f),base=mix(-.03,-.56,f*f*.4+f*.6);
  vec3 L=mix(C(246.,206.,150.),C(250.,170.,102.),p),D=mix(C(192.,130.,92.),C(132.,70.,70.),p);float gr=fbm(vec2(x*5.,u.y*20.)),rip=sin(-u.y*(230.-120.*f)+gr*11.+x*mix(26.,12.,f));
  float gd=u.y-base-.003*f*sin(x*9.+I),gp=max(-gd,0.);vec3 G=mix(L,L*vec3(.9,.82,.74),S(.1,1.2,gp/am))*(1.+.055*rip*S(.35,.95,f)*S(.0,.05,gp))+sun*.2*exp(-gp*70.);c=mix(c,mix(G,hor*.95,(1.-f)*(1.-f)*.72),cv(gd));
  for(int j=0;j<6;j++){vec4 k=crest(x,w,I*3.+2.,j);float e=(k.x-.12)/.88,hh=e>0.?pow(e,1.4):e*4.;float d=u.y-base-am*hh-.003*f*sin(x*9.+I),dp=max(-d,0.),q=dp/am;
   // the crest line winds down the face: sun on one side, shade on the other
   float s=k.y-w*(.12*q+.10*q*q+.035*sin(q*7.+k.z*20.)*min(q*2.,1.)),sh=S(-.012*w-.10*w*q,.012*w+.10*w*q,s)*S(1.25,.2,q);
   vec3 l=mix(mix(L,L*vec3(.9,.82,.74),S(.1,1.2,q)),D,sh);l*=1.+.055*rip*S(.35,.95,f)*S(.0,.05,dp)*(1.-.6*sh);l+=sun*.2*exp(-dp*70.)*(1.-sh);l=mix(l,hor*.95,(1.-f)*(1.-f)*.72);c=mix(c,l,cv(d)*k.w);}}
 return c;}
#include "sky_main.glsl"
