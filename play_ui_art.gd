extends RefCounted
## Miniatures for the camp inventory. SVG is rasterised once; all instances
## subsequently share the corresponding texture. Coordinates use an 80px grid.

var _cache := {}
var _sheets := {}
var _soft:ShaderMaterial
var _hardware:={}
const SHEETS := {
	"residents":[5,["0","1","2","3","4","5","6","7","8","9"]],
	"camp_atlas":[3,["cabin","lumber","garden","depot","gate","tower"]],
	"sheet":[4,["tent","smith","lab","fence","palisade","kitchen","fishery","clinic","salvage","foundry","mill","wind","arsenal","wood","food","people"]],
	"survivors":[5,["0","1","2","3","4","5","6","7","8","9","stew","scrap","steel","meds","parts","cells","battery","charge","fish","bolts"]]
}

# Shared, nine-slice metalwork. Each colourway is rasterised once per art set.
# A pressed face recedes into the rail without moving the button's hit area.
func skin_button(button:Button,brass:=false):
	var key:="brass" if brass else "steel"
	if not _hardware.has(key):
		var painter:={
			"normal":["fff2bd","f4be69","d38c37","7d431c","ffdc88"] if brass else ["50605e","334643","273736","0d1718","73817b"],
			"hover":["fff9cc","ffd380","eaa54b","7d431c","fff0b3"] if brass else ["667b73","435d56","324944","13201e","ffd58c"],
			"pressed":["bf7a34","e9a64a","ffcf7e","61371c","ffd37e"] if brass else ["1b2928","273936","344f48","0d1617","dfb574"],
			"disabled":["3b4543","303938","262f2e","202827","515b55"]
		}
		var states:={}
		for mode in painter:
			var colors:Array=painter[mode]
			var recess:bool=mode=="pressed"
			var base:=44 if recess else 41
			var top:=3 if recess else 0
			var face:="""<svg width="96" height="46" xmlns="http://www.w3.org/2000/svg">
			<defs><linearGradient id="face" x1="0" x2="0" y1="0" y2="1">
			<stop stop-color="#%s"/><stop offset="0.43" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs>
			<rect x="0" y="1" width="96" height="45" rx="6" fill="#080f10" opacity=".8"/>
			<rect x=".5" y=".5" width="95" height="44" rx="5" fill="#%s" stroke="#111a19"/>
			<rect x=".5" y="%.1f" width="95" height="%d" rx="5" fill="url(#face)" stroke="#%s"/>
			<rect x="3" y="%d" width="90" height="%d" rx="3" stroke="#1b130c" stroke-opacity=".23" fill="none"/>
			<path d="M5 %dH91" stroke="#fff9dc" stroke-opacity=".28"/>
			<path d="M5 %dH91" stroke="#fff2c4" stroke-opacity=".14"/>
			</svg>"""%[colors[0],colors[1],colors[2],colors[3],top+.5,base-top,colors[4],top+3,base-top-5,top+2,base-1]
			var img:=Image.new()
			if img.load_svg_from_string(face)!=OK: return
			var skin:=StyleBoxTexture.new()
			skin.texture=ImageTexture.create_from_image(img)
			for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
				skin.set_texture_margin(side,8)
			skin.set_content_margin_all(0)
			states[mode]=skin
		var focus:=StyleBoxFlat.new()
		focus.draw_center=false
		focus.set_border_width_all(2)
		focus.border_color=Color("fff0b4")
		focus.set_corner_radius_all(7)
		focus.set_expand_margin_all(2)
		states.focus=focus
		_hardware[key]=states
	for mode in _hardware[key]:
		button.add_theme_stylebox_override(mode,_hardware[key][mode])
	for property in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		button.add_theme_color_override(property,Color("2e1f10") if brass else Color("fff1d7"))
	button.add_theme_color_override("font_disabled_color",Color("acb3ad"))
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

