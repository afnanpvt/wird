void main(){vec2 fc=FlutterFragCoord().xy;fc.y=res.y-fc.y;vec2 u=(fc-.5*res)/res.y;float a=k<1.?S(0.,1.,clamp(k*1.7-.7*(.5+.4*u.x+.35*(fbm(u*2.4)-.5)),0.,1.)):1.;
 vec2 v=(u-vec2(.1,0.))*(1.-.07*p)+vec2(.1,0.);vec3 c=max(SCENE(v,p),0.);
 c=max(mix(vec3(dot(c,vec3(.3,.59,.11))),c,1.14),0.);c*=1.-.5*S(.1,-1.1,u.x)*S(.25,-.35,u.y);
 c=(c*(2.51*c+.03))/(c*(2.43*c+.59)+.14)*1.12;c=pow(clamp(c,0.,1.),vec3(1./2.2));c+=(h1(fc+fract(t))-.5)/190.;fragColor=vec4(c*a,a);}
