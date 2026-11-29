#version 440

// Rain on the desktop. Mostly rain falling in front of the wallpaper, in layers of depth: far drops are
// thin, dim and many, near ones longer, softer and few, falling straight down. A few drops also
// sit on the glass and slide down slowly, each one a tiny lens that shows the wallpaper behind it. The
// wallpaper itself is left untouched between them. `intensity` (0.01..1) sets how much rain falls: at
// the low end a drop now and then, barely there; at the top, steady rain (MAX_RAIN).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;      // seconds
    float intensity; // 0..1
    vec2 size;       // the item in pixels (keeps drops round on any screen)
};

layout(binding = 1) uniform sampler2D source;

// The heaviest rain at 100 %: steady rain, never a downpour
const float MAX_RAIN = 0.6;
const float WIND = 0.0; // how much the rain leans (x per y): straight down

float hash(vec2 p) {
    p = fract(p * vec2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

// One layer of falling rain. `g` is in screen heights. Each column holds drops at random heights moving
// down at the layer's speed; a drop is a streak (motion blur), thin in the distance, wider up close.
float rainLayer(vec2 g, float t, float columns, float speed, float len, float width, float density, float seed) {
    // Lean with the wind: follow the slanted line the drops travel along
    vec2 p = vec2(g.x + g.y * WIND, g.y);
    float col = floor(p.x * columns);
    float colSeed = hash(vec2(col, seed));
    // Drops in this column: a repeating track, each column offset and at its own pace
    float y = p.y - t * speed * (0.85 + colSeed * 0.3) + colSeed * 10.0;
    float spacing = len * (2.5 + 6.0 * (1.0 - density));
    float cell = floor(y / spacing);
    float on = step(hash(vec2(col, cell + seed)), density);
    float along = fract(y / spacing) * spacing; // distance below the head of the streak
    float x = fract(p.x * columns) - 0.5 - (hash(vec2(cell, col)) - 0.5) * 0.6;
    float across = smoothstep(width, 0.0, abs(x));
    // Bright head at the bottom, fading tail above it
    float streak = smoothstep(len, 0.0, spacing - along) * smoothstep(0.0, len * 0.08, spacing - along);
    return across * streak * on;
}

// A few drops on the glass, sliding down slowly and steadily (never jumping back up). They bend the
// wallpaper behind them like a lens. xy: refraction, z: coverage.
vec3 glassDrops(vec2 g, float t) {
    float cellW = 0.14, cellH = 0.4;
    float column = floor(g.x / cellW);
    float speed = 0.006 + hash(vec2(column, 3.0)) * 0.012;
    vec2 st = vec2(g.x / cellW, g.y / cellH - t * speed);
    vec2 id = floor(st);
    vec2 f = fract(st) - 0.5;
    float seed = hash(id);
    if (seed > 0.25 * intensity * MAX_RAIN)
        return vec3(0.0);
    float r = 0.005 + fract(seed * 3.7) * 0.007;
    float rx = r / cellW, ry = r / cellH;
    vec2 pos = (vec2(fract(seed * 71.3), fract(seed * 13.7)) - 0.5) * vec2(1.0 - 2.0 * rx - 0.1, 1.0 - 2.0 * ry - 0.1);
    vec2 p = (f - pos) * vec2(cellW, cellH) / r;
    p.y /= p.y > 0.0 ? 1.12 : 0.95;
    float d = length(p);
    float cover = smoothstep(1.0, 0.82, d);
    return vec3(p * cover, cover);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = size.x / max(size.y, 1.0);
    vec2 g = vec2(uv.x * aspect, uv.y);
    float k = clamp(intensity, 0.0, 1.0) * MAX_RAIN;

    // The drops on the glass: a sharp, refracted view through them, nothing between them
    vec3 drop = glassDrops(g, time);
    vec2 n = drop.xy / max(drop.z, 0.001);
    vec3 colour = texture(source, uv).rgb;
    if (drop.z > 0.0) {
        vec3 through = texture(source, uv - drop.xy * vec2(1.0 / aspect, 1.0) * 0.012).rgb;
        through *= 1.0 - 0.15 * smoothstep(0.6, 1.0, length(n)) * smoothstep(0.3, -0.6, n.y);
        through += vec3(0.12) * smoothstep(0.25, 0.05, length(n - vec2(-0.3, -0.4)));
        colour = mix(colour, through, drop.z * 0.85);
    }

    // The rain falling outside: far (many, thin, dim), middle, near (few, long, soft)
    float rain = 0.0;
    // How many drops grows with the intensity from almost none; how bright they are, a little too
    rain += rainLayer(g, time, 260.0, 0.9, 0.05, 0.10, 0.95 * k, 1.0) * 0.4;
    rain += rainLayer(g, time, 140.0, 1.2, 0.08, 0.12, 0.8 * k, 2.0) * 0.55;
    rain += rainLayer(g, time, 60.0, 1.6, 0.13, 0.16, 0.48 * pow(k, 1.4), 3.0) * 0.65;
    rain *= 0.55 + 0.45 * k;

    // Rain catches the light: brighter over dark parts of the wallpaper, softer over bright ones
    float lum = dot(colour, vec3(0.299, 0.587, 0.114));
    vec3 rainColour = mix(vec3(0.82, 0.86, 0.9), vec3(0.95), lum);
    colour = mix(colour, rainColour, clamp(rain * (0.65 - 0.3 * lum), 0.0, 1.0));

    fragColor = vec4(colour, 1.0) * qt_Opacity;
}
