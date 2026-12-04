#version 440

// Weather on the desktop, drawn over the wallpaper (modules/background/DesktopEffect.qml). One shader for
// every effect, picked by `mode`, so rain and storm share the rain:
//   1 rain   rain falling straight down in layers of depth, a few drops sliding down the glass
//   2 storm  heavier rain, a darker sky and flashes of lightning (`lightning` sets how often)
//   3 snow   flakes in five layers of depth carried by the wind (drifts and gusts), the near ones big
//            and out of focus, lit by the scene, in a faint cold haze
//   4 fog    banks of mist around the horizon and low over the ground, over a light haze
//   5 sun    sunlight shining into the camera from the top corner: warm glow, soft rays and lens flare
// The wallpaper keeps its sharpness: every effect adds to it, none blurs it. `intensity` (0.01..1) goes
// from barely there to the strongest each effect allows.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;      // seconds
    float intensity; // 0..1
    vec2 size;       // the item in pixels (keeps things round on any screen)
    float mode;      // which effect (see above)
    float lightning; // storm: how often lightning strikes, 0..1
    float fade;      // 0 the plain wallpaper .. 1 the whole effect (fading in and out)
};

layout(binding = 1) uniform sampler2D source;

// The heaviest rain at 100 %: steady rain, never a downpour (a storm goes further)
const float MAX_RAIN = 0.6;

float hash(vec2 p) {
    p = fract(p * vec2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * noise(p);
        p = p * 2.03 + 17.1;
        a *= 0.5;
    }
    return v;
}

float luminance(vec3 c) {
    return dot(c, vec3(0.299, 0.587, 0.114));
}

// ── Rain ────────────────────────────────────────────────────────────────────────────────────────────

// One layer of falling rain. `g` is in screen heights. Each column holds drops at random heights moving
// down at the layer's speed; a drop is a streak (motion blur), thin in the distance, wider up close.
float rainLayer(vec2 g, float t, float columns, float speed, float len, float width, float density, float seed) {
    float col = floor(g.x * columns);
    float colSeed = hash(vec2(col, seed));
    float y = g.y - t * speed * (0.85 + colSeed * 0.3) + colSeed * 10.0;
    float spacing = len * (2.5 + 6.0 * (1.0 - density));
    float cell = floor(y / spacing);
    float on = step(hash(vec2(col, cell + seed)), density);
    float along = fract(y / spacing) * spacing;
    float x = fract(g.x * columns) - 0.5 - (hash(vec2(cell, col)) - 0.5) * 0.6;
    float across = smoothstep(width, 0.0, abs(x));
    // Bright head at the bottom, fading tail above it
    float streak = smoothstep(len, 0.0, spacing - along) * smoothstep(0.0, len * 0.08, spacing - along);
    return across * streak * on;
}

// A few drops on the glass, sliding down slowly and steadily. xy: refraction, z: coverage.
vec3 glassDrops(vec2 g, float t, float k) {
    float cellW = 0.14, cellH = 0.4;
    float column = floor(g.x / cellW);
    float speed = 0.006 + hash(vec2(column, 3.0)) * 0.012;
    vec2 st = vec2(g.x / cellW, g.y / cellH - t * speed);
    vec2 id = floor(st);
    vec2 f = fract(st) - 0.5;
    float seed = hash(id);
    if (seed > 0.25 * k)
        return vec3(0.0);
    float r = 0.005 + fract(seed * 3.7) * 0.007;
    float rx = r / cellW, ry = r / cellH;
    vec2 pos = (vec2(fract(seed * 71.3), fract(seed * 13.7)) - 0.5) * vec2(1.0 - 2.0 * rx - 0.1, 1.0 - 2.0 * ry - 0.1);
    vec2 p = (f - pos) * vec2(cellW, cellH) / r;
    p.y /= p.y > 0.0 ? 1.12 : 0.95;
    float cover = smoothstep(1.0, 0.82, length(p));
    return vec3(p * cover, cover);
}

vec3 rain(vec3 colour, vec2 uv, vec2 g, float aspect, float k) {
    vec3 drop = glassDrops(g, time, k);
    if (drop.z > 0.0) {
        vec2 n = drop.xy / drop.z;
        vec3 through = texture(source, uv - drop.xy * vec2(1.0 / aspect, 1.0) * 0.012).rgb;
        through *= 1.0 - 0.15 * smoothstep(0.6, 1.0, length(n)) * smoothstep(0.3, -0.6, n.y);
        through += vec3(0.12) * smoothstep(0.25, 0.05, length(n - vec2(-0.3, -0.4)));
        colour = mix(colour, through, drop.z * 0.85);
    }
    float r = 0.0;
    r += rainLayer(g, time, 260.0, 0.9, 0.05, 0.10, 0.95 * k, 1.0) * 0.4;
    r += rainLayer(g, time, 140.0, 1.2, 0.08, 0.12, 0.8 * k, 2.0) * 0.55;
    r += rainLayer(g, time, 60.0, 1.6, 0.13, 0.16, 0.48 * pow(k, 1.4), 3.0) * 0.65;
    r *= 0.55 + 0.45 * k;
    // Rain catches the light: brighter over dark parts of the wallpaper, softer over bright ones
    float lum = luminance(colour);
    return mix(colour, mix(vec3(0.82, 0.86, 0.9), vec3(0.95), lum), clamp(r * (0.65 - 0.3 * lum), 0.0, 1.0));
}

