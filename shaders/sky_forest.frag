#version 460 core
#include "sky_common.glsl"
#define SCENE forest
vec3 forest(vec2 u,float p){ // morning mist between the pines
 vec3 sun=C(255.,222.,160.);vec2 sp=vec2(.2,mix(.2,.36,p));float d0=length(u-sp);
 vec3 hor=mix(C(214.,206.,186.),C(240.,214.,168.),p);vec3 c=mix(hor,mix(C(84.,134.,150.),C(104.,160.,178.),p),S(-.05,.6,u.y));c+=sun*(.40*exp(-d0*7.)+.10*exp(-d0*2.));c=mix(c,vec3(1.15,1.06,.9),S(.03+px,.03-px,d0)*.8);
 float an=atan(u.x-sp.x,sp.y-u.y);float ray=S(.42,.8,ns(vec2(an*7.+3.,t*.04))*.7+.3*ns(vec2(an*19.,t*.06+4.)))*S(1.1,.1,d0);
 for(int i=0;i<6;i++){float I=float(i),f=I/5.,x=u.x+p*.03*f+I*3.17;float h=mix(.05,-.40,f)+mix(.14,.05,f)*(fbm(vec2(x*1.7,I*4.+1.))-.5)*1.6;
  float side=mix(1.,.16+.84*S(.08,.75,abs(u.x+.03)),S(.55,1.,f));float tr=firs(vec2(x+.004*f*sin(t*.5+x*3.),u.y-h+.012),mix(30.,4.2,pow(f,.7)),mix(.075,.62,f*f)*side,I*3.+1.);float d=min(u.y-h,tr);
  vec3 l=mix(C(134.,168.,164.),C(16.,42.,40.),pow(f,.7));l+=sun*.10*(1.-f)*exp(-d0*3.);
  float dp=h+mix(.05,.16,f)-u.y;float m=S(-.10,.16,dp)*(.45+.8*fbm(vec2(u.x*2.6-t*.014*(1.+f)+I*5.,u.y*7.+I)));l=mix(l,mix(hor*.95,C(96.,136.,130.),f*f),clamp(m,0.,1.)*mix(.9,.40,f));c=mix(c,l,cv(d));
  if(i<4)c+=sun*ray*.05;}
 return c;}
#include "sky_main.glsl"