# Keep the originals in the project. Local source runs also work without
# opening an editor first, while exports can load the imported texture.
func _illustration(key:String) -> Texture2D:
	for sheet in SHEETS:
		var ids:Array=SHEETS[sheet][1]
		var i:=ids.find(key)
		if i<0: continue
		if not _sheets.has(sheet):
			var path:String="res://ui/"+sheet+".png"
			if FileAccess.file_exists(path):
				var im:=Image.new()
				if im.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK: return null
				im.generate_mipmaps()
				_sheets[sheet]=ImageTexture.create_from_image(im)
			elif ResourceLoader.exists(path):
				_sheets[sheet]=load(path)
			else: return null
		var texture:=AtlasTexture.new()
		texture.atlas=_sheets[sheet]
		var cols:int=SHEETS[sheet][0]
		var size:=texture.atlas.get_size()/Vector2(cols,ids.size()/cols)
		texture.region=Rect2(Vector2(i%cols,i/cols)*size,size)
		texture.filter_clip=true
		return texture
	return null

# The illustrated sheets sit on a dark teal matte. Ease its outer edge into
# a soft halo in the UI while retaining the color of small painted details.
func blend_icon(rect:TextureRect):
	if not rect.texture is AtlasTexture: return
	# The studio portraits already have their own antialiased alpha.
	if rect.texture.atlas==_sheets.get("residents"):
		rect.material=null
		return
	if not _soft:
		var shader:=Shader.new()
		shader.code="""
shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 swatch=texture(TEXTURE, UV);
	vec3 diff=swatch.rgb-vec3(0.078,0.145,0.15);
	float k=smoothstep(0.023,0.101,length(diff));
	COLOR=vec4(swatch.rgb,swatch.a*k)*tint;
}
"""
		_soft=ShaderMaterial.new()
		_soft.shader=shader
	rect.material=_soft

# Etched valley backdrop behind the construction illustrations. Share one
# texture across tabs. The changing tint is supplied by the catalog card.
func valley()->Texture2D:
	if not _cache.has("valley"):
		var svg:="""<svg xmlns="http://www.w3.org/2000/svg" width="344" height="208" viewBox="0 0 172 104">
		<defs><linearGradient id="sky" x1="0" x2="0" y1="0" y2="1">
		<stop stop-color="#f8dfb0"/><stop offset="1" stop-color="#97704e"/></linearGradient></defs>
		<path fill="url(#sky)" d="M0 0H172V104H0Z"/>
		<circle cx="124" cy="33" r="20" fill="#fff6d8"/>
		<path fill="#fff0d0" d="M95 32l34 -2 38 3z M6 21l27 -3 26 3z M19 29l27 -2 26 2z"/>
		<path fill="#b3a28b" d="M0 56L21 32 31 39 52 18 105 53 131 44 154 26 172 41V92H0Z"/>
		<path fill="#7a8074" d="M0 41L30 58 47 41 86 65 134 50 146 55 172 38V104H0Z"/>
		<path fill="#475957" d="M0 67L32 60 59 78 132 63 172 58V104H0Z"/>"""
		for p in [[2,54,1.4],[14,33,1.7],[29,55,.8],[34,49,1.15],[49,61,.8],[128,56,1.],[143,44,1.5],[158,38,1.8],[168,57,1.1]]:
			svg+='<path transform="translate(%d %d) scale(%.2f)" fill="#2a3a3b" d="M0 0L-4 12 -2 11 -7 21 -4 20 -10 31H10L4 20 7 21 2 11 4 12Z"/>'%p
		svg+='<path fill="#263537" d="M0 75Q86 96 172 72V104H0Z"/></svg>'
		var image:=Image.new()
		if image.load_svg_from_string(svg)!=OK: return null
		image.generate_mipmaps()
		_cache["valley"]=ImageTexture.create_from_image(image)
	return _cache.valley