// ── Storm ───────────────────────────────────────────────────────────────────────────────────────────

// Lightning: time is cut in windows, and some of them hold one strike at a random moment. `often` (0..1)
// shortens the windows and fills more of them: from a strike every minute or so to one every few seconds.
// No two strikes are alike: near (bright, lighting a narrower part of the sky) or far (dim and diffuse),
// coming from anywhere along the top, one to four flickers with uneven gaps, white, bluish or violet.
// Returns the light to add at this point.
vec3 lightningLight(vec2 uv, float aspect, float t, float often) {
    float span = mix(60.0, 5.0, often);
    float window = floor(t / span);
    if (hash(vec2(window, 5.0)) > mix(0.35, 0.95, often))
        return vec3(0.0);
    float at = window * span + 0.5 + hash(vec2(window, 9.0)) * (span - 2.0);
    float d = t - at;
    if (d < 0.0 || d > 1.6)
        return vec3(0.0);

    float near = hash(vec2(window, 11.0));
    float strength = mix(0.45, 1.3, near * near);
    // Where it strikes, along the top, and how wide its light spreads (far ones light the whole sky)
    vec2 origin = vec2(mix(0.1, 0.9, hash(vec2(window, 13.0))) * aspect, -0.15);
    float spread = mix(1.4, 0.55, near);
    float reach = exp(-pow(length(vec2(uv.x * aspect, uv.y) - origin) / spread, 2.0));
    float sky = mix(1.0, 0.4, uv.y); // the sky lights more than the ground
    float place = mix(0.35, 1.0, reach) * sky;

    // One to four flickers, each a little weaker, with uneven gaps between them
    int flickers = 1 + int(hash(vec2(window, 17.0)) * 4.0);
    float light = 0.0;
    float start = 0.0;
    float amp = 1.0;
    for (int i = 0; i < 4; i++) {
        if (i >= flickers)
            break;
        float since = d - start;
        if (since >= 0.0)
            light = max(light, amp * exp(-since * mix(14.0, 7.0, hash(vec2(window, 19.0 + float(i))))));
        start += 0.05 + hash(vec2(window, 23.0 + float(i))) * 0.22;
        amp *= 0.55 + hash(vec2(window, 29.0 + float(i))) * 0.4;
    }

    float tint = hash(vec2(window, 31.0));
    vec3 colour = tint < 0.5 ? vec3(0.95, 0.96, 1.0) : (tint < 0.8 ? vec3(0.8, 0.88, 1.0) : vec3(0.86, 0.8, 1.0));
    return colour * light * strength * place;
}

vec3 storm(vec3 colour, vec2 uv, vec2 g, float aspect, float k) {
    colour *= 1.0 - 0.28 * k; // a darker sky
    colour = rain(colour, uv, g, aspect, mix(0.3, 1.0, k));
    return colour + lightningLight(uv, aspect, time, clamp(lightning, 0.0, 1.0)) * (0.9 + 0.6 * k);
}

// ── Snow ────────────────────────────────────────────────────────────────────────────────────────────

// How far the wind has pushed the snow sideways at time t, in screen heights: slow drifts one way and the
// other, and now and then a gust that leans everything for a few seconds before it dies down
float windDrift(float t) {
    float drift = (noise(vec2(t * 0.045, 1.7)) - 0.5) * 0.9 + (noise(vec2(t * 0.11, 4.2)) - 0.5) * 0.3;
    float gustNoise = noise(vec2(t * 0.06, 9.3));
    float gust = smoothstep(0.62, 0.9, gustNoise) * (noise(vec2(floor(t * 0.06), 2.1)) > 0.5 ? 1.0 : -1.0);
    return drift + gust * 0.6 * (gustNoise - 0.55);
}

