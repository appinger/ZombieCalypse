extends Control
## Cinders over the title artwork. Hidden during play and pause.
var age:=0.
var saved:=0.

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta:float):
	if not is_visible_in_tree(): return
	saved+=delta
	if saved<1./30.: return
	age+=saved
	saved=0.
	queue_redraw()

func _draw():
	for n in 57:
		var cycle:=fposmod(n*.38371+age*(.023+.002*(n%9)),1.)
		var x:=fposmod(n*.72345+.072*cycle+.015*sin(3.*cycle+n*5.),1.)
		var y:=1.06-cycle*(.38+.07*(n%11))
		var p:=size*Vector2(.36+.67*x,y)
		var a:=sin(cycle*PI)*(.70+.24*sin(age*1.6+n))
		var r:=clampf(size.y/1000.,.75,1.4)*(.57+(n%4)*.31)
		draw_circle(p,r*5.,Color(1.,.52,.16,.045*a),true,-1.,true)
		draw_circle(p,r*2.35,Color(1.,.44,.14,.12*a),true,-1.,true)
		draw_circle(p,r,Color(1.,.79,.36,.91*a),true,-1.,true)

# Icons share the same stroke and inset. No dependency on a symbol font.
static func mark(action:String)->Texture2D:
	var paths:={
		"start":"M2 25 16 6l14 19ZM13 2l6 8M19 2l-6 8M11 25l5-10 5 10",
		"assisted":"M4 13h24v13H4zM10 13V8h12v5M16 16v7M12.5 19.5h7",
		"recovery":"M4 13a12 12 0 1 1 2 11M3 6v8h8M16 9v8l5 3",
		"load":"M4 10V6h9l3 4h11v4M3 14h26l-3 12H6zM13 20h6",
		"dawn":"M2 22h28M6 27h20M8 21a8 8 0 0 1 16 0M16 4v4M5 10l3 3M27 10l-3 3",
		"quit":"M17 6H5v20h12M12 16h17M23 10l6 6-6 6",
		"resume":"M8 4l19 12L8 28z",
		"save":"M5 5h17l5 5v17H5zM10 5v8h11V6M10 26v-8h12v8",
		"cancel":"M11 7l-8 8 8 8M4 15h15q9 0 9 10"
	}
	var img:=Image.new()
	var source:='<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 32 32"><path d="%s" stroke="white" fill="none" stroke-width="2.3" stroke-linejoin="round" stroke-linecap="round"/></svg>'%paths[action]
	if img.load_svg_from_string(source)!=OK: return null
	return ImageTexture.create_from_image(img)
