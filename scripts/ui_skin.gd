extends RefCounted
## Original user-supplied PNGs, sliced at their borders; no raster assets are repainted.
const ROOT := "res://assets/ui/rumah_singgah/"
static var textures: Dictionary={}
static var cached_theme: Theme
static func texture(path: String) -> Texture2D:
	if not textures.has(path): textures[path]=load(ROOT+path)
	return textures[path]
static func heading_font() -> Font:
	return load("res://assets/ui/fonts/LiberationSerif-Bold.ttf")
static func reading_font() -> Font:
	return load("res://assets/ui/fonts/LiberationSerif-Regular.ttf")
static func sliced(path: String,border: float=20,content: Vector4=Vector4(26,12,26,12)) -> StyleBoxTexture:
	var style:=StyleBoxTexture.new()
	style.texture=texture(path)
	style.texture_margin_left=border
	style.texture_margin_right=border
	style.texture_margin_top=border
	style.texture_margin_bottom=border
	style.content_margin_left=content.x
	style.content_margin_top=content.y
	style.content_margin_right=content.z
	style.content_margin_bottom=content.w
	return style
static func panel_style(menu: bool=false) -> StyleBoxTexture:
	return sliced("panels/panel_menu.png" if menu else "panels/panel_dialog.png",24,Vector4(42,28,42,28) if menu else Vector4(30,24,30,24))
static func theme() -> Theme:
	if cached_theme!=null: return cached_theme
	var result:=Theme.new()
	for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]:
		var image: String="hover" if state in ["focus","hover","hover_pressed"] else state
		result.set_stylebox(state,"Button",sliced("buttons_blank/btn_"+image+".png"))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
		result.set_color(state,"Button",Color("e1d9ca"))
	result.set_color("font_disabled_color","Button",Color("888076"))
	result.set_font("font","Button",heading_font())
	result.set_font_size("font_size","Button",22)
	result.set_constant("outline_size","Button",1)
	result.set_color("font_outline_color","Button",Color("141110"))
	result.set_stylebox("panel","PanelContainer",panel_style())
	result.set_stylebox("background","ProgressBar",sliced("settings_ui/slider_track.png",10,Vector4.ZERO))
	result.set_stylebox("fill","ProgressBar",sliced("settings_ui/slider_fill.png",10,Vector4.ZERO))
	result.set_stylebox("embedded_border","Window",panel_style())
	result.set_stylebox("embedded_unfocused_border","Window",panel_style())
	result.set_font("title_font","Window",heading_font())
	result.set_font_size("title_font_size","Window",22)
	result.set_color("title_color","Window",Color("e1d9ca"))
	result.set_color("title_outline_modulate","Window",Color("141110"))
	result.set_constant("title_height","Window",34)
	var clear:=StyleBoxEmpty.new()
	clear.content_margin_left=24
	clear.content_margin_right=24
	clear.content_margin_top=18
	clear.content_margin_bottom=18
	result.set_stylebox("panel","AcceptDialog",panel_style())
	result.set_stylebox("panel","PopupPanel",panel_style())
	cached_theme=result
	return result
static func icon(id: String) -> Texture2D:
	if id=="touch": return load("res://assets/ui/android_touch/action_buttons/touch_interact_normal.png")
	var group: String="controls_keys" if id.begins_with("key_") or id=="icon_mouse" else ("controls_playstation" if id.begins_with("ps_") else "controls_xbox")
	var path:=ROOT+group+"/"+id+".png"
	return texture(group+"/"+id+".png") if ResourceLoader.exists(path) else null
static func decorate_button(button: Button,small: bool=false) -> void:
	button.theme=theme()
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	if small:
		button.add_theme_font_size_override("font_size",18)
		for state in ["normal","hover","pressed","focus","hover_pressed"]:
			var image: String="hover" if state in ["focus","hover","hover_pressed"] else state
			button.add_theme_stylebox_override(state,sliced("buttons_blank/btn_small_"+image+".png",18,Vector4(18,10,18,10)))
static func divider() -> TextureRect:
	var image:=TextureRect.new()
	image.texture=texture("panels/divider_crimson.png")
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_SCALE
	image.custom_minimum_size.y=16
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return image
