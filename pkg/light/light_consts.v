module light

// Bevy's `light_consts`: approximate lumens per lamp watt (`lumens`) and
// illuminance in lux for common situations (`lux`).

// lumens_per_led_watts is the lumens a typical LED light makes per watt.
pub const lumens_per_led_watts = f32(90.0)
// lumens_per_incandescent_watts is the lumens a typical incandescent light makes per watt.
pub const lumens_per_incandescent_watts = f32(13.8)
// lumens_per_halogen_watts is the lumens a typical halogen light makes per watt.
pub const lumens_per_halogen_watts = f32(19.8)
// lumens_very_large_cinema_light registers brightly at Bevy's default exposure.
pub const lumens_very_large_cinema_light = f32(1_000_000.0)

// lux_moonless_night is a moonless, overcast night sky (starlight).
pub const lux_moonless_night = f32(0.0001)
// lux_full_moon_night is a full moon on a clear night.
pub const lux_full_moon_night = f32(0.05)
// lux_civil_twilight is the dark limit of civil twilight under a clear sky.
pub const lux_civil_twilight = f32(3.4)
// lux_living_room is family living room lighting.
pub const lux_living_room = f32(50)
// lux_hallway is an office building's hallway lighting.
pub const lux_hallway = f32(80)
// lux_dark_overcast_day is a very dark overcast day.
pub const lux_dark_overcast_day = f32(100)
// lux_office is an office.
pub const lux_office = f32(320)
// lux_clear_sunrise is sunrise or sunset on a clear day.
pub const lux_clear_sunrise = f32(400)
// lux_overcast_day is an overcast day; typical TV studio lighting.
pub const lux_overcast_day = f32(1000)
// lux_ambient_daylight is ambient daylight (not direct sunlight), the
// default for `DirectionalLight`.
pub const lux_ambient_daylight = f32(10_000)
// lux_full_daylight is full daylight (not direct sun).
pub const lux_full_daylight = f32(20_000)
// lux_direct_sunlight is direct sunlight.
pub const lux_direct_sunlight = f32(100_000)
// lux_raw_sunlight is sunlight not filtered by the atmosphere.
pub const lux_raw_sunlight = f32(130_000)
