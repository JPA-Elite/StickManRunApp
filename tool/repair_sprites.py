"""Repair cut limbs on the original stickman sprites.

The original attack/run frames were sliced from a sheet, so a few frames
have a limb (back foot, front fist, trailing toe) chopped off at a straight
edge.  This script grafts the missing piece from a complete frame of the
same animation (same character, same style) and blends it in.

Run with:  python tool/repair_sprites.py
It reads and writes assets/sprites/stickman_*.png in place.
"""
import numpy as np
from PIL import Image
from scipy import ndimage

SPR = 'assets/sprites/'
OUT = 'tmp_old/repaired/'


_CACHE = {}


def load(name):
    """Load the pristine frame from git HEAD so the script is re-runnable.

    Falls back to the working file if git is not available.
    """
    if name in _CACHE:
        return _CACHE[name].copy()
    try:
        import io
        import subprocess
        raw = subprocess.check_output(
            ['git', 'show', 'HEAD:' + SPR + name + '.png'])
        im = Image.open(io.BytesIO(raw)).convert('RGBA')
    except Exception:
        im = Image.open(SPR + name + '.png').convert('RGBA')
    arr = np.asarray(im).astype(np.float64) / 255.0
    _CACHE[name] = arr
    return arr.copy()


def save_sprite(rgba, name):
    """Write the repaired frame back to assets/sprites."""
    im = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), 'RGBA')
    im.save(SPR + name + '.png')


def save_preview(rgba, name, box=None, scale=3, tag=''):
    """Checker background preview for visual checks."""
    import os
    os.makedirs(OUT, exist_ok=True)
    im = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), 'RGBA')
    im.save(OUT + 'cur_' + name + '.png')
    bg = Image.new('RGBA', im.size, (150, 158, 170, 255))
    bg.alpha_composite(im)
    out = bg.convert('RGB')
    if box is not None:
        out = out.crop(box)
    if scale != 1:
        out = out.resize((out.width * scale, out.height * scale), Image.NEAREST)
    out.save(OUT + name + tag + '.png')


def connected_piece(donor, anchor, udir, seed, s_low=-400.0, s_high=46.0, t_half=58.0,
                    ring_r=18.0, s_ring_max=8.0):
    """Opaque pixels connected to `seed` inside a strip along the limb axis."""
    from collections import deque
    H, W = donor.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    rx = xx - anchor[0]
    ry = yy - anchor[1]
    s = rx * udir[0] + ry * udir[1]
    t = -rx * udir[1] + ry * udir[0]
    allowed = (s >= s_low) & (s <= s_high) & (np.abs(t) <= t_half) & (donor[..., 3] > 0.05)
    keep = np.zeros((H, W), bool)
    sy, sx = int(round(seed[1])), int(round(seed[0]))
    if not allowed[sy, sx]:
        # find nearest allowed pixel
        ys, xs = np.where(allowed)
        i = np.argmin((xs - seed[0]) ** 2 + (ys - seed[1]) ** 2)
        sy, sx = int(ys[i]), int(xs[i])
    dq = deque([(sx, sy)])
    keep[sy, sx] = True
    while dq:
        x, y = dq.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < W and 0 <= ny < H and allowed[ny, nx] and not keep[ny, nx]:
                keep[ny, nx] = True
                dq.append((nx, ny))
    # include the soft edge of the piece (anti-aliased outline pixels)
    body_piece = ndimage.binary_dilation(keep, iterations=2)
    keep = body_piece
    # Also keep the sticker ring that wraps the grafted end: opaque pixels
    # within ring_r of the limb body, limited to the s-range past s_ring_max
    # (near the cut) so neighbouring parts of the donor are still dropped.
    if ring_r > 0:
        dist = ndimage.distance_transform_edt(~body_piece)
        near = (dist <= ring_r) & (donor[..., 3] > 0.05) & (s <= s_ring_max)
        keep = body_piece | near
    return keep