func halo()->Texture2D:
	if not _cache.has("glow"):
		var glow:=GradientTexture2D.new()
		glow.width=160
		glow.height=112
		glow.fill=GradientTexture2D.FILL_RADIAL
		glow.fill_from=Vector2(.5,.53)
		glow.fill_to=Vector2(1.,.53)
		glow.gradient=Gradient.new()
		glow.gradient.colors=PackedColorArray([Color("fff9e289"),Color("e1e3cc00")])
		_cache.glow=glow
	return _cache.glow

func get_icon(key: String) -> Texture2D:
	if not _cache.has(key):
		var painted:=_illustration(key)
		if painted:
			_cache[key]=painted
			return painted
		var body := ""
		match key:
			"crest": body="""
				<circle cx="40" cy="40" r="38" fill="#15242a" stroke="#efbb69" stroke-width="1.6"/>
				<circle cx="40" cy="40" r="33" fill="#eea653"/>
				<circle cx="40" cy="30" r="18" fill="#ffdb92"/>
				<path fill="#b65932" d="M6 38L17 31 33 46 58 28 73 38 70 52 12 54Z"/>
				<path fill="#15242a" d="M5 46L17 41 32 53 55 41 74 47 70 63 56 74 26 74 9 61Z"/>
				<g stroke="#15242a" stroke-width="2.6" fill="none" stroke-linejoin="round">
				<path d="M31 57L40 19 49 57M35 42H45 M33 52L44 36 M47 52L36 36"/>
				<path d="M32 13Q25 20 32 27 M48 13Q55 20 48 27 M36 16Q32 20 36 24 M44 16Q48 20 44 24"/></g>
				<circle cx="40" cy="20" r="3" fill="#15242a"/>
				<path fill="#ebbb74" d="M25 57H55L44 60 51 63 26 69 40 63 35 61 43 59Z"/>
				<path fill="#15242a" d="M14 48L19 37 17 38 21 26 25 38 23 37 29 48ZM52 50L59 38 56 39 60 30 63 39 61 38 67 50Z"/>
				<circle cx="40" cy="40" r="33" stroke="#f4c47f" fill="none"/>"""
			"radio": body = """
				<g stroke="#ffce80" stroke-linecap="round" fill="none" stroke-width="5">
				<path d="M22 13 Q2 30 22 47 M58 13 Q78 30 58 47 M29 21 Q20 30 29 39 M51 21 Q60 30 51 39"/>
				<path d="M25 69L40 30L55 69 M22 69H58 M31 56H49"/>
				</g><circle cx="40" cy="30" r="7" fill="#ffedb2"/>"""
			"copy": body = '<path d="M25 54H12V9H52V20" fill="none" stroke="#adcdc5" stroke-width="5"/><rect x="28" y="25" width="40" height="46" rx="4" fill="none" stroke="#fdd08c" stroke-width="5"/><path d="M38 48H58 M48 38V58" stroke="#fdd08c" stroke-width="4"/>'
			"map": body = '<path d="M8 16L29 7L52 16L72 7V62L52 72L29 62L8 72Z" fill="#598b80" stroke="#bcead3" stroke-width="4"/><path d="M29 9V61M52 17V71" stroke="#2a524e" stroke-width="5"/><path d="M15 53L40 24L61 48" fill="none" stroke="#ffcd84" stroke-width="5" stroke-dasharray="6 4"/><circle cx="61" cy="48" r="8" fill="#ffcd84"/>'
			"cache": body = '<path d="M6 22L39 8L74 22V57L40 72L6 57Z" fill="url(#oak)" stroke="#ffdc9b" stroke-width="4"/><path d="M6 23L40 38L74 23M40 38V70M21 15L56 30V48" fill="none" stroke="#533f31" stroke-width="5"/><rect x="19" y="38" width="10" height="11" fill="#ffdf92"/>'
			"guards": body = '<path d="M40 6L68 16V35Q68 57 40 74Q12 57 12 35V16Z" fill="url(#iron)" stroke="#bef7da" stroke-width="4"/><path d="M40 14L60 22V34Q60 51 40 64Z" fill="#315953"/><path d="M40 21L44 33L56 35L46 42L50 54L40 47L30 54L34 42L24 35L36 33Z" fill="#ffd385"/>'
			"trade": body = '<g fill="none" stroke="#ffcc82" stroke-width="7" stroke-linejoin="round"><path d="M10 24H68L53 9M68 24L53 39"/><path d="M70 56H12L27 71M12 56L27 41" stroke="#99dfc4"/></g>'
			"wood": body = _logs()
			"food": body = _food()
			"people": body = _people()
			"tent": body = _tent()
			"cabin", "lumber", "depot": body = _home(key)
			"garden": body = _garden()
			"fence","palisade": body=_wall(key=="palisade")
			"lab","research": body=_book()
			"lantern": body=_lantern()
			"locked": body='<path d="M22 39V24a18 18 0 0 1 36 0v15" fill="none" stroke="#fdc176" stroke-width="8"/><rect x="11" y="33" width="58" height="41" rx="8" fill="url(#bronze)"/><circle cx="40" cy="50" r="7" fill="#624734"/><path d="M40 50V63" stroke="#624734" stroke-width="6"/>'
			"tower": body = '<path d="M17 73L25 29H55L63 73M22 69L57 34M58 69L23 34" stroke="#79442e" stroke-width="8" fill="none"/><path d="M21 71L27 29H53L60 71M21 62L55 37M58 62L25 37" stroke="#d4a669" stroke-width="3" fill="none"/><path d="M14 23L40 7L68 23V39H14Z" fill="#604331" stroke="#292622" stroke-width="3"/><path d="M12 24L40 4L70 24H12" fill="#53908c"/><path d="M20 30H60" stroke="#ffc56b" stroke-width="6"/>'
			"smith": body = '<path d="M48 9H62V38H48Z" fill="#867369" stroke="#30231e" stroke-width="4"/><path d="M10 69V34L36 17L68 38V69Z" fill="#965537" stroke="#402c20" stroke-width="4"/><path d="M5 38L36 13L73 39" stroke="#648c84" stroke-width="9" fill="none"/><path d="M23 67V53Q36 25 53 53V67" fill="#38272a"/><path d="M29 64L34 50L40 56L44 45L50 64Z" fill="#ffb346"/>'
			"fishery": body=SHADOW+'<path d="M56 37Q29 8 6 40Q29 68 56 46L74 60V20Z" fill="url(#iron)" stroke="#97e5df" stroke-width="3"/><circle cx="23" cy="36" r="4" fill="#15242c"/><path d="M32 29Q39 39 31 50" fill="none" stroke="#326563" stroke-width="4"/>'
			"wind": body=SHADOW+'<path d="M34 70L39 32L47 70" fill="url(#oak)"/><path d="M42 35L31 5L42 2L45 33L73 41L67 51L42 37L21 62L13 52Z" fill="url(#iron)"/><circle cx="41" cy="35" r="8" fill="#ffb452"/>'
			"foundry": body=_home("depot")+'<path d="M23 60L30 32L41 49L50 21L59 53Q53 75 23 60" fill="url(#roof)"/><path d="M32 62L40 46L48 61Z" fill="#ffca66"/>'
			"salvage": body=SHADOW+'<path d="M5 56V37L19 32L28 18H55L65 35L73 38V56" fill="url(#roof)"/><path d="M25 34L32 23H51L57 34" fill="#85b5ae"/><circle cx="20" cy="56" r="10" fill="#323638" stroke="#ba997e" stroke-width="4"/><circle cx="59" cy="56" r="10" fill="#323638" stroke="#ba997e" stroke-width="4"/>'
			"clinic": body=_tent()+'<path d="M30 46H57M43 32V59" stroke="#cb4532" stroke-width="9"/>'
			"mill": body=_hammer()
			"arsenal": body=_home("depot")+'<path d="M47 22L24 48H40L33 69L59 39H44Z" fill="#ffcf63" stroke="#463426" stroke-width="2"/>'
			"kitchen": body=SHADOW+'<path d="M13 32H68Q66 68 40 68T13 32" fill="url(#iron)"/><path d="M6 36H75" stroke="#f6bd65" stroke-width="7"/><path d="M22 27Q37 21 24 11M39 27Q51 17 42 5M54 26Q68 20 57 13" fill="none" stroke="#ecd6b6" stroke-width="4"/>'
			"sun": body = _sun(false)
			"moon": body = _sun(true)
			"build": body = _hammer()
			"auto": body = _stars()
			"rain": body = '<path d="M37 6Q10 37 15 53C21 79 60 78 65 54Q68 39 37 6" fill="url(#iron)" stroke="#bce6ed" stroke-width="3"/><path d="M26 48Q24 58 36 61" stroke="#e5f8ee" stroke-width="4" fill="none" stroke-linecap="round"/>'
			_: body = _portrait(int(key))
		var image := Image.new()
		var markup := '<svg xmlns="http://www.w3.org/2000/svg" width="160" height="160" viewBox="0 0 80 80">' + DEFS + body + '</svg>'
		if image.load_svg_from_string(markup) != OK:
			push_error("Cannot render camp icon " + key)
			return null
		image.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]

