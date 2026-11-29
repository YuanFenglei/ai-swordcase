#include "res://full_game/sticker.gdshaderinc"
uniform float coverage = 0.0;
uniform float display_coverage = -1.0;
uniform float wet_from = 0.0;
uniform float wet_amount = 0.0;
uniform bool body_low_fx = false;
uniform sampler2D dye_rank_map : filter_linear, repeat_disable;
uniform bool use_dye_rank = false;
uniform sampler2D bands : source_color, filter_nearest;
uniform float flash = 0.0;
uniform bool color_assist = true;
vec4 painted_body_pixel(vec2 uv) {
	vec4 pixel = sticker_pixel(uv);
    if(use_local_dye) { return pixel*sprite_tint; }
	vec4 source = animated_pixel(uv);
	float original_alpha = source.a;
	vec2 local = fract(uv*atlas)-vec2(0.5,0.48);
	// The address depends only on position, never on current total coverage.
	// Each successful damage appends a colour interval to previously grey area.
	// A fixed field keeps all previous colour bands in place as the front grows.
	float angle=atan(local.y,local.x);
	float lobes=sin(angle*7.0+0.8)*0.085+sin(angle*11.0-0.4)*0.035;
	float grain=sin(local.x*43.0+sin(local.y*23.0))*0.025;
	float area=clamp(dot(local,local)/0.49*(1.0+lobes+grain),0.0,0.9999);
	if(use_dye_rank){
		vec2 frame=floor(uv*atlas+vec2(0.00001));
		float row=(frame.y*atlas.x+frame.x+0.5)/(atlas.x*atlas.y);
		area=clamp(texture(dye_rank_map,vec2(area,row)).r,0.0,0.9999);
	}
	vec4 band=texture(bands,vec2(area,0.5));
	vec3 ink=band.rgb;
	int selected=int(round(band.a*5.0));
	if(color_assist){
		float pattern=sin((local.x+local.y*float(selected%3))*float(32+selected*8));
		ink*=0.88+0.12*step(0.0,pattern);
	}
	float visible=display_coverage<0.0 ? coverage : display_coverage;
	float edge_width=max(fwidth(area)*1.2,0.008);
	float mask=1.0-smoothstep(visible-edge_width,visible+edge_width,area);
	if(visible<=0.00001) mask=0.0;
	if(visible>=0.999) mask=1.0;
	// Source linework, dark eyes and transparent sticker edges remain untouched.
	float paintable=step(0.3,original_alpha)*step(0.07,dot(source.rgb,vec3(0.333333)))*smoothstep(0.10,0.28,dot(pixel.rgb,vec3(0.333)));
	mask*=paintable;
	if(!body_low_fx){
		float bristle=sin(local.x*69.0+sin(local.y*29.0)*1.4);
		ink*=0.95+0.05*smoothstep(-0.4,0.7,bristle);
	}
	vec3 result=mix(pixel.rgb,mix(pixel.rgb*ink*1.4,ink,0.65),mask);
	float wet_edge=(1.0-smoothstep(edge_width,edge_width+0.035,abs(area-visible)))*step(wet_from,area);
	result=mix(result,mix(ink,vec3(1.0),0.42),wet_edge*wet_amount*mask*0.65);
	result=mix(result,vec3(1.0,0.35,0.30),flash*paintable);
	return vec4(result,pixel.a)*sprite_tint;
}