// One layer of flakes. Cells scroll down at the layer's speed (each column at its own pace) and sideways
// with the wind (more for near layers: parallax); in each cell at most one flake, of its own size, wandering
// on the air. xy unused, z: coverage, w: how soft its edge is (near flakes are out of focus).
float snowLayer(vec2 g, float t, float scale, float speed, float radius, float soft, float density, float parallax, float seed) {
    vec2 st = g * scale;
    st.x -= windDrift(t + seed * 3.0) * parallax * scale;
    float column = floor(st.x);
    st.y -= t * speed * scale * (0.8 + 0.4 * hash(vec2(column, seed)));
    vec2 id = floor(st);
    float n = hash(id + seed);
    if (n > density)
        return 0.0;
    vec2 f = fract(st) - 0.5;
    // Its own place in the cell, and a slow wander on the air (not a pendulum)
    vec2 pos = (vec2(hash(id + seed + 1.3), hash(id + seed + 2.9)) - 0.5) * 0.45;
    pos += (vec2(noise(vec2(t * 0.35, n * 40.0)), noise(vec2(n * 40.0, t * 0.3 + 5.0))) - 0.5) * 0.3;
    // Mostly small, now and then a big one
    float r = radius * mix(0.55, 1.7, pow(hash(id + seed + 4.4), 3.0));
    return smoothstep(r, r * (1.0 - soft), length(f - pos));
}

vec3 snow(vec3 colour, vec2 g, float k) {
    // Snowy air: a faint cold veil that lowers the contrast, more with heavier snow
    float lum = luminance(colour);
    colour = mix(colour, vec3(lum) * 0.55 + vec3(0.36, 0.38, 0.42), 0.16 * k);

    float s = 0.0;
    // far: tiny, sharp, slow, many  →  near: big, out of focus, fast, few
    s += snowLayer(g, time, 46.0, 0.035, 0.07, 0.5, 0.9 * k, 0.4, 1.0) * 0.45;
    s += snowLayer(g, time, 30.0, 0.05, 0.08, 0.55, 0.8 * k, 0.6, 2.0) * 0.6;
    s += snowLayer(g, time, 19.0, 0.075, 0.09, 0.6, 0.65 * k, 0.8, 3.0) * 0.75;
    s += snowLayer(g, time, 11.0, 0.11, 0.09, 0.75, 0.45 * k, 1.0, 4.0) * 0.7;
    s += snowLayer(g, time, 5.0, 0.18, 0.11, 0.95, 0.22 * k, 1.3, 5.0) * 0.5;
    s = clamp(s, 0.0, 1.0);

    // Flakes take the light of the scene: brighter over dark parts, a touch of the wallpaper's own colour
    vec3 flake = mix(vec3(0.95, 0.97, 1.0), clamp(colour * 1.5 + 0.35, 0.0, 1.0), 0.18);
    return mix(colour, flake, s * (0.8 + 0.2 * (1.0 - lum)));
}

// ── Fog ─────────────────────────────────────────────────────────────────────────────────────────────

// Fog in banks: clouds of mist with a shape, lying around the horizon and low over the ground (or water),
// drifting at two depths and opening in slow clearings, over a light haze that only softens the distance.
// The wallpaper keeps its full resolution (no blur: lower mip levels looked pixelated); the mist hides it
// by covering it with the pale colour of the scene's light, glowing around bright parts.
vec3 fog(vec3 colour, vec2 uv, vec2 g, float k) {
    // Where the banks lie: a band around the horizon and a layer low over the ground
    float horizon = exp(-pow((uv.y - 0.58) / 0.22, 2.0));
    float ground = smoothstep(0.6, 0.95, uv.y) * 0.8;
    float place = max(horizon, ground);

    // Their shape: big soft clouds stretched sideways, two layers at their own pace, and clearings
    vec2 drift = vec2(time * 0.01, 0.0);
    float far = fbm(vec2(g.x * 0.55, g.y * 1.7) + drift + 3.0);
    float near = fbm(vec2(g.x * 1.1, g.y * 2.8) - drift * 2.2 + vec2(0.0, time * 0.004) + 11.0);
    float clouds = smoothstep(0.32, 0.7, far * 0.65 + near * 0.45);
    float clearing = smoothstep(0.2, 0.7, noise(vec2(g.x * 0.3 + time * 0.005, g.y * 0.5 + 2.0)));
    float banks = clouds * mix(0.5, 1.0, clearing) * place;

    // A light haze everywhere (the distance), the banks on top of it. Twice the range of the other effects:
    // 50 % is a clear fog already, 100 % hides most of the picture
    float f = k * 2.0;
    float haze = f * 0.18 * mix(0.6, 1.0, horizon);
    float amount = clamp(haze + f * 1.15 * banks, 0.0, 0.96);

    // The colour of the scene's light, made pale, and a glow around its bright parts
    vec3 ambient = textureLod(source, uv, 7.0).rgb;
    vec3 tone = mix(ambient, vec3(luminance(ambient)), 0.45) * 0.45 + vec3(0.52);
    vec3 glow = textureLod(source, uv, 6.0).rgb;
    float bright = smoothstep(0.45, 0.95, luminance(glow));

    // What the mist covers drains a little of its colour before it is covered
    colour = mix(colour, vec3(luminance(colour)), amount * 0.3);
    return mix(colour, tone, amount) + glow * bright * amount * 0.2;
}