const DEFS := """
<defs>
<linearGradient id="oak" x2="0" y2="1"><stop stop-color="#f8b568"/><stop offset="1" stop-color="#83412c"/></linearGradient>
<linearGradient id="bronze" x2="0" y2="1"><stop stop-color="#ffe19c"/><stop offset="1" stop-color="#de8f44"/></linearGradient>
<linearGradient id="iron" x2="0" y2="1"><stop stop-color="#a7ccca"/><stop offset="1" stop-color="#476664"/></linearGradient>
<linearGradient id="roof" x2=".3" y2="1"><stop stop-color="#f78952"/><stop offset="1" stop-color="#903e2b"/></linearGradient>
<radialGradient id="apple" cx=".28" cy=".2" r=".78"><stop stop-color="#ffaf61"/><stop offset=".46" stop-color="#ee593b"/><stop offset="1" stop-color="#98262a"/></radialGradient>
</defs>
"""
const SHADOW := '<ellipse cx="40" cy="68" rx="33" ry="6" fill="#060c11" opacity=".55"/>'

func _book()->String:
	return SHADOW+"""
	<rect x="7" y="21" width="63" height="49" rx="6" fill="#945c3d"/>
	<path d="M8 16Q20 11 39 22Q54 10 69 16V60Q52 55 39 65Q23 54 8 60Z" fill="#f3d09a" stroke="#d08848" stroke-width="2"/>
	<path d="M40 22V64M14 25L33 30M14 32L33 37M14 39L33 44M14 46L25 49" stroke="#a07350" stroke-width="3"/>
	<path d="M56 23L61 32L67 35L58 42L54 51L50 42L43 38L52 33Z" fill="#37756e"/>
	<path d="M46 40L46 66L51 62L55 65V42" fill="#ba4e32"/>
	"""

