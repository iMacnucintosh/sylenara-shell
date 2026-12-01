.pragma library

// The blur brush of the capture preview (ShotPreview.qml). The capture is blurred lazily, by tiles, at half its
// resolution (a box blur in three passes, close to a gaussian some 22 px across), and a stroke is a row of round
// stamps of that blurred picture with a soft edge, each a CanvasImageData drawn over the capture. What it covers
// cannot be read back from the saved image.

const TILE = 64; // half-resolution pixels
const RADIUS = 5; // box radius per pass, half-resolution pixels
const MARGIN = 3 * RADIUS;

function create(pixels) {
    return {
        pixels: pixels,
        width: pixels.width,
        height: pixels.height,
        halfW: Math.ceil(pixels.width / 2),
        halfH: Math.ceil(pixels.height / 2),
        tiles: ({})
    };
}

function boxPass(a, w, h, r, horiz) {
    const out = new Float32Array(a.length);
    const n = horiz ? w : h;
    const m = horiz ? h : w;
    const step = horiz ? 3 : w * 3;
    const div = 2 * r + 1;
    for (let j = 0; j < m; j++) {
        const base = horiz ? j * w * 3 : j * 3;
        for (let ch = 0; ch < 3; ch++) {
            const o = base + ch;
            let sum = 0;
            for (let i = -r; i <= r; i++)
                sum += a[o + Math.max(0, Math.min(n - 1, i)) * step];
            for (let i = 0; i < n; i++) {
                out[o + i * step] = sum / div;
                sum += a[o + Math.min(n - 1, i + r + 1) * step] - a[o + Math.max(0, i - r) * step];
            }
        }
    }
    return out;
}

function tile(state, tx, ty) {
    const key = tx + "," + ty;
    const known = state.tiles[key];
    if (known)
        return known;
    const d = state.pixels.data;
    const fw = state.width;
    const fh = state.height;
    const W = TILE + 2 * MARGIN;
    let a = new Float32Array(W * W * 3);
    for (let yy = 0; yy < W; yy++) {
        const hy = Math.max(0, Math.min(state.halfH - 1, ty * TILE - MARGIN + yy));
        const y0 = hy * 2;
        const y1 = Math.min(fh - 1, y0 + 1);
        for (let xx = 0; xx < W; xx++) {
            const hx = Math.max(0, Math.min(state.halfW - 1, tx * TILE - MARGIN + xx));
            const x0 = hx * 2;
            const x1 = Math.min(fw - 1, x0 + 1);
            const i00 = (y0 * fw + x0) * 4;
            const i01 = (y0 * fw + x1) * 4;
            const i10 = (y1 * fw + x0) * 4;
            const i11 = (y1 * fw + x1) * 4;
            const o = (yy * W + xx) * 3;
            a[o] = (d[i00] + d[i01] + d[i10] + d[i11]) / 4;
            a[o + 1] = (d[i00 + 1] + d[i01 + 1] + d[i10 + 1] + d[i11 + 1]) / 4;
            a[o + 2] = (d[i00 + 2] + d[i01 + 2] + d[i10 + 2] + d[i11 + 2]) / 4;
        }
    }
    for (let p = 0; p < 3; p++) {
        a = boxPass(a, W, W, RADIUS, true);
        a = boxPass(a, W, W, RADIUS, false);
    }
    const inner = new Float32Array(TILE * TILE * 3);
    for (let y = 0; y < TILE; y++)
        for (let x = 0; x < TILE * 3; x++)
            inner[y * TILE * 3 + x] = a[((y + MARGIN) * W + MARGIN) * 3 + x];
    state.tiles[key] = inner;
    return inner;
}

// The blurred colour at half-resolution (hx, hy), into out[0..2]
function half(state, hx, hy, out) {
    const t = tile(state, Math.floor(hx / TILE), Math.floor(hy / TILE));
    const i = ((hy % TILE) * TILE + (hx % TILE)) * 3;
    out[0] = t[i];
    out[1] = t[i + 1];
    out[2] = t[i + 2];
}

// A round stamp of the blurred capture centred on (cx, cy), radius rad, in the capture's pixels:
// {x, y, img} to draw with ctx.drawImage(img, x, y), or null outside the capture
function stamp(state, ctx, cx, cy, rad) {
    const x0 = Math.max(0, Math.floor(cx - rad - 1));
    const y0 = Math.max(0, Math.floor(cy - rad - 1));
    const x1 = Math.min(state.width, Math.ceil(cx + rad + 1));
    const y1 = Math.min(state.height, Math.ceil(cy + rad + 1));
    const w = x1 - x0;
    const h = y1 - y0;
    if (w <= 0 || h <= 0)
        return null;
    const img = ctx.createImageData(w, h);
    const od = img.data;
    const c00 = [0, 0, 0], c01 = [0, 0, 0], c10 = [0, 0, 0], c11 = [0, 0, 0];
    for (let y = 0; y < h; y++) {
        const py = y0 + y + 0.5;
        const fy = Math.max(0, Math.min(state.halfH - 1, py / 2 - 0.5));
        const hy0 = Math.floor(fy);
        const hy1 = Math.min(state.halfH - 1, hy0 + 1);
        const ty = fy - hy0;
        for (let x = 0; x < w; x++) {
            const px = x0 + x + 0.5;
            const alpha = Math.max(0, Math.min(1, rad - Math.hypot(px - cx, py - cy) + 0.5));
            const o = (y * w + x) * 4;
            if (alpha <= 0) {
                od[o + 3] = 0;
                continue;
            }
            const fx = Math.max(0, Math.min(state.halfW - 1, px / 2 - 0.5));
            const hx0 = Math.floor(fx);
            const hx1 = Math.min(state.halfW - 1, hx0 + 1);
            const tx = fx - hx0;
            half(state, hx0, hy0, c00);
            half(state, hx1, hy0, c01);
            half(state, hx0, hy1, c10);
            half(state, hx1, hy1, c11);
            for (let ch = 0; ch < 3; ch++) {
                const top = c00[ch] + (c01[ch] - c00[ch]) * tx;
                const bottom = c10[ch] + (c11[ch] - c10[ch]) * tx;
                od[o + ch] = Math.round(top + (bottom - top) * ty);
            }
            od[o + 3] = Math.round(alpha * 255);
        }
    }
    return { x: x0, y: y0, img: img };
}
