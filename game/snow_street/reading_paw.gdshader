shader_type spatial;
render_mode unshaded, fog_disabled;

// 近景只露爪头。侧面用同一圈暖褐描边，掌心留书页的暖反光。
instance uniform vec4 tint : source_color = vec4(1.);
void fragment(){
	vec3 n=normalize(NORMAL);
	float key=clamp(dot(n,normalize(vec3(-.43,.68,.61))),0.,1.);
	float bounce=pow(max(.0,-n.y),2.);
	vec3 fur=tint.rgb*(.74+.26*key);
	fur+=vec3(.047,.026,.014)*bounce;
	fur+=vec3(.026,.018,.011)*pow(key,9.);
	vec3 edge=vec3(.066,.043,.038)+tint.rgb*.019;
	float at=n.z;
	float aa=clamp(fwidth(at),.015,.052);
	ALBEDO=mix(edge,fur,smoothstep(.267-aa,.267+aa,at));
}