func _wall(tall:bool)->String:
	var result:=SHADOW
	for i in 6 if tall else 3:
		var x:=10+i*(11 if tall else 27)
		var y:=(9 if tall else 23)+i%3*3
		result+='<path d="M%d 66V%d l5 -7 5 7 V66Z" fill="url(#oak)" stroke="#68412c" stroke-width="2"/>'%[x,y]
	for y in [30,51]:
		result+='<rect x="6" y="%d" width="68" height="9" rx="1" fill="url(#iron)" stroke="#283835"/>'%y if tall else '<rect x="6" y="%d" width="68" height="8" fill="#d89a57" stroke="#735236"/>'%y
		for x in [15,42,69]: result+='<circle cx="%d" cy="%d" r="1.8" fill="#425251"/>'%[x,y+4]
	return result

func _lantern()->String:
	return SHADOW+"""
	<path d="M34 22Q18 3 40 4Q62 3 46 22" fill="none" stroke="#bbaf95" stroke-width="5"/>
	<path d="M21 25H59L55 61H25Z" stroke="#70442b" stroke-width="6" fill="url(#bronze)"/>
	<path d="M15 27L34 12H46L65 27Z M17 66L25 58H56L63 66Z" fill="url(#iron)"/>
	<path d="M39 54Q26 47 41 33Q53 47 39 54" fill="#fffaac"/>
	"""

