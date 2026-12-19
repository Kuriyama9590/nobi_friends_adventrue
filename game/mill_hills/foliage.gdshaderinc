// 五版山镇树木近景：松针成束，阔叶松软。取样只用静止世界坐标，远处淡成综合色。
// 依赖 canopy.gdshader 中先定义的 seed(vec3) 与 wash(vec2)，本文件不自带噪声。
// 阔叶取三维格点被表面切开的叶团，只算一次；松针取顶面与侧面两个投影，都不带循环，
// 散列次数约为原先三个投影面各取一次高频噪声的四分之一。
// 两个取样函数返回有符号的笔触量：正数是亮笔触，负数是笔触间的暗隙。

const float NEEDLE_FREQ = 2.3;
const float LEAF_FREQ = 3.1;
const float LEAF_FINE_FREQ = 7.7;

// 一束松针：细线从束心后方一点放射，束尖一侧密、向外疏；每根长短不一，束与束之间留出暗缝。
float needle_tuft(vec2 p, float fade) {
	vec2 cell = p*NEEDLE_FREQ;
	vec2 id = floor(cell);
	float a = seed(vec3(id,5.));
	float b = seed(vec3(id,9.));
	vec2 q = fract(cell)-.5-(vec2(a,b)-.5)*.26;
	float ang = a*6.2831;
	vec2 dir = vec2(cos(ang), sin(ang));
	float along = dot(q,dir);
	float across = q.y*dir.x-q.x*dir.y;
	float reach = length(q);
	float fan = across/max(.15,along+.4+.1*b);
	float row = fan*4.6+b*5.;
	float tone = fract(floor(row)*.381+a*9.7);
	float tip = .2+.16*tone;
	float keep = smoothstep(-.34,-.18,along)*(1.-smoothstep(tip-.1,tip,reach));
	float stroke = 1.-smoothstep(.12,.62,abs(fract(row)-.5)*2.);
	return fade*keep*(stroke*(.2+.9*tone)-(1.-stroke)*.32);
}

// 三维格点里的叶团被表面切开，形状不规则也没有拉伸。一格一大一小两枚叶团，
// 约七成格子有叶团，疏密不均；另有只在近处出现的细叶层。
float leaf_dabs(vec3 p, float fade, float fade_fine) {
	vec3 cell = p*LEAF_FREQ;
	vec3 id = floor(cell);
	vec3 d = fract(cell)-.5;
	float a = seed(id+vec3(5.,3.,8.));
	float b = seed(id+vec3(11.,17.,2.));
	vec3 c1 = (vec3(a,b,fract(a*7.31+b*3.17))-.5)*.3;
	float r1 = .2+.1*b;
	vec3 s1 = mix(vec3(1.),vec3(1.7,1.,1.3),fract(a*3.3));
	float m1 = 1.-smoothstep(r1*.4,r1,length((d-c1)*s1));
	vec3 c2 = c1+(vec3(fract(b*9.13),fract(a*5.37),fract(b*3.71+a*1.93))-.5)*.28;
	float m2 = 1.-smoothstep(.05,.15,length(d-c2));
	float present = step(.28,fract(a*29.3));
	float lump = present*(m1*(fract(a*13.7)-.42)*.9+m2*(fract(b*23.9)-.45)*.8);
	vec3 cell2 = p*LEAF_FINE_FREQ;
	float e = seed(floor(cell2)+vec3(2.,13.,7.));
	vec3 c3 = (vec3(e,fract(e*17.3),fract(e*41.7))-.5)*.36;
	float m3 = 1.-smoothstep(.07,.2,length(fract(cell2)-.5-c3));
	float fine = step(.45,fract(e*53.3))*m3*(fract(e*29.1)-.45)*.62;
	return fade*lump+fade_fine*fine;
}

// ink 是顶点色（sRGB），place 是静止世界坐标，normal 是世界单位法线，needle 为 1 是松针、0 是阔叶。
// 返回 sRGB，交给调用方照旧转线性。
vec3 paint_foliage(vec3 ink, vec3 place, vec3 normal, float needle) {
	vec3 n2 = normal*normal;
	float sun = smoothstep(-.58,.84,normal.y);
	vec2 up = vec2(place.x+.34*place.z, place.z-.34*place.x);
	vec2 side = vec2((place.x+place.z)*.82+.5*place.y, place.y);
	// 导数先取好：针叶线宽约四厘米半，叶团约十几厘米，缩到不足两三个像素时淡成综合色。
	float fade_up = 1.-smoothstep(.035,.11,length(fwidth(up*NEEDLE_FREQ)));
	float fade_side = 1.-smoothstep(.035,.11,length(fwidth(side*NEEDLE_FREQ)));
	float fade_lump = 1.-smoothstep(.08,.24,length(fwidth(place*LEAF_FREQ)));
	float fade_fine = 1.-smoothstep(.04,.12,length(fwidth(place*LEAF_FINE_FREQ)));
	// 团块级冷暖，两种树共用一次低频噪声。
	float hue = wash(vec2(place.x*.86+place.z*.61, place.y*1.07-place.z*.47));
	float stroke;
	if (needle>.5) {
		stroke = mix(needle_tuft(side,fade_side), needle_tuft(up,fade_up), smoothstep(.32,.68,n2.y));
	} else {
		stroke = leaf_dabs(place, fade_lump, fade_fine);
	}
	// 体积：背光偏冷偏暗，向阳偏暖偏亮，幅度沿用原来的取值。
	vec3 col = ink*mix(vec3(.81,.85,.92), vec3(1.08,1.05,.95), sun);
	col *= 1.+.16*(hue-.5);
	// 亮笔触沿原色相提亮，只掺少量暖光，花树和秋树不变黄。
	vec3 lift = mix(col*1.5+.05, vec3(1.,.87,.55), .2);
	col = mix(col, lift, clamp(max(stroke,0.)*mix(.55,1.,sun),0.,1.));
	col *= 1.-clamp(max(-stroke,0.)*.24,0.,.08);
	col.b += .047*(1.-sun);
	return clamp(col, vec3(.01), vec3(1.));
}
