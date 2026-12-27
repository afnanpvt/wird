#version 460 core
#include "sky_common.glsl"
#define SCENE lake
vec3 lakeHor(float p){return mix(C(255.,212.,150.),C(255.,158.,92.),p);}
vec3 lakeTop(vec2 u,float p,vec2 sp,vec3 sun){
 vec3 hor=lakeHor(p);
 vec3 c=air(u,mix(C(70.,112.,184.),C(58.,58.,124.),p),mix(C(214.,172.,186.),C(206.,104.,128.),p),hor,sp,sun,.95,.032,1.,0.,0.);
 float h=.02+.24*ridge(u.x*.9+p*.01,1.5,8.4)*(.55+.45*S(.9,-.2,abs(u.x+.35)));float d=u.y-h;if(d<px){float g=ridge(u.x+u.y*.5,5.,3.);vec3 l=mix(C(126.,102.,150.),C(98.,62.,112.),p);l=mix(l,l*1.5+sun*.12,S(.45,.75,g)*S(.1,0.,-d));l=mix(l,hor*.9,S(.16,0.,u.y)*.6);c=mix(c,l,cv(d));}
 h=.012+.085*fbm(vec2(u.x*2.2+4.,3.));d=u.y-h;vec3 m=mix(C(92.,82.,122.),C(66.,44.,86.),p);d=min(d,firs(vec2(u.x,u.y-h+.012),46.,.034,2.));c=mix(c,mix(m,hor*.7,S(.06,.0,u.y)*.45),cv(d));
 float w=S(.05,.95,abs(u.x-.1));h=.002+.012*w;d=min(u.y-h,firs(vec2(u.x,u.y-h+.006),19.,.05+.12*w,7.));c=mix(c,mix(C(34.,42.,66.),C(26.,22.,48.),p),cv(d)*S(.04,.2,abs(u.x-.1)+.1*ns(vec2(u.x*9.,1.))));return c;}
vec3 lake(vec2 u,float p){ // sunset, mirrored
 vec3 hor=lakeHor(p);float H=-.10;vec3 sun=C(255.,150.,80.);vec2 sp=vec2(.17,mix(.2,.052,p));vec2 v=vec2(u.x,u.y-H);float y=max(-v.y,0.),z=.05/(y+.012);float r=(fbm(vec2(u.x*z*5.,z*26.+t*.25))-.5);vec2 q=vec2(u.x+r*.035*S(0.,.2,y),y*.92+r*.09*S(0.,.3,y));q.y=max(q.y,.001);float wt=step(v.y,0.);vec3 top=lakeTop(mix(v,q,wt),p,sp,sun),c=top;c=mix(c*vec3(.80,.82,.9),mix(C(40.,58.,104.),C(34.,26.,66.),p),S(.0,.55,y)*.6);c=mix(c,hor,exp(-y*150.)*.5);
 float gl=S(.62,.74,ns(vec2(u.x*42.,y*420./(1.+y*6.)+t*1.2)));float gx=(u.x-sp.x)/(.035+y*.22);c+=sun*gl*exp(-gx*gx)*.8;return mix(top,c,wt);}
#include "sky_main.glsl"