func _log(x: int, y: int) -> String:
	return '<g transform="translate(%d %d)">' % [x,y] + """
	<path d="M0 5 31-10Q45-14 48 2Q49 8 45 12L12 27Z" fill="url(#oak)" stroke="#4f3027" stroke-width="2"/>
	<path d="M9 6 36-6" stroke="#ffd394" stroke-width="2.8" stroke-linecap="round"/>
	<path d="M16 11 32 4M38 1 43-1M16 19 43 7" fill="none" stroke="#713e2e" stroke-width="2.5"/>
	<ellipse cx="8" cy="16" rx="11" ry="12" fill="#ffce82" stroke="#73412e" stroke-width="2"/>
	<ellipse cx="8" cy="16" rx="6" ry="7" fill="none" stroke="#c47b42" stroke-width="2"/>
	<path d="M8 16 15 24" stroke="#9e5534" stroke-width="2"/>
	</g>"""

func _logs() -> String:
	return SHADOW + _log(8,36) + _log(30,43) + _log(17,19)

func _food() -> String:
	return SHADOW + """
	<path d="M27 58Q32 37 53 24Q65 20 70 30Q77 46 49 64Q31 75 27 58" fill="url(#bronze)" stroke="#763c24" stroke-width="2.5"/>
	<path d="M52 27 66 38M43 36 57 47M33 45 47 56" stroke="#b65c2d" stroke-width="4" stroke-linecap="round"/>
	<path d="M30 37C7 26 1 49 14 65C20 73 25 68 29 68C36 68 40 73 47 61C57 42 46 28 30 37" fill="url(#apple)" stroke="#822f26" stroke-width="2"/>
	<path d="M29 40Q30 28 21 21" fill="none" stroke="#e5984e" stroke-width="4" stroke-linecap="round"/>
	<path d="M28 31Q26 10 54 11Q51 32 28 31" fill="#8fb850" stroke="#465b2a" stroke-width="2"/>
	<path d="M30 29 47 15" stroke="#b9d879" stroke-width="2"/>
	<path d="M14 48Q15 41 21 41" fill="none" stroke="#ffdda5" stroke-width="3.6" stroke-linecap="round"/>
	"""

func _people() -> String:
	return SHADOW + """
	<g stroke="#282938" stroke-width="2">
	<path d="M6 57V48Q8 36 20 36Q35 36 36 51V57Z" fill="#9ea8bc"/>
	<circle cx="20" cy="27" r="11" fill="#bed0d6"/>
	<path d="M46 57V48Q48 36 60 36Q75 36 76 51V57Z" fill="#769e9a"/>
	<circle cx="60" cy="27" r="11" fill="#97c9be"/>
	<path d="M18 65V59Q20 40 40 40Q60 40 62 59V65Z" fill="url(#bronze)"/>
	<circle cx="40" cy="30" r="15" fill="#ffce8b"/>
	</g>
	<path d="M29 48 40 56 51 48" fill="none" stroke="#a2673b" stroke-width="3"/>
	"""

