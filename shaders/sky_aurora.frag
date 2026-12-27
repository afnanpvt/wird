#version 460 core
#include "sky_common.glsl"
#define SCENE aurora
vec3 lights(vec2 u,float p){vec3 s=vec3(0.);for(int i=0;i<4;i++){float I=float(i),x=u.x*1.1+I*1.7+p*.15;float w=fbm(vec2(x*.95+t*.016,I*3.3+t*.011)),y0=.0+.075*I+.42*(w-.5);float dy=u.y-y0;float r=.35+.65*ns(vec2(x*16.+w*34.,t*.10+I*5.))*(.6+.8*ns(vec2(x*52.+w*70.,t*.16+I)));float br=S(.22,.72,ns(vec2(x*1.3-t*.02,I*7.+t*.03)));
  float a=S(-.02,.035,dy)*exp(-max(dy,0.)*mix(11.,6.,r))*r*br;s+=a*mix(C(96.,255.,176.),mix(C(80.,190.,220.),C(176.,100.,232.),S(.10,.32,dy)),S(.02,.18,dy));}return s;}
vec3 top(vec2 u,float p){
 vec3 hor=C(44.,86.,122.);vec3 c=air(u,C(6.,12.,38.),C(14.,34.,74.),hor,vec2(3.,.5),vec3(0.),0.,.001,.0,.6,1.);vec3 a=lights(u,p);c+=a*.62;
 float h=.015+.23*ridge(u.x*.85+1.3,1.8,3.1)*(.42+.58*S(.0,.8,abs(u.x-.02)));float d=u.y-h;if(d<px){float g=ridge(u.x*1.2+u.y*.7,6.,4.);vec3 l=mix(C(24.,42.,78.),C(120.,160.,186.),S(.42,.75,g)*S(.0,.13,u.y)*.8);l=mix(l,l*vec3(.7,1.25,1.05)+C(40.,110.,90.)*.25,.5);l=mix(l,hor*.9,S(.09,.0,u.y)*.55);c=mix(c,l,cv(d));}
 h=.004+.03*fbm(vec2(u.x*2.4+3.,2.));d=min(u.y-h,firs(vec2(u.x,u.y-h+.008),24.,.022+.10*S(.12,.95,abs(u.x)),5.));return mix(c,C(8.,18.,36.),cv(d));}
vec3 aurora(vec2 u,float p){ // northern lights over still water
 float H=-.15;vec2 v=vec2(u.x,u.y-H);float y=max(-v.y,0.),z=.05/(y+.012);float r=fbm(vec2(u.x*z*4.,z*22.+t*.18))-.5;vec2 q=vec2(u.x+r*.05*S(0.,.2,y),max(y*.95+r*.10*S(0.,.3,y),.001));float wt=step(v.y,0.);vec3 a=top(mix(v,q,wt),p);
 vec3 c=mix(a*vec3(.72,.82,.86),C(6.,16.,38.),S(.0,.6,y)*.5);c+=C(90.,150.,170.)*exp(-y*300.)*.25;return mix(a,c,wt);}
#include "sky_main.glsl"
