extends RefCounted
## Presentation only. Sample the same clock as the actors, also after loading.
## Two possible shower windows per day, with dry spells between them.
static func rainfall(day: int, minute: float) -> float:
	var window := floori(minute / 720.)
	var code := posmod(day * 73 + window * 65, 101)
	if code < 32: return 0.
	var start := 115. + posmod(code * 37, 365)
	var duration := 96. + posmod(code * 23, 117)
	var elapsed := minute - window * 720. - start
	return smoothstep(0., 32., elapsed) * (1. - smoothstep(duration - 36., duration, elapsed))

static func daylight_mix(minute: float) -> float:
	return 1. - smoothstep(300., 430., minute) if minute < 720. else smoothstep(1110., 1240., minute)

static func evening(env:Environment,sun:DirectionalLight3D,night:float,rain:float,horizon:float):
	var golden:=horizon*(1.-rain)
	env.ambient_light_color=env.ambient_light_color.lerp(Color("839fbf"),.44*(1.-night))
	env.ambient_light_energy*=1.-.14*(1.-night)*(1.-rain)
	sun.light_color=sun.light_color.lerp(Color("ffae6c"),golden*.56)
	sun.light_energy*=1.+.13*(1.-night)
	env.volumetric_fog_emission_energy=.044+.055*golden+.028*night
	env.glow_intensity=.39+night*.14
	env.fog_light_color=env.fog_light_color.lerp(Color("ffb480"),golden*.81)

## Relative to the existing grade. Keep the range tighter at night so that
## dark doorways and silhouettes don't merge when contrast is increased.
static func contrast(night: float, percent: float = 100.) -> float:
	var base := lerpf(1.085, 1.048, night)
	if percent == 100. or not is_finite(percent): return base
	var offset := (clampf(percent, 80., 120.) - 100.) * .01
	return base + offset * lerpf(.82, .48, night)

## Blend into the polluted air over the ruins. The surrounding valley keeps
## its daylight grade on zooming out, even with a village under the cursor.
## Sample after the regular sun, rain and accessibility settings each frame.
static func district(env:Environment,sun:DirectionalLight3D,valley:Dictionary,focus:Vector3,distance:float,night:float,rain:float):
	var location:=Vector2(focus.x,focus.z)
	var weight:=0.
	for village in valley.villages:
		var centre:=Vector2(village.point[0],village.point[1])
		var radial:=location.distance_to(centre)/float(village.radius)
		weight=maxf(weight,1.-smoothstep(.38,1.48,radial))
	if weight<=0.: return
	weight*=1.-.84*smoothstep(29.,72.,distance)
	var overcast:=weight*(1.-night)*(1.-rain*.45)
	sun.light_energy*=1.-.64*overcast-.12*weight*night
	sun.light_color=sun.light_color.lerp(Color("99b8c2"),.84*overcast)
	env.ambient_light_color=env.ambient_light_color.lerp(Color("80a7af"),.78*overcast)
	env.ambient_light_energy*=1.-.32*overcast
	env.adjustment_saturation*=1.-weight*lerpf(.23,.095,night)
	env.volumetric_fog_emission=env.volumetric_fog_emission.lerp(Color("719394"),.7*overcast)
	env.volumetric_fog_density+=.0012*weight*(1.-rain*.48)
