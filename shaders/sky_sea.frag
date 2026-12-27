#version 460 core
#include "sky_common.glsl"
#define SCENE sea
vec3 sea(vec2 u,float p){ // late morning on the coast
 float H=.02;vec2 v=vec2(u.x,u.y-H);vec3 sun=C(255.,240.,205.);vec2 sp=vec2(.62,mix(.24,.40,p));
 vec3 hor=C(214.,236.,240.);vec3 c=air(v,mix(C(56.,138.,214.),C(34.,120.,206.),p),C(120.,190.,234.),hor,sp,sun,.75,.028,.95,0.,0.);
 float hl=.006+.105*ridge(u.x*1.0+p*.02,1.7,4.2)*S(-.12,-1.1,u.x);if(v.y<hl&&u.x<-.1){vec3 l=mix(C(118.,150.,170.),C(88.,128.,134.),S(0.,.1,hl-v.y));l=mix(l,C(196.,220.,226.),.35);c=mix(c,l,cv(v.y-hl)*S(-.1,-.16,u.x));}
 if(v.y<0.){float z=.055/(.006-v.y);vec2 w=vec2(u.x*z*1.0,z);float sw=fbm(vec2(w.x*2.2,w.y*5.+t*.35)),fi=fbm(vec2(w.x*7.+t*.12,w.y*17.-t*.5));float near=S(0.,-.5,v.y);
  vec3 dp=C(16.,92.,156.),mi=C(22.,142.,178.),sh=C(108.,214.,204.);c=mix(dp,mi,S(.0,-.17,v.y+(sw-.5)*.05));c=mix(c,sh,S(-.12,-.42,v.y+(sw-.5)*.09-.05*u.x));c*=.84+.36*sw;c=mix(c,C(190.,226.,238.),S(.52,.8,fi)*(.1+.28*exp(v.y*7.)));c=mix(c,hor*.9,exp(v.y*42.)*.45);
  float sx=(u.x-sp.x)/(.1+.55*near+.06);float gl=S(.62-.1*exp(-sx*sx),.70,ns(vec2(u.x*95.*(1.-near*.55),v.y*520.*(1.-near*.72)+t*1.6))*.6+.4*fi+.0);c+=sun*gl*exp(-sx*sx*1.4)*1.1;
  // shore: sand, wet sand and a slow wash of foam
  float be=-.40+.17*u.x+.035*sin(u.x*3.1+.6)+.018*(fbm(vec2(u.x*5.,1.))-.5),wa=be+.022*sin(t*.55+u.x*1.3)+.02*(fbm(vec2(u.x*9.,t*.08))-.5)+.02;vec3 sa=mix(C(246.,226.,186.),C(232.,202.,156.),fbm(u*vec2(16.,46.)))*(.97+.06*h1(floor(u*420.)));sa=mix(sa,C(186.,156.,120.),S(-.035,.0,u.y-be)*.6);
  float fo=S(.034,.0,abs(u.y-wa-.012)-.004+.02*fbm(vec2(u.x*26.,u.y*40.+t*.2)));c=mix(c,sa,cv(u.y-wa));c=mix(c,vec3(.97),fo*.92);float f2=wa+.075+.01*sin(u.x*7.+t*.3);c=mix(c,vec3(.95),S(.012,.0,abs(u.y-f2)+.016*fbm(vec2(u.x*22.+3.,u.y*30.)) -.004)*S(.35,.6,ns(vec2(u.x*4.-t*.05,2.)))*.8);}
 // a dhow crossing slowly
 vec2 b=(u-vec2(mix(.16,-.12,p),H-.022+.0015*sin(t*.9)))/1.25;float hu=max(max(abs(b.x+.004)-.042-.5*b.y,-b.y-.004+.25*b.x*b.x*8.),b.y-.008-.9*max(-b.x-.02,0.)*.35);float mast=max(abs(b.x-.003-.1*b.y)-.0011,max(-b.y,b.y-.085));vec2 q=b-vec2(-.036,.016);float bul=.012*sin(clamp((q.y)/.095,0.,1.)*3.14);float sa=max(max(-q.y+.05*q.x,q.x-.078+.66*q.y-bul),-(q.x-.52*q.y));
 vec3 sc=mix(C(255.,250.,238.),C(224.,206.,180.),S(.05,.0,q.x-.3*q.y));if(u.y<H-.02&&u.y>H-.10)c=mix(c,C(238.,238.,226.),.3*S(.035,.0,abs(b.x+.004+.006*sin(u.y*400.+t*2.)))*S(-.1,-.0,b.y+.03));c=mix(c,sc,cv(sa));c=mix(c,C(84.,54.,38.),cv(min(hu,mast)));return c;}
#include "sky_main.glsl"