// ── Sun ─────────────────────────────────────────────────────────────────────────────────────────────

// One reflection of the sun inside the lens: a translucent disc on the line from the sun through the
// centre of the screen, brighter at its rim, with a slight rainbow edge (glass splits the light)
vec3 ghost(vec2 g, vec2 at, float radius, vec3 tint) {
    float d = length(g - at) / radius;
    float disc = smoothstep(1.0, 0.82, d);
    float rim = smoothstep(0.72, 0.96, d) * disc;
    vec3 rainbow = vec3(smoothstep(0.9, 1.0, d), smoothstep(0.85, 0.95, d) * (1.0 - smoothstep(0.97, 1.0, d)), 1.0 - smoothstep(0.8, 0.9, d)) * disc;
    return tint * (disc * 0.35 + rim * 0.65) + rainbow * 0.08;
}

// Sunlight shining into the camera, as in a photo taken against the sun: the sun just outside the top right
// corner with a wide warm glow, a faint iridescent ring around it, soft rays, and the lens reflections
// strung from the sun through the middle of the screen. The sun sways very slowly, and the reflections
// follow, like turning the camera a little.
vec3 sun(vec3 colour, vec2 uv, vec2 g, float aspect, float k) {
    vec2 centre = vec2(aspect * 0.5, 0.5);
    vec2 origin = vec2(aspect * (0.84 + 0.03 * sin(time * 0.05)), -0.12 + 0.03 * sin(time * 0.037 + 1.3));
    vec2 d = g - origin;
    float dist = length(d);
    float angle = atan(d.y, d.x);
    vec3 warm = vec3(1.0, 0.84, 0.6);

    // A warmer picture
    colour = mix(colour, colour * vec3(1.06, 1.0, 0.9), 0.6 * k);

    // Wide glow, soft rays and the faint ring around the sun
    float glow = pow(smoothstep(1.4, 0.0, dist), 1.6);
    float rays = (0.65 + 0.2 * sin(angle * 7.0 + time * 0.03) + 0.15 * sin(angle * 13.0 - time * 0.02)) * smoothstep(1.6, 0.0, dist);
    float ringD = abs(dist - 0.42);
    vec3 ring = vec3(smoothstep(0.05, 0.0, ringD - 0.01), smoothstep(0.05, 0.0, ringD), smoothstep(0.05, 0.0, ringD + 0.01)) * 0.07;
    vec3 light = warm * (glow * 0.5 + rays * 0.12) + ring;

    // The lens reflections along the line sun → centre → beyond
    vec2 axis = centre - origin;
    vec3 flare = vec3(0.0);
    flare += ghost(g, origin + axis * 0.55, 0.05, vec3(1.0, 0.78, 0.45));
    flare += ghost(g, origin + axis * 0.85, 0.022, vec3(0.75, 1.0, 0.7));
    flare += ghost(g, origin + axis * 1.25, 0.09, vec3(0.7, 0.75, 1.0));
    flare += ghost(g, origin + axis * 1.45, 0.035, vec3(1.0, 0.7, 0.9));
    flare += ghost(g, origin + axis * 1.8, 0.14, vec3(0.95, 0.85, 0.6));
    light += flare * 0.22;

    // Added as light (screen blend), never darkening or washing out the picture
    light *= k;
    return 1.0 - (1.0 - colour) * (1.0 - clamp(light, 0.0, 1.0));
}

void main() {
    vec2 uv = qt_TexCoord0;
    float aspect = size.x / max(size.y, 1.0);
    vec2 g = vec2(uv.x * aspect, uv.y); // one unit = the screen height
    float k = clamp(intensity, 0.0, 1.0);
    vec3 plain = texture(source, uv).rgb;
    vec3 colour = plain;

    if (mode < 1.5)
        colour = rain(colour, uv, g, aspect, k * MAX_RAIN);
    else if (mode < 2.5)
        colour = storm(colour, uv, g, aspect, k);
    else if (mode < 3.5)
        colour = snow(colour, g, k);
    else if (mode < 4.5)
        colour = fog(colour, uv, g, k);
    else
        colour = sun(colour, uv, g, aspect, k);

    // Fading: towards the plain wallpaper (lowering the layer's opacity would show black: the wallpaper
    // under it is hidden)
    fragColor = vec4(mix(plain, colour, clamp(fade, 0.0, 1.0)), 1.0) * qt_Opacity;
}
