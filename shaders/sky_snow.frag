#version 460 core
#include "sky_common.glsl"
#define SCENE snow
vec3 snow(vec2 u,float p){ // moonlight on snow
 vec3 sun=C(206.,218.,255.);vec2 sp=vec2(.5,mix(.12,.34,S(0.,1.,p)));vec3 hor=mix(C(110.,104.,160.),C(98.,128.,190.),p);vec3 c=air(u,C(12.,24.,66.),C(34.,62.,128.),hor,sp,sun,.28,.036,.55,1.,1.);
 for(int i=0;i<3;i++){float I=float(i),f=I/2.,w=mix(.60,.36,f),x=u.x+p*.02*f+I*2.71+.28;float n1=fbm(vec2(x*9.,u.y*13.+I*4.)),n2=fbm(vec2(x*30.+u.y*22.,u.y*26.)),wx=x+.03*(fbm(vec2(x*7.,I))-.5),am=mix(.42,.17,f),base=mix(-.07,-.20,f),ed=.045*(1.-.4*f)*(ridge(x,7.,I+2.)-.55);
  for(int j=0;j<6;j++){vec4 k=crest(wx,w,I*7.+4.,j);float d=u.y-base-am*k.x-ed,dp=max(-d,0.);
   // a broken ridge line runs down from each summit; faces turned to the moon are lit
   float lit=S(-.012,.03,k.y+(n1-.5)*(.05+dp*.9)+(n2-.5)*.05);float run=fbm(vec2((abs(k.y)-dp*.62)*34.+k.z*30.,dp*7.));lit=clamp(lit*(.70+.5*S(.35,.65,run))+(1.-lit)*.26*S(.52,.72,run),0.,1.);
   vec3 l=mix(C(46.,70.,136.),C(206.,220.,248.),lit*(.62+.38*p));float rock=S(.54,.63,n2*.6+n1*.4+dp*.16);l=mix(l,mix(C(26.,38.,82.),C(76.,92.,146.),lit),rock*.7);l=mix(l,hor*.8,(1.-f)*.26+S(.04,.30,dp)*.5);c=mix(c,l,cv(d)*k.w);}}
 float h=-.2+.05*fbm(vec2(u.x*1.6+2.,5.));vec3 fi=mix(C(34.,52.,100.),C(20.,34.,74.),.5);float d=min(u.y-h,firs(vec2(u.x,u.y-h+.01),34.,.055,4.));c=mix(c,fi*1.5,cv(d));
 h=-.29+.05*fbm(vec2(u.x*1.3+7.,8.));d=u.y-h;vec3 g=mix(C(120.,142.,200.),C(66.,88.,150.),S(0.,.16,h-u.y))*(.86+.25*fbm(vec2(u.x*5.,u.y*22.)));c=mix(c,g,cv(d));
 // one small mosque with its lamps lit
 vec2 m=(u-vec2(-.06,-.262))/1.25;float mq=mosque(m);c=mix(c,C(20.,28.,64.),cv(mq*1.25));float win=1.;for(int i=0;i<5;i++)win=min(win,box(m,vec2(-.024+float(i)*.012,.010),vec2(.0019,.0052)));c=mix(c,vec3(1.5,.95,.42),cv(win*1.25));c+=vec3(1.,.55,.2)*.16*exp(-length((m-vec2(0.,.0))*vec2(1.,2.))*32.);
 h=-.455+.05*fbm(vec2(u.x*1.1+1.,2.));d=min(u.y-h,firs(vec2(u.x,u.y-h+.02),11.,.002+.17*S(.25,1.1,abs(u.x+.02)),11.));c=mix(c,C(8.,15.,40.),cv(d));return c;}
#include "sky_main.glsl"