func _tent() -> String:
	return SHADOW + """
	<path d="M9 60 2 65 34 14 69 60" fill="none" stroke="#ffdfad" stroke-width="2"/>
	<path d="M4 61 34 13 61 23 77 57 54 68Z" fill="#453e32" stroke="#34261f" stroke-width="2"/>
	<path d="M34 13 61 23 77 57 54 68Z" fill="url(#iron)"/>
	<path d="M4 61 34 13 54 68 41 66 31 33 18 63Z" fill="#c2cf9a"/>
	<path d="M33 15 60 24 65 33 38 25Z" fill="#b9c9ae"/>
	<path d="M44 21 63 64M51 23 70 61" stroke="#364f4c" stroke-width="2"/>
	<path d="M20 63 31 36 33 64Z" fill="#cf903c"/>
	<path d="M34 4V20" stroke="#e2bb71" stroke-width="3"/>
	<path d="M35 3 55 7 35 13" fill="#de5e36"/>
	"""

func _crate(x:int,y:int) -> String:
	return '<g transform="translate(%d %d)">' % [x,y] + """
	<path d="M0 0H19V18H0Z" fill="url(#oak)" stroke="#50352c" stroke-width="2"/>
	<path d="M1 1 18 17M18 1 1 17" stroke="#ffd08b" stroke-width="2.5"/>
	<path d="M0 1H18V17H0Z" fill="none" stroke="#eab369" stroke-width="1.5"/>
	</g>"""

func _home(kind: String) -> String:
	var building:=SHADOW + """
	<path d="M10 40 30 20 69 30V56L37 70 10 61Z" fill="url(#oak)" stroke="#33271e" stroke-width="2.5"/>
	<path d="M37 39 69 30V56L37 70Z" fill="#684336"/>
	<path d="M40 49 67 39M40 56 68 45M41 62 67 51M11 45 36 52M11 52 36 59" stroke="#e79d52" opacity=".8" stroke-width="2"/>
	<path d="M16 62V42L29 46V66Z" fill="#342b29"/>
	<path d="M44 55V43L60 37V49Z" fill="#ffc352" stroke="#392c23" stroke-width="2"/>
	<path d="M52 40V52" stroke="#54352b" stroke-width="2.5"/>
	<path d="M51 9V26L59 29V11Z" fill="#b4815a" stroke="#513730" stroke-width="2"/>
	<path d="M6 40 27 15 55 10 76 34 38 46 26 23 11 43Z" fill="url(#roof)" stroke="#4a2d22" stroke-width="2.3" stroke-linejoin="round"/>
	<path d="M27 16 39 44 75 33M7 39 26 16 54 10" fill="none" stroke="#f8b873" stroke-width="3"/>
	<path d="M34 15 46 40M41 14 55 38M48 13 64 35" stroke="#552e2a" opacity=".55" stroke-width="2"/>
	"""
	if kind=="lumber":
		building=building.replace("url(#roof)","url(#iron)")
		building+='<g transform="translate(32 33) scale(.59)">'+_logs()+'</g>'
	elif kind=="depot":
		building=building.replace("url(#roof)","#7e9287")+_crate(37,49)+_crate(56,50)+_crate(46,32)
	return building

func _garden() -> String:
	var scene:=SHADOW + """
	<path d="M4 42 40 29 76 42V53L40 71 4 54Z" fill="url(#oak)" stroke="#693a26" stroke-width="2"/>
	<path d="M5 42 40 28 75 42 40 59Z" fill="#694932" stroke="#f7be75" stroke-width="2.7"/>
	<path d="M40 59V70M12 46V57M69 46V57" stroke="#744127" stroke-width="3"/>
	"""
	for item in [[38,35],[22,44],[56,44],[38,54]]:
		scene+='<g transform="translate(%d %d)">'%item + """
		<path d="M0 0V-21" stroke="#aac772" stroke-width="2.5"/>
		<path d="M0-5Q-16-5-14-19Q-1-18 0-5" fill="#93b954" stroke="#476732" stroke-width="1.6"/>
		<path d="M0-9Q-3-24 13-27Q16-9 0-9" fill="#c5d66b" stroke="#476732" stroke-width="1.6"/>
		<path d="M0-6Q1-19 2-17" stroke="#d4e38b" stroke-width="2"/>
		</g>"""
	return scene

