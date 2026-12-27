#version 460 core
#include "sky_common.glsl"
#define SCENE peaks
vec3 peaks(vec2 u,float p){ // sunrise in the hills
 float e=S(0.,1.,p);vec2 sp=vec2(.42,mix(-.1,.17,e));vec3 sun=C(255.,170.,92.);float up=S(-.1,.1,sp.y);
 vec3 hor=mix(C(236.,160.,150.),C(255.,214.,164.),e);vec3 c=air(u,mix(C(56.,72.,140.),C(84.,156.,220.),e),mix(C(150.,132.,182.),C(180.,206.,226.),e),hor,sp,sun,mix(.4,1.,up),.032,1.,(1.-S(0.,.4,p))*.5,0.);
 vec3 far=mix(C(150.,128.,172.),C(196.,182.,196.),e),nr=mix(C(26.,30.,60.),C(26.,56.,70.),e);
 for(int i=0;i<6;i++){float f=float(i)/5.,x=u.x*(1.-.03*f)+p*.05*f+float(i)*2.3,am=mix(.13,.07,f);float hb=mix(.0,-.42,f*f*.62+f*.38)+am*(i<3?ridge(x,2.1+f*2.,float(i)*7.3+2.):.55+(fbm(vec2(x*1.9+float(i)*5.,float(i)))-.3));float sm=hb,mq=1.;if(i>3)hb+=.009*ns(vec2(x*120.,2.))*ns(vec2(x*31.,5.))*f*1.5;
  float d=u.y-hb;if(i==3){float X=-.02*.6+p*.03+6.9;float hh=mix(.0,-.42,.2232+.228)+.0916*(.55+(fbm(vec2(X*1.9+15.,3.))-.3));mq=mosque((u-vec2(-.02,hh-.006))/1.35)*1.35;d=min(d,mq);}
  float dep=clamp((sm-u.y)/.12,0.,1.);vec3 l=mix(far,nr,pow(f,.8));l+=sun*exp(-max(sm-u.y,0.)*60.)*exp(-abs(u.x-sp.x)*2.2)*up*.24*(1.2-f);l=mix(l,mix(hor,far,.35),dep*(1.-S(.4,1.,f)*.95)*(.6+.35*fbm(vec2(u.x*3.+t*.012+float(i),u.y*9.)))*.8);if(i==3)l=mix(l,nr,.7*cv(mq));if(i==5)l*=mix(1.,.6,dep);c=mix(c,l,cv(d));}
 return c;}
#include "sky_main.glsl"
