extends RefCounted
## 雪橇和余辉共用一条航线。给出放映秒数即可定位，读档和倒回不依赖上一帧。
const SNOW_Y:=-.3995
const PARK_X:=-1.34
const DROP:=16.25
const FEET:=18.36
const PAIR_DELAY:=.092
const RUNNERS:=18.68
const STOP:=19.36
const BRAKE:=17.62
const SPEED:=2.08
const PARCEL:=28.33
const ROOFTOP:=31.33
const HOME:=33.57
const END:=36.
const LIFT:=ROOFTOP-.06

# 两个外景镜头沿用同一颗流星。横向先冲入、越过月亮时放缓，最后俯冲出画。
# 纵向的三次曲线同时交给天空材质和脱离光尾的碎星，转场时留在原位置。
const ARC:=Vector4(.194,-.077,.465,-.081)
const NOTES:=[3.94,4.56,5.19,5.75,6.52]

static func meteor(t:float,aspect:float)->Vector4:
	var u:=clampf((t-3.347)/3.793,0.,1.)
	var x:=-.935+1.855*u-.109*sin(PI*u)+.077*sin(TAU*u)+maxf(.0,t-7.14)*.707
	var y:=ARC.x+x*(ARC.y+x*(ARC.z+x*ARC.w))
	var width:=minf(aspect,1.87)*.625
	var shine:=smoothstep(3.509,3.982,t)*(1.-smoothstep(7.07,8.68,t))
	return Vector4(x*width,y,width,shine)

static func contact(i:int,j:int=0)->float:
	return FEET+PAIR_DELAY*i+(.182 if j>=2 else 0.)+.056*(j%2)

static func departure(t:float)->float:
	return smoothstep(LIFT,HOME+.18,t)

# 先匀速进场，随后匀减速。蹄子站稳后，橇板还要往前滑一小段。
static func distance_left(t:float)->float:
	var duration:=STOP-BRAKE
	var braking:=clampf(STOP-t,0.,duration)
	return SPEED*(maxf(BRAKE-t,0.)+.5*braking*braking/duration)

static func descending(t:float,end:float,finish_slope:float)->float:
	var f:=clampf((t-DROP)/(end-DROP),0.,1.)
	return 1.-f*f*(3.-finish_slope-(2.-finish_slope)*f)

static func frame(t:float,still:bool)->Transform3D:
	var wave:=0. if still else sin(t*3.51)
	var leave:=departure(t)
	var cruise:=1.-smoothstep(14.87,DROP,t)
	var slope:=smoothstep(DROP,RUNNERS,t)
	var height:=lerpf(2.68,1.33-.3*cos(t*.8)+.097*wave,cruise)
	height*=descending(t,RUNNERS,.45)
	var x:=PARK_X-distance_left(t)+leave*6.51
	var yaw:=-.082*sin(t*1.27)*(cruise+leave)
	var pitch:=.047*(cruise+leave)*wave-.071*sin(PI*slope)+.181*sin(PI*leave)
	var angles:=Basis.from_euler(Vector3(0.,yaw,pitch))
	return Transform3D(angles,Vector3(x,SNOW_Y+height+leave*4.39,0.))

static func rider_lift(t:float)->float:
	return .08*(1.-smoothstep(DROP,RUNNERS,t)+departure(t))

static func wake_point(t:float,side:float,still:bool)->Vector3:
	# 在后端卷起的金橇板上取点，对应 sleigh_cast._hull 的弯钩。
	return frame(t,still)*Vector3(-1.087,.157+rider_lift(t),.42*side)