func _hammer() -> String:
	return """
	<path d="M12 63 44 26 54 33 23 71Q18 76 12 70Z" fill="url(#oak)" stroke="#665139" stroke-width="3"/>
	<path d="M21 22Q38 2 53 16L73 33 59 49 44 34 40 36 33 27Q29 23 21 22" fill="url(#iron)" stroke="#354d53" stroke-width="2"/>
	<path d="M25 21Q37 10 50 17L69 34" stroke="#d8efe9" stroke-width="4" fill="none"/>
	"""

func _stars() -> String:
	return """
	<path d="M37 5 44 29 68 36 44 43 37 69 30 43 6 36 30 29Z" fill="url(#bronze)"/>
	<path d="M64 44 67 55 77 58 67 61 64 72 61 61 51 58 61 55Z" fill="#f3e7bc"/>
	"""

func _sun(night:bool) -> String:
	if night:
		return """
		<path d="M43 8Q18 41 68 52A31 31 0 1 1 43 8" fill="url(#iron)" stroke="#c8ddd9" stroke-width="2"/>
		<path d="M56 9 59 17 68 20 59 23 56 32 53 23 44 20 53 17Z" fill="#f4dda9"/>
		"""
	var scene:='<circle cx="40" cy="40" r="21" fill="url(#bronze)"/>'
	for i in 12:
		scene+='<path d="M40 5V12" stroke="#fcd58a" stroke-width="4.3" stroke-linecap="round" transform="rotate(%d,40,40)"/>' % (i*30)
	return scene

func _portrait(id:int) -> String:
	var face:=["#e8aa73","#b4744d","#f0b984","#a97456","#fac190","#df996b","#b67c56"][id%7] as String
	var hair:=["#59341f","#352321","#8d421f","#3c2a21","#9f401c","#563326","#29252b"][id%7] as String
	var coat:=["#e5a645","#438583","#cb603b","#537998","#ba7639","#49708a","#637e52"][id%7] as String
	var bun:=id in [1,4,7,8]
	if id in [6,7]: coat="#387572"
	var body:='<circle cx="40" cy="40" r="37" fill="#243437" stroke="#667476" stroke-width="2"/>'
	body+='<ellipse cx="40" cy="66" rx="24" ry="10" fill="'+coat+'"/>'
	body+='<circle cx="40" cy="34" r="25" fill="'+hair+'"/>'
	if bun:
		body+='<circle cx="51" cy="14" r="13" fill="'+hair+'"/>'
	body+='<path d="M20 30Q40 26 59 20Q66 55 42 61Q17 59 20 30Z" fill="'+face+'"/>'
	if id in [0,3,5]:
		body+='<path d="M18 37Q27 48 39 45Q54 50 61 39Q61 64 41 65Q21 64 18 37" fill="'+hair+'"/>'
	if id in [0,3]:
		body+='<path d="M14 30Q15 6 40 6Q64 6 65 28L72 33 33 28Z" fill="'+coat+'" stroke="#2d3334" stroke-width="2"/><path d="M18 23 62 22" stroke="#fdd182" stroke-width="3"/>'
	else:
		body+='<path d="M19 30Q20 11 55 18Q44 32 19 36" fill="'+hair+'"/>'
	body+="""
		<ellipse cx="34" cy="38" rx="3" ry="4" fill="#252222"/>
		<ellipse cx="51" cy="37" rx="3" ry="4" fill="#252222"/>
		<path d="M37 50Q43 54 49 49" stroke="#ffdaaf" stroke-width="2.4" fill="none" stroke-linecap="round"/>
		<path d="M26 61 42 68 56 60" fill="none" stroke="#e0b363" stroke-width="4" stroke-linecap="round"/>
	"""
	return body