def sample(img, xs, ys):
    """Bilinear sample of a premultiplied float RGBA image at (xs, ys)."""
    a = img[..., 3]
    out = np.zeros(xs.shape + (4,))
    for c in range(4):
        out[..., c] = ndimage.map_coordinates(img[..., c], [ys, xs], order=1, mode='constant', cval=0.0)
    return out


def graft(target, donor, anchor_d, dir_d, anchor_t, dir_t, scale=1.0,
          s_max=60.0, feather=28.0, t_max=52.0, s_min=-200.0, t_feather=6.0,
          scale_s=1.0, scale_t=1.0, t_max_end=None, connect_seed=None,
          donor_keep=None):
    """Paste a donor limb piece onto the target.

    anchor_d / dir_d: a point on the donor limb axis and the unit direction
                      pointing from the foot/end toward the body.
    anchor_t / dir_t: the matching point/direction on the target limb.
    scale: uniform donor->target scale (scale_s along the limb, scale_t
           across it, multiplied by scale).
    s_max: donor coordinate (px along dir_d from the anchor) where the patch
           fades out; feather: fade length; t_max: half width of the patch.
    """
    H, W = target.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    dx = xx - anchor_t[0]
    dy = yy - anchor_t[1]
    ang = np.arctan2(dir_t[1], dir_t[0]) - np.arctan2(dir_d[1], dir_d[0])
    ca, sa = np.cos(-ang), np.sin(-ang)
    # rotate into the donor axis frame, then un-scale along/across the limb
    ux, uy = dir_d
    rx0 = ca * dx - sa * dy
    ry0 = sa * dx + ca * dy
    s_coord = (rx0 * ux + ry0 * uy) / (scale * scale_s)
    t_coord = (-rx0 * uy + ry0 * ux) / (scale * scale_t)
    sx = anchor_d[0] + s_coord * ux - t_coord * uy
    sy = anchor_d[1] + s_coord * uy + t_coord * ux
    # sample premultiplied so soft edges do not pick up dark fringes
    pa = donor[..., 3:4]
    pm = np.concatenate([donor[..., :3] * pa, pa], axis=-1)
    src_pm = sample(pm, sx, sy)
    src = np.empty_like(src_pm)
    src[..., 3] = src_pm[..., 3]
    src[..., :3] = np.where(src_pm[..., 3:4] > 1e-4,
                            src_pm[..., :3] / np.maximum(src_pm[..., 3:4], 1e-4), 0.0)
    if donor_keep is not None:
        # Restrict the donor to the region connected to the seed point (drops
        # neighbouring limbs that happen to sit inside the patch rectangle).
        keep = donor_keep(donor, anchor_d, dir_d, connect_seed)
        pick = keep[np.clip(np.rint(sy).astype(int), 0, donor.shape[0] - 1),
                    np.clip(np.rint(sx).astype(int), 0, donor.shape[1] - 1)]
        src = src * pick[..., None]
    w_s = np.clip((s_max - s_coord) / max(feather, 1e-6), 0.0, 1.0)
    w_s = w_s * w_s * (3 - 2 * w_s)
    # Half width may differ at the limb end (fist/shoe) and along the limb.
    if t_max_end is None:
        t_max_end = t_max
    blend = np.clip(s_coord / 8.0, 0.0, 1.0)
    blend = blend * blend * (3 - 2 * blend)
    t_lim = t_max_end + (t_max - t_max_end) * blend
    w_t = np.clip((t_lim - np.abs(t_coord)) / max(t_feather, 1e-6), 0.0, 1.0)
    w_t = w_t * w_t * (3 - 2 * w_t)
    w_b = np.clip((s_coord - s_min) / max(feather, 1e-6), 0.0, 1.0)
    w = w_s * w_t * w_b * src[..., 3]
    # composite donor over target (straight alpha)
    out = target.copy()
    da = src[..., 3]
    col = np.where(da[..., None] > 1e-4, src[..., :3] / np.maximum(da[..., None], 1e-4), 0.0)
    a = w
    out[..., :3] = target[..., :3] * (1 - a[..., None]) + col * a[..., None]
    out[..., 3] = target[..., 3] * (1 - a) + a
    return np.clip(out, 0, 1)


