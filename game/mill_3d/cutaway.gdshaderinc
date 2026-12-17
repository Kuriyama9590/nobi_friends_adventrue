// 移动渲染器不支持 GeometryInstance3D.transparency。给遮挡物开出可随队伍移动的视窗。
// 取相机朝向检查阴影通道，保留树荫和屋影。
instance uniform vec4 window_rect = vec4(0.);
instance uniform vec3 window_dir = vec3(0.);

bool hidden_by_camera(vec2 uv, vec3 eye, vec2 pixel) {
	if (window_rect.z < .001 || dot(eye,window_dir) < .997) return false;
	vec2 point=(uv-window_rect.xy)/window_rect.zw;
	float r=length(point);
	float fringe=fract(52.982 * fract(dot(floor(pixel),vec2(.06711,.00584))));
	return r < .91+.09*fringe;
}
