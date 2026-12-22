class_name ContactShadow3D
extends RefCounted

## Ultra-lightweight radial contact shadow ("blob shadow") generator.
## Shares a single 64x64 procedural alpha texture, material, and 1x1 QuadMesh
## across all units and environment MultiMesh shadows (zero shadow-map cost).

const TEXTURE_SIZE: int = 64
const SHADOW_COLOR: Color = Color(0.03, 0.045, 0.035, 1.0)

static var _shared_texture: ImageTexture = null
static var _shared_material: StandardMaterial3D = null
static var _shared_quad_mesh: QuadMesh = null


static func get_shadow_material() -> StandardMaterial3D:
	if _shared_material == null:
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		mat.albedo_color = SHADOW_COLOR
		mat.albedo_texture = get_shadow_texture()
		mat.render_priority = -1
		_shared_material = mat
	return _shared_material


static func get_shadow_mesh() -> QuadMesh:
	if _shared_quad_mesh == null:
		var quad: QuadMesh = QuadMesh.new()
		quad.orientation = PlaneMesh.FACE_Y
		quad.size = Vector2(1.0, 1.0)
		_shared_quad_mesh = quad
	return _shared_quad_mesh


static func get_shadow_texture() -> ImageTexture:
	if _shared_texture != null:
		return _shared_texture

	var img: Image = Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var half: float = float(TEXTURE_SIZE - 1) * 0.5
	for y: int in range(TEXTURE_SIZE):
		for x: int in range(TEXTURE_SIZE):
			var nx: float = (float(x) - half) / half
			var ny: float = (float(y) - half) / half
			var dist: float = sqrt(nx * nx + ny * ny)
			var falloff: float = clampf(1.0 - dist, 0.0, 1.0)
			# Soft realistic penumbra curve (darker core, smooth feathered edge)
			var alpha: float = pow(falloff, 1.85) * 0.52
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))

	_shared_texture = ImageTexture.create_from_image(img)
	return _shared_texture


static func create_shadow_instance(width_x: float, length_z: float, y_offset: float = 0.04) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ContactShadow"
	mi.mesh = get_shadow_mesh()
	mi.material_override = get_shadow_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(width_x, 1.0, length_z)
	mi.position = Vector3(0.0, y_offset, 0.0)
	return mi
