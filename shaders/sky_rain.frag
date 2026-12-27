#version 460 core
#include "sky_common.glsl"
#define SCENE rain
vec3 rain(vec2 u,float p){ // soft rain on a green valley
 float H=-.13;vec3 hor=mix(C(188.,204.,204.),C(226.,216.,192.),p);vec2 v=vec2(u.x,u.y-H);float y=max(-v.y,0.),z=.05/(y+.012);float wt=step(v.y,0.);
 float rp=fbm(vec2(u.x*z*4.,z*22.+t*.3))-.5,rg=0.;
 // rings where the drops land
 for(int i=0;i<3;i++){vec2 g=vec2(u.x*z*(2.2+float(i)*.7)*3.,z*7.*(1.+float(i)*.3))+float(i)*7.3,id=floor(g);float h=h1(id+float(i)*13.),a=fract(t*.45+h*9.);float cy=floor(t*.45+h*9.);vec2 o=vec2(h1(id+cy),h1(id+cy+31.))*.4+.3;float r=length((fract(g)-o)*vec2(1.,1.));rg+=S(.05,.0,abs(r-a*.3))*(1.-a)*(1.-a)*step(.35,h);}
 rg*=wt*S(.02,.10,y);
 vec2 q=mix(v,vec2(u.x+rp*.05*S(0.,.2,y),y*.94+rp*.09*S(0.,.3,y)+rg*.02),wt);
 vec3 c=mix(hor,mix(C(108.,134.,150.),C(126.,156.,170.),p),S(.0,.6,q.y));float cl=fbm(vec2(q.x*1.4-t*.01,q.y*4.+t*.004));c*=.86+.34*S(.3,.75,cl);c+=C(255.,228.,176.)*.22*p*exp(-length((q-vec2(.2,.32))*vec2(1.,1.5))*3.);
 for(int i=0;i<6;i++){float I=float(i),f=I/5.,x=q.x+I*2.7+p*.02*f;float valley=.30+.70*S(.02,.85,abs(u.x-.06+.10*sin(I*2.1)));float h=mix(.34,.035,pow(f,.8))*valley*(.45+.95*fbm(vec2(x*mix(1.3,2.6,f),I*3.+2.)));
  float tx=fbm(vec2(x*18.,q.y*34.+I*3.));float d=q.y-h-.006*f*tx;if(i>2)d=min(d,firs(vec2(x,q.y-h+.006),mix(34.,17.,(f-.6)/.4),mix(.02,.085,(f-.6)/.4)*S(.0,.55,abs(u.x-.04)),I*2.));
  vec3 l=mix(mix(C(158.,184.,180.),C(172.,196.,182.),p),mix(C(30.,66.,58.),C(48.,84.,62.),p),pow(f,.85));l*=.86+.34*tx*f;float m=S(.6,.0,q.y/max(h,.05))*(.35+.9*fbm(vec2(u.x*2.4-t*.016+I*4.,q.y*9.+I)));l=mix(l,hor*.96,clamp(m,0.,1.)*mix(.9,.35,f));c=mix(c,l,cv(d));}
 vec3 w=mix(c*vec3(.80,.88,.88),mix(C(74.,108.,108.),C(82.,120.,112.),p),S(.0,.5,y)*.55);w=mix(w,hor,exp(-y*260.)*.3);w+=hor*rg*.38;c=mix(c,w,wt);
 for(int i=0;i<3;i++){float I=float(i),s=mix(70.,26.,I/2.);vec2 g=vec2((u.x+u.y*.06)*s,u.y*mix(5.,2.2,I/2.)+t*mix(3.4,4.6,I/2.)+h1(vec2(floor((u.x+u.y*.06)*s),I))*9.);float h=h1(floor(g)+I*17.);float x=abs(fract(g.x)-.5)/s;c+=hor*S(px*mix(1.,1.7,I/2.),0.,x)*S(.0,.5,fract(g.y))*S(1.,.55,fract(g.y))*step(.62,h)*mix(.07,.13,I/2.);}
 return c;}
#include "sky_main.glsl"
