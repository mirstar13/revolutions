extends WorldEnvironment
## Apply the local profile to the shared outdoor light and camera environment.

const Profile = preload("res://atmosphere_profile.gd")
const COURTYARD = preload("res://assets/district/courtyard_atmosphere.tres")
const COASTAL = preload("res://assets/district/coastal_atmosphere.tres")
const BLEND_SECONDS := 0.65

var sky := ProceduralSkyMaterial.new()
var baseline := Profile.new()
var target: Profile
var sunlight := DirectionalLight3D.new()
var blend_left := 0.0

func _ready() -> void:
    sunlight.rotation_degrees = Vector3(-58, -35, 0)
    add_child(sunlight)
    environment = Environment.new()
    environment.sky = Sky.new()
    environment.sky.sky_material = sky
    sky.sun_angle_max = 2.0
    sky.sky_curve = .28
    environment.background_mode = Environment.BG_SKY
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.fog_sky_affect = 0.0
    target = baseline
    _blend(1.0)

func follow(profile: Profile, delta: float) -> void:
    if target != profile:
        target = profile
        blend_left = BLEND_SECONDS
    if blend_left > 0.0:
        # A new target can interrupt a blend without resetting the current light.
        _blend(minf(delta / blend_left, 1.0))
        blend_left = maxf(blend_left - delta, 0.0)

func _blend(weight: float) -> void:
    sunlight.light_color = sunlight.light_color.lerp(target.daylight, weight)
    sunlight.light_energy = lerpf(sunlight.light_energy, target.daylight_energy, weight)
    environment.background_color = environment.background_color.lerp(target.background, weight)
    sky.sky_top_color = environment.background_color.darkened(.22)
    sky.sky_horizon_color = environment.background_color.lerp(Color("eee1c6"), .65)
    sky.ground_horizon_color = sky.sky_horizon_color
    environment.ambient_light_color = environment.ambient_light_color.lerp(target.ambient, weight)
    environment.ambient_light_energy = lerpf(environment.ambient_light_energy, target.ambient_energy, weight)
    environment.fog_light_color = environment.fog_light_color.lerp(target.fog_color, weight)
    environment.fog_density = lerpf(environment.fog_density, target.fog_density, weight)
    environment.fog_enabled = environment.fog_density > 0.0