def run_color(img, side, cut, ya, yb):
    """Median colour of a cut effect piece just inside the cut face."""
    xs = range(cut + 1, cut + 6) if side == 'L' else range(cut - 5, cut)
    cols = []
    for x in xs:
        if x < 0 or x >= img.shape[1]:
            continue
        for y in range(ya + 2, yb - 1):
            if img[y, x, 3] > 0.6:
                cols.append(img[y, x, :3])
    if not cols:
        return np.array([0.96, 0.96, 0.96])
    return np.median(np.array(cols), axis=0)


def close_effect(img, side, cut, runs, mode='point', factor=1.8, tip=None,
                 tip_len=None, outline=True, fill_override=None):
    """Close cut effect pieces (swoosh, speed blades, burst spikes, dust).

    mode 'point': taper a run to a pointed tip (spike/blade).
    mode 'crescent': two runs joined to one shared tip (a crescent moon tip).
    mode 'round': add a rounded half-ellipse cap (dust cloud puff).
    The new shape continues the piece's own fill colour and thin dark hairline
    edge, rendered 4x supersampled for smooth edges.
    """
    out = img.copy()
    SS = 4

    def paint(poly, base, tip_pt, color, basex, round_r=0.0, cap=None, overlap=0.0):
        xs = [p[0] for p in poly]
        ys = [p[1] for p in poly]
        x0 = max(0, int(min(xs)) - 3)
        x1 = min(img.shape[1], int(max(xs)) + 4)
        y0 = max(0, int(min(ys)) - 3)
        y1 = min(img.shape[0], int(max(ys)) + 4)
        if x1 <= x0 or y1 <= y0:
            return
        ww, wh = (x1 - x0) * SS, (y1 - y0) * SS
        gy, gx = np.mgrid[0:wh, 0:ww].astype(float)
        px = x0 + (gx + 0.5) / SS
        py = y0 + (gy + 0.5) / SS
        # extend the polygon 6 px into the existing shape so the erosion below
        # does not draw a dark line along the cut face
        ext = 6.0 if side == 'L' else -6.0
        inside = None
        if cap is not None:
            cx, cy, a, b = cap
            inside = ((px - cx) / a) ** 2 + ((py - cy) / b) ** 2 <= 1.0
            inside &= (px <= basex + 0.5) if side == 'L' else (px >= basex - 0.5)
        from PIL import ImageDraw
        mimg = Image.new('L', (ww, wh), 0)
        drw = ImageDraw.Draw(mimg)
        pts = [((p[0] - x0) * SS, (p[1] - y0) * SS) for p in poly]
        drw.polygon(pts, fill=255)
        if round_r > 0 and tip_pt is not None:
            cx = (tip_pt[0] - x0) * SS
            cy = (tip_pt[1] - y0) * SS
            r = round_r * SS
            drw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
        tri = np.array(mimg, dtype=bool)
        if cap is not None:
            tri = tri | inside
        er = ndimage.binary_erosion(tri, iterations=int(round(1.1 * SS)))
        # clip to the empty side of the cut only (plus overlap to cover the
        # flat cut-face edge pixels)
        if side == 'L':
            clip = px <= basex + overlap + 0.5
        else:
            clip = px >= basex - overlap - 0.5
        shape = tri & clip
        inner = shape & er
        if outline:
            col = np.where(inner[..., None], color,
                           np.array([0.10, 0.10, 0.10]))
        else:
            col = np.broadcast_to(color, tri.shape + (3,))
        alpha = shape.astype(float)
        a_small = alpha.reshape(wh // SS, SS, ww // SS, SS).mean(axis=(1, 3))
        c_small = col.reshape(wh // SS, SS, ww // SS, SS, 3).mean(axis=(1, 3))
        reg = out[y0:y1, x0:x1]
        reg[..., :3] = reg[..., :3] * (1 - a_small[..., None]) + c_small * a_small[..., None]
        reg[..., 3] = reg[..., 3] * (1 - a_small) + a_small
        out[y0:y1, x0:x1] = np.clip(reg, 0, 1)

    if mode == 'crescent':
        (ya1, yb1), (ya2, yb2) = runs
        ty = (yb1 + ya2) / 2.0
        if tip is not None:
            tx, ty = tip
        else:
            tx = cut + (-tip_len if side == 'L' else tip_len)
        c1 = run_color(img, side, cut, ya1, yb1)
        c2 = run_color(img, side, cut, ya2, yb2)
        L = abs(cut - tx)
        sgn = 1.0 if side == 'L' else -1.0

        def bez(p0, p1, p2, n=16):
            pts = []
            for i in range(n + 1):
                t = i / n
                x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0]
                y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1]
                pts.append((x, y))
            return pts

        # overlap a few px into the existing shape so its cut-face edge is
        # painted over and no seam line remains
        over = 3.5
        ex = cut + sgn * 6  # extends a few px into the existing shape
        outer1 = bez((cut - sgn * over, ya1), (cut - sgn * 0.30 * L, ya1 + 0.40 * (ty - ya1)), (tx, ty))
        inner1 = bez((cut - sgn * over, yb1), (cut - sgn * 0.55 * L, yb1 + 0.30 * (ty - yb1)), (tx, ty))
        poly1 = [(ex, ya1)] + outer1 + inner1[::-1] + [(ex, yb1)]
        outer2 = bez((cut - sgn * over, yb2), (cut - sgn * 0.30 * L, yb2 + 0.40 * (ty - yb2)), (tx, ty))
        inner2 = bez((cut - sgn * over, ya2), (cut - sgn * 0.55 * L, ya2 + 0.30 * (ty - ya2)), (tx, ty))
        poly2 = [(ex, ya2)] + inner2 + outer2[::-1] + [(ex, yb2)]
        paint(poly1, None, (tx, ty), c1, cut, overlap=over)
        paint(poly2, None, (tx, ty), c2, cut, overlap=over)
    else:
        for (ya, yb) in runs:
            w = yb - ya
            ym = (ya + yb) / 2.0
            color = fill_override if fill_override is not None else run_color(img, side, cut, ya, yb)
            if mode == 'point':
                L = tip_len if tip_len is not None else max(3.0, factor * w)
                tx = cut + (-L if side == 'L' else L)
                ex = cut + (6 if side == 'L' else -6)
                poly = [(ex, ya), (ex, yb), (tx, ym)]
                paint(poly, None, (tx, ym), color, cut, round_r=min(1.5, w / 5.0), overlap=3.0)
            elif mode == 'round':
                L = max(3.0, factor * (yb - ya) / 2.0)
                cx = cut + (-L if side == 'L' else L)
                ex = cut + (6 if side == 'L' else -6)
                poly = [(ex, ya - 1), (ex, yb + 1), (cut + (-2 if side == 'L' else 2), ya - 1),
                        (cut + (-2 if side == 'L' else 2), yb + 1)]
                paint(poly, None, None, color, cut, cap=(cx, ym, L, max(2.0, (yb - ya) / 2.0)), overlap=3.0)
    return out


