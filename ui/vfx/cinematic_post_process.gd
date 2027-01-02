class_name CinematicPostProcess
extends CanvasLayer
## Controla pós-processamento em tela cheia (camada 1: acima da cena 3D e Viewmodel, abaixo do HUD):
## Requisito 8 (Redução de Ruído Bilateral), Requisito 23 (Flare Anamórfico) e Requisito 24 (Grão de Filme).

const POST_SHADER: Shader = preload("res://shaders/post_process_cinematic.gdshader")

var enabled: bool = true
var denoiser_enabled: bool = true
var anamorphic_flare_enabled: bool = true
var film_grain_enabled: bool = true

var _overlay: ColorRect = null
var _mat: ShaderMaterial = null


func _ready() -> void:
	layer = 1
	_overlay = ColorRect.new()
	_overlay.name = "CinematicOverlay"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.color = Color(1.0, 1.0, 1.0, 1.0)

	_mat = ShaderMaterial.new()
	_mat.shader = POST_SHADER
	var mobile := OS.has_feature("mobile")
	_mat.set_shader_parameter("enable_denoiser", denoiser_enabled)
	_mat.set_shader_parameter("denoiser_strength", 0.24 if mobile else 0.34)
	_mat.set_shader_parameter("enable_anamorphic_flare", anamorphic_flare_enabled)
	_mat.set_shader_parameter("flare_samples", 3 if mobile else 6)
	_mat.set_shader_parameter("flare_intensity", 0.34 if mobile else 0.44)
	_mat.set_shader_parameter("enable_film_grain", film_grain_enabled)
	_mat.set_shader_parameter("film_grain_intensity", 0.020 if mobile else 0.028)

	_overlay.material = _mat
	add_child(_overlay)

	if EventBus.has_signal("cinematic_fx_toggled"):
		EventBus.cinematic_fx_toggled.connect(set_fx_enabled)


func set_fx_enabled(is_on: bool) -> void:
	enabled = is_on
	if _overlay != null:
		_overlay.visible = enabled


func get_shader_material() -> ShaderMaterial:
	return _mat
