extends RefCounted
## Public organization identity shared by yard signs and civic registries.

const NEUTRAL := Color("#a5aca6")

static func find(organizations: Array, id: int) -> Dictionary:
    for organization in organizations:
        if int(organization.id) == id:
            return organization
    return {}

static func tint(organization: Dictionary) -> Color:
    var rgb: Array = organization.get("appearance", {}).get("color_rgb", [])
    if rgb.size() == 3:
        return Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))
    return NEUTRAL

static func caption(organization: Dictionary, fallback: String) -> String:
    var title: String = organization.get("name", fallback)
    var emblem: String = organization.get("appearance", {}).get("emblem", "")
    return title if emblem.is_empty() else "%s  %s" % [emblem, title]
