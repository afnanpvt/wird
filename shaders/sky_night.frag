#version 460 core
#include "sky_common.glsl"
#define SCENE night
vec3 night(vec2 u,float p){ // a full moon over quiet water
 float H=-.08;vec3 sun=C(214.,224.,255.);vec2 sp=vec2(.12,mix(.13,.33,p));vec2 v=vec2(u.x,u.y-H);
 vec3 hor=mix(C(92.,104.,164.),C(74.,108.,170.),p);vec3 c=air(v,C(8.,16.,50.),C(26.,48.,108.),hor,sp-vec2(0.,H),sun,.34,.042,.6,1.,1.);
 for(int i=0;i<3;i++){float I=float(i),f=I/2.;float s=i==1?S(.05,1.0,u.x):S(-.02-.1*f,-1.05,u.x);float h=-.004+mix(.14,.11,f)*ridge(u.x*.9+I*3.3,1.9,6.+I*2.)*s*mix(1.,.75,f);vec3 l=mix(mix(C(52.,68.,122.),C(16.,26.,62.),f),hor*.7,S(.05,.0,v.y)*.5);c=mix(c,l,cv(v.y-h)*step(0.,v.y));}
 if(v.y<0.){float y=-v.y,z=.055/(.006+y);vec2 w=vec2(u.x*z,z);float sw=fbm(vec2(w.x*1.8,w.y*4.+t*.22)),fi=fbm(vec2(w.x*6.+t*.08,w.y*15.-t*.35));
  c=mix(C(44.,70.,130.),C(8.,18.,52.),S(.0,.42,y+(sw-.5)*.08));c+=C(120.,150.,220.)*S(.5,.8,fi)*.16;c=mix(c,hor,exp(-y*46.)*.55);
  float gx=(u.x-sp.x+(sw-.5)*.05)/(.030+.20*y);float gl=S(.60-.14*exp(-gx*gx),.72,ns(vec2(u.x*95.,y*520./(1.+y*1.6)+t*1.1))*.6+.4*fi);c+=sun*(gl*1.15*exp(-gx*gx)+.16*exp(-gx*gx*.35)*exp(-y*2.));
  // a small boat at rest, one lamp lit
  vec2 b=(u-vec2(-.13+.02*p,H-.075+.0014*sin(t*.7)))/1.5;b=mat2(1.,.02*sin(t*.5),-.02*sin(t*.5),1.)*b;float hu=max(-b.y-.008+7.*b.x*b.x,b.y-.006-3.6*b.x*b.x);float ma=max(abs(b.x+.004)-.0009,max(-b.y,b.y-.062));vec2 L=b-vec2(-.004,.040);
  c=mix(c,C(6.,12.,34.),.6*S(.045,.0,abs(b.x+.004*sin(u.y*380.+t*1.6)))*S(-.05,-.002,b.y)*step(b.y,.002));c+=vec3(1.,.55,.2)*.5*exp(-abs(b.x+.004)*70.)*S(-.12,.0,b.y)*step(b.y,-.002)*(.4+.6*S(.4,.7,ns(vec2(u.x*50.,u.y*260.+t*1.2))));
  c=mix(c,C(9.,14.,36.),cv(min(hu,ma)*1.5));}
 vec2 L=(u-vec2(-.13+.02*p,H-.075))/1.5-vec2(-.004,.040);c+=vec3(1.,.58,.22)*(.9*exp(-length(L)*230.)+.16*exp(-length(L)*34.));
 return c;}
#include "sky_main.glsl"
