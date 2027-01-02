#include <metal_stdlib>
using namespace metal;
struct Seed { float x,y,z,theta,az,lum,sz,shell,outer,shade,pad0,pad1; };
struct Frame { float4 motion; float4 size; float4 levels[20]; };
struct Dot { float4 position [[position]]; float width [[point_size]]; float3 energy; float blur; };
inline float sat(float v){return saturate(v);}
inline float sq(float x){return x*x;}
inline float4 readLevel(constant Frame& u,int index){return u.levels[clamp(index,0,19)];}
vertex Dot voiceParticle(uint id [[vertex_id]],constant Frame& u [[buffer(0)]],device const Seed *cloud [[buffer(1)]]){
 const Seed q=cloud[id];
 const float pi=3.14159265359f,tau=2*pi;
 float t=u.motion.x,listen=u.motion.y,thinking=u.motion.z,speaking=u.motion.w;
 float4 e=u.levels[0];
 float spoken=sat(e.x*.91f),s=min(u.size.x,u.size.y)/1080.f;
 float incoming=spoken*listen;
 float amp=spoken*speaking, low=sat(e.y)*speaking, high=sat(e.w)*speaking;
 float angle=.18f+.37f*sin(tau*t/13.7f);
 float c=cos(angle),sn=sin(angle),tilt=cos(.16f),ti=sin(.16f);
 float base=230*s*(1+amp*.105f+.013f*sin(tau*3*t/13.7f)-.027f*listen-.054f*incoming-.064f*thinking);


   // Two coherent travelling wavefronts: a radiating spherical impulse and a surface wave.
   float v=q.theta/pi;

   int delay=round((1-v)*8);
   float4 localSample=readLevel(u,delay), trail=readLevel(u,delay+3);
   float l=sat(localSample.x)*speaking, crest=sat((localSample.x-trail.x)*1.5f)*speaking;
   float radialAge=q.shade;
   float4 radial=readLevel(u,int(radialAge*14));
   float4 radialBefore=readLevel(u,int(radialAge*14)+4);
   float impulse=sat((radial.x-radialBefore.x)*1.75f)*speaking;
   float radialEnergy=sat(radial.x)*speaking;
   float surface=.027f*sin(q.theta*4+q.az*3-tau*2*t/13.7f)+.016f*sin(q.az*5-tau*t/13.7f);
   float wave=l*(.036f*sin(q.theta*7-q.az*1.6f-t*4.8f)) + crest*.047f;
   float compression=.035f*amp*sin(q.az*2+q.theta*2-t*1.8f);
   float detail=high*.008f*sin(q.theta*19+q.az*7-t*13.8f);
   float r=q.shell+surface+wave+compression+detail;
   if(q.outer>.5f){
      float expansion=radialEnergy*(.038f+.09f*radialAge)+impulse*.044f;
      r=q.shell+surface+wave*.5f+expansion+compression*.45f;
   } else {
      r+=.025f*low*(1.f-q.shell);
   }
   // Listening: local, inward travelling wave. The same points remain visible.
   float inwardDelay=(1-q.shell)*16.f;
   float inA=sat(readLevel(u,int(inwardDelay)).x)*listen;
   float inCrest=sat((readLevel(u,int(inwardDelay)).x-readLevel(u,int(inwardDelay)+3).x)*1.6f)*listen;
   r+=listen*.25f*(.96f-q.shell)*(1-.20f*incoming);
   r-=inA*(.025f+.028f*q.shell)*(q.outer>.5f?1.1f:1.f);
   r+=inCrest*.016f*cos(q.theta*5+q.az*1.5f);
   // Thinking: two gently sweeping luminous paths through the sphere.
   float a1=t*1.45f, a2=t*1.08f+1.5f;
   float dot1=q.x*.42f*cos(a1)+q.y*.9075f+q.z*.42f*sin(a1);
   float dot2=q.x*.85f*cos(a2)+q.y*.5268f+q.z*.85f*sin(a2);
   float band1=exp(-.5f*sq(dot1/.105f));
   float band2=exp(-.5f*sq(dot2/.086f));
   float path=sat(band1+.65f*band2);
   r+=thinking*(.017f*path+.017f*sin(q.theta*3+q.az*2-t*1.36f));
   float twist=thinking*.13f*sin(q.theta*3.4f+t*1.33f);
   float x=(q.x*cos(twist)+q.z*sin(twist))*r;
   float z=(-q.x*sin(twist)+q.z*cos(twist))*r,y=q.y*r;
   float a=x*c+z*sn,b=z*c-x*sn,y1=y*tilt-b*ti,z1=y*ti+b*tilt;
   float perspective=1.f/(1-z1*.13f),depth=sat((z1+1.2f)/2.4f);

   float brightness=(.29f+.71f*depth)*(.42f+.58f*q.lum)*(.84f+.19f*amp+.27f*crest);
   if(q.outer>.5f) brightness*=.65f+radialEnergy*.24f+impulse*.25f;
   float rim=pow(sat((q.shell-.68f)/.34f),1.4f);
   brightness*=1+listen*(.38f*rim-.20f*(1-rim))+inCrest*.32f+inA*.19f*rim;
   brightness*=mix(1.f,.56f+1.70f*path,thinking);
   float sig=s*q.sz*perspective*(.65f+.45f*depth+.10f*high);

 float rcol=.35f+.23f*depth+.05f*high+.04f*crest+.085f*path*thinking-.026f*listen;
 float gcol=.54f+.25f*depth+.045f*high+.04f*crest+.18f*listen+.075f*path*thinking;
 float sigma=max(sig,.49f);
 Dot o;
 o.position=float4(float2(a,-y1)*2.f*base*perspective/u.size.xy,0,1);
 o.energy=float3(rcol,gcol,1)*brightness*sq(sig/sigma);
 o.width=ceil(6.8f*sigma);
 o.blur=-.5f*sq(o.width/sigma);
 return o;
}
fragment half4 voiceLight(Dot p [[stage_in]],float2 uv [[point_coord]]){
 float2 v=uv-.5f;
 return half4(half3(p.energy*exp(dot(v,v)*p.blur)),0.0h);
}
vertex float4 voiceTriangle(uint id [[vertex_id]]){
 return float4(id==1?3.f:-1.f,id==2?3.f:-1.f,0,1);
}
fragment half4 voiceFinish(float4 pos [[position]],texture2d<float, access::read> light [[texture(0)]],constant Frame& u [[buffer(0)]]){
 float3 energy=light.read(uint2(pos.xy)).rgb;
 float amp=sat(u.levels[0].x*.91f)*u.motion.w;
 float2 v=(pos.xy-u.size.xy*.5f)/(min(u.size.x,u.size.y)*.213f);
 float r2=dot(v,v);
 float halo=.015f*exp(-r2*1.8f)*max(0.f,1-r2/1.8f)*(.7f+.30f*amp);
 float3 rgb=saturate(1.f-exp(-energy*float3(1.37f,1.52f,1.88f))+halo*float3(.23f,.58f,1.f));
 return half4(half3(rgb),half(max(rgb.r,max(rgb.g,rgb.b))));
}
