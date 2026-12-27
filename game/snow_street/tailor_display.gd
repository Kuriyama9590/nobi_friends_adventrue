extends RefCounted
## 原有暖光的范围和局部灯位。调整店铺和卧室造型请先打开 tailor.blend。
const Assets = preload("res://snow_street/library/tailor.res")
const Library = preload("res://snow_street/winter_library.gd")
const LIGHTS := {
	"五人通铺床架": [0.72, [
		Vector4(0, -100, 0, 0),
		Vector4(0, -100, 0, 0),
		Vector4(0, -100, 0, 0),
		Vector4(0, -100, 0, 0),
	]],
	"卧室试衣角": [0.85, [
		Vector4(9.81499958, 6.38500023, 6.26000023, 1.04999995),
		Vector4(9.80000019, 5.5999999, 6.26000023, 1.39999998),
		Vector4(9.85999966, 5.98000002, 5.36000013, 0.69999999),
		Vector4(9.85000038, 5.0999999, 7.19999981, 0.75),
	]],
	"铺门": [1, [
		Vector4(-0.33000001, 2.07999992, 2.0999999, 1.10000002),
		Vector4(1.59000003, 2.07999992, 2.0999999, 1.10000002),
		Vector4(0.62, 2.75, 1.04999995, 1.60000002),
		Vector4(0, 3.5999999, 2.20000005, 1.60000002),
	]],
	"口袋裁缝铺门面": [0.95, [
		Vector4(-0.32499999, 2.04999995, 2.1500001, 1.35000002),
		Vector4(1.56500006, 2.04999995, 2.1500001, 1.35000002),
		Vector4(0.62, 2.72000003, 1.04999995, 1.70000005),
		Vector4(0, 3.5, 2.20000005, 1.89999998),
	]],
	"家中试衣背景": [1, [
		Vector4(-1.49150074, 3.25, -3.9304359, 2.5),
		Vector4(1.49150074, 3.25, -3.9304359, 2.5),
		Vector4(1.85000002, 1.36000001, -3.59000015, 2.4000001),
		Vector4(0, 3.0999999, -4, 2.20000005),
	]],
	"店内试衣背景": [1, [
		Vector4(-2.2131412, 3.25, -3.63887453, 2.5),
		Vector4(1.28374243, 3.1500001, -3.99099183, 2.5),
		Vector4(1.85000002, 1.35000002, -3.60000014, 2.3499999),
		Vector4(0, 3.0999999, -4, 2.20000005),
	]],
	"裁缝铺室内": [1.15, [
		Vector4(2.0999999, 2.53999996, 2.54999995, 2.45000005),
		Vector4(4.5, 2.53999996, 2.54999995, 2.45000005),
		Vector4(3.29999995, 2.53999996, 2.54999995, 2.4000001),
		Vector4(0.5, 1.60000002, 2.5999999, 1.5),
	]],
}


static func apply_light(mats: Dictionary, name: String) -> void:
	var paint: ShaderMaterial = mats["solid"]
	paint.set_shader_parameter("warm_strength", LIGHTS[name][0])
	paint.set_shader_parameter("lamps", PackedVector4Array(LIGHTS[name][1]))


static func mount(root: Node3D, name: String, mats: Dictionary) -> void:
	if LIGHTS.has(name):
		apply_light(mats, name)
	Library.mount(root, Assets, name, {}, mats)