def repair_run6():
    """Close the cut sticker ring around the trailing foot of run_6.

    run_6's trailing foot sits at the left canvas edge: its shoe body is
    complete, but the white ring loop around the toe is sliced open at x=0
    (two flat cut ends).  Shift the frame content 13 px right so there is
    room, then close the loop with a rounded band that joins the cut ends.
    """
    src = load('stickman_run_6')
    H, W = src.shape[:2]
    shift = 13.0
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    # horizontal shift that fades out over the shin (x 80..150)
    t = np.clip((150.0 - xx) / 70.0, 0.0, 1.0)
    t = t * t * (3 - 2 * t)
    sx = xx - shift * t
    pa = src[..., 3:4]
    pm = np.concatenate([src[..., :3] * pa, pa], axis=-1)
    pm_out = sample(pm, sx, yy)
    out = np.zeros_like(src)
    out[..., 3] = pm_out[..., 3]
    out[..., :3] = np.where(pm_out[..., 3:4] > 1e-4,
                            pm_out[..., :3] / np.maximum(pm_out[..., 3:4], 1e-4), 0.0)
    # closing band: region between an outer ellipse and an inner gap ellipse,
    # rendered at 4x for smooth anti-aliased edges.
    SS = 4
    cut = shift  # x of the old cut edge after the shift
    cy = 360.0
    # local window
    wx0, wx1, wy0, wy1 = 0, int(cut) + 4, 330, 395
    ww, wh = (wx1 - wx0) * SS, (wy1 - wy0) * SS
    gy, gx = np.mgrid[0:wh, 0:ww].astype(float)
    px = wx0 + (gx + 0.5) / SS
    py = wy0 + (gy + 0.5) / SS
    eo = ((px - cut) / 10.0) ** 2 + ((py - (cy + 1.0)) / 18.5) ** 2 <= 1.0
    ei = ((px - cut) / 4.0) ** 2 + ((py - 362.5) / 1.8) ** 2 <= 1.0
    full = eo & ~ei
    # dark hairline edges of the band: erode by ~1.1 px before clipping at the
    # cut line so the junction with the existing ring stays plain white
    er = ndimage.binary_erosion(full, iterations=int(round(1.1 * SS)))
    band = full & (px <= cut + 0.5)
    inner = band & er
    edge = band & ~er
    alpha = band.astype(float)
    color = np.where(inner[..., None], np.array([246, 245, 245]) / 255.0,
                     np.array([26, 25, 26]) / 255.0)
    # downsample (average) the supersampled layers
    a_small = alpha.reshape(wh // SS, SS, ww // SS, SS).mean(axis=(1, 3))
    c_small = color.reshape(wh // SS, SS, ww // SS, SS, 3).mean(axis=(1, 3))
    reg = out[wy0:wy1, wx0:wx1]
    reg[..., :3] = reg[..., :3] * (1 - a_small[..., None]) + c_small * a_small[..., None]
    reg[..., 3] = reg[..., 3] * (1 - a_small) + a_small
    out[wy0:wy1, wx0:wx1] = np.clip(reg, 0, 1)
    return out


if __name__ == '__main__':
    import sys
    which = sys.argv[1:] or ['attack_2', 'attack_3', 'attack_4', 'attack_5', 'run_6',
                             'crawl_7', 'crawl_8']
    if 'attack_2' in which:
        tgt = load('stickman_attack_2')
        don = load('stickman_attack_6')
        out = graft(tgt, don, anchor_d=(155.0, 433.0), dir_d=(0.912, -0.410),
                    anchor_t=(101.0, 436.5), dir_t=(0.942, -0.334), scale=1.0,
                    s_max=60.0, feather=26.0, t_max=62.0,
                    scale_s=0.864, scale_t=0.915)
        # close the cut tip of the speed swoosh behind the back arm
        out = close_effect(out, 'L', 101, [(168, 199), (220, 268)], mode='crescent',
                           tip=(68.0, 209.5))
        save_sprite(out, 'stickman_attack_2')
        save_preview(out, 'stickman_attack_2', (40, 380, 240, 492), 3)
    if 'attack_3' in which:
        tgt = load('stickman_attack_3')
        don = load('stickman_attack_6')
        out = graft(tgt, don, anchor_d=(155.0, 433.0), dir_d=(0.912, -0.410),
                    anchor_t=(94.0, 432.0), dir_t=(0.912, -0.410), scale=1.0,
                    s_max=60.0, feather=26.0, t_max=52.0, scale_t=0.88)
        # taper the chopped ends of the speed blades on the left
        out = close_effect(out, 'L', 94, [(255, 268), (292, 298), (314, 331), (348, 350)],
                           mode='point', factor=1.8)
        save_sprite(out, 'stickman_attack_3')
        save_preview(out, 'stickman_attack_3', (60, 360, 400, 492), 2)
    if 'attack_4' in which:
        tgt = load('stickman_attack_4')
        don = load('stickman_attack_6')
        # The cut leg is steeper than the donor leg, so the grafted foot would
        # hang above the ground; slide the donor anchor 21 px further along the
        # leg so the sole lands on the ground line (y ~ 488).
        out = graft(tgt, don, anchor_d=(155.0, 433.0), dir_d=(0.912, -0.410),
                    anchor_t=(49.7, 428.0), dir_t=(0.719, -0.695), scale=1.0,
                    s_max=85.0, feather=30.0, t_max=60.0,
                    scale_s=1.0, scale_t=0.90)
        # taper the chopped left spikes of the impact burst
        out = close_effect(out, 'L', 58, [(199, 206), (238, 245), (259, 261), (310, 328)],
                           mode='point', factor=1.9)
        save_sprite(out, 'stickman_attack_4')
        save_preview(out, 'stickman_attack_4', (0, 350, 200, 492), 3)
    if 'crawl_7' in which:
        out = load('stickman_crawl_7')
        # close the chopped left end of the dust puff and its ground shadow
        out = close_effect(out, 'L', 44, [(450, 478)], mode='round', factor=0.9,
                           outline=False, fill_override=np.array([0.95, 0.95, 0.95]))
        out = close_effect(out, 'L', 44, [(485, 486)], mode='point', tip_len=11.0,
                           outline=False, fill_override=np.array([0.30, 0.30, 0.30]))
        save_sprite(out, 'stickman_crawl_7')
        save_preview(out, 'stickman_crawl_7', (0, 400, 200, 492), 3)
    if 'crawl_8' in which:
        out = load('stickman_crawl_8')
        out = close_effect(out, 'L', 41, [(446, 473)], mode='round', factor=0.9,
                           outline=False, fill_override=np.array([0.95, 0.95, 0.95]))
        save_sprite(out, 'stickman_crawl_8')
        save_preview(out, 'stickman_crawl_8', (0, 400, 200, 492), 3)
    if 'run_6' in which:
        out = repair_run6()
        save_sprite(out, 'stickman_run_6')
        save_preview(out, 'stickman_run_6', (0, 300, 200, 420), 3)
    if 'attack_5' in which:
        tgt = load('stickman_attack_5')
        don = load('stickman_attack_3')
        # Drop the thin cut sliver of the outer echo arc above the arm; the
        # grafted fist brings that arc from the donor frame.
        tgt = tgt.copy()
        tgt[238:250, 384:410] = 0.0
        # donor fist centre (388, 306) lands on target (406, 300.5), i.e. the
        # visible half of the fist already in the cut frame is completed.
        out = graft(tgt, don, anchor_d=(350.0, 304.0), dir_d=(-1.0, 0.0),
                    anchor_t=(368.0, 298.5), dir_t=(-1.0, 0.0), scale=1.0,
                    s_max=45.0, feather=20.0, t_max=42.0, t_max_end=58.0,
                    s_min=-140.0, connect_seed=(330, 304),
                    donor_keep=lambda d, a, u, seed: connected_piece(
                        d, a, u, seed, s_high=46.0, t_half=58.0,
                        ring_r=18.0, s_ring_max=8.0))
        save_sprite(out, 'stickman_attack_5')
        save_preview(out, 'stickman_attack_5', (250, 220, 522, 420), 2)
    print('previews written to', OUT)
