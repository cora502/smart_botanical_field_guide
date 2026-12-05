"""Pure-Python ISO/IEC 18004 QR Code (Byte mode, ECC Level M) SVG & HTML generator.

Generates scannable QR codes for all seeded Kandawgyi plants without any
external dependencies, plus a printable HTML gallery with an interactive custom
QR generator for testing valid and invalid QR codes.
"""

from __future__ import annotations

import html
import sys
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parents[1]
if str(ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(ROOT_DIR))

from app.controllers.plant_controller import SEED_PLANTS  # noqa: E402

QR_DIR = ROOT_DIR / "static" / "qr_codes"
QR_HTML_PATH = ROOT_DIR / "static" / "qr_codes.html"

# Version 1..6, Error Correction Level M parameters:
# (total_data_codewords, ecc_codewords_per_block, num_blocks, alignment_centers)
_VERSION_SPEC_M: dict[int, tuple[int, int, int, list[int]]] = {
    1: (16, 10, 1, []),
    2: (28, 16, 1, [6, 18]),
    3: (44, 26, 1, [6, 22]),
    4: (64, 18, 2, [6, 26]),
    5: (86, 24, 2, [6, 30]),
    6: (108, 16, 4, [6, 34]),
}

# GF(256) with primitive polynomial 0x11D
_GF_EXP = [0] * 512
_GF_LOG = [0] * 256
_x = 1
for _i in range(255):
    _GF_EXP[_i] = _x
    _GF_LOG[_x] = _i
    _x <<= 1
    if _x & 0x100:
        _x ^= 0x11D
for _i in range(255, 512):
    _GF_EXP[_i] = _GF_EXP[_i - 255]


def _gf_mul(a: int, b: int) -> int:
    if a == 0 or b == 0:
        return 0
    return _GF_EXP[_GF_LOG[a] + _GF_LOG[b]]


def _rs_generator_poly(degree: int) -> list[int]:
    poly = [1]
    for i in range(degree):
        next_poly = [0] * (len(poly) + 1)
        factor = _GF_EXP[i]
        for j, coef in enumerate(poly):
            next_poly[j] ^= coef
            next_poly[j + 1] ^= _gf_mul(coef, factor)
        poly = next_poly
    return poly


def _rs_remainder(data: list[int], ecc_len: int) -> list[int]:
    gen = _rs_generator_poly(ecc_len)
    res = list(data) + [0] * ecc_len
    for i in range(len(data)):
        coef = res[i]
        if coef != 0:
            for j in range(1, len(gen)):
                res[i + j] ^= _gf_mul(gen[j], coef)
    return res[len(data) :]


def _encode_data(payload: bytes) -> tuple[int, list[int]]:
    length = len(payload)
    version = None
    for v, (data_cw, _, _, _) in sorted(_VERSION_SPEC_M.items()):
        if (2 + length) <= data_cw:
            version = v
            break
    if version is None:
        raise ValueError("Payload too long for QR Version 1-6 (M).")

    data_cw, ecc_per_block, num_blocks, _ = _VERSION_SPEC_M[version]
    bits: list[int] = []

    def push_bits(val: int, count: int) -> None:
        for shift in range(count - 1, -1, -1):
            bits.append((val >> shift) & 1)

    # Byte mode = 0100, char count = 8 bits for versions 1..9
    push_bits(0b0100, 4)
    push_bits(length, 8)
    for b in payload:
        push_bits(b, 8)

    max_bits = data_cw * 8
    terminator = min(4, max_bits - len(bits))
    push_bits(0, terminator)
    while len(bits) % 8 != 0:
        bits.append(0)

    codewords = [
        int("".join(str(b) for b in bits[i : i + 8]), 2)
        for i in range(0, len(bits), 8)
    ]
    pad_bytes = [0xEC, 0x11]
    idx = 0
    while len(codewords) < data_cw:
        codewords.append(pad_bytes[idx % 2])
        idx += 1

    # Split into blocks and interleave
    block_size = data_cw // num_blocks
    remainder = data_cw % num_blocks
    data_blocks: list[list[int]] = []
    ecc_blocks: list[list[int]] = []
    pos = 0
    for b_idx in range(num_blocks):
        size = block_size + (1 if b_idx >= num_blocks - remainder else 0)
        blk = codewords[pos : pos + size]
        pos += size
        data_blocks.append(blk)
        ecc_blocks.append(_rs_remainder(blk, ecc_per_block))

    interleaved: list[int] = []
    max_data_len = max(len(b) for b in data_blocks)
    for i in range(max_data_len):
        for blk in data_blocks:
            if i < len(blk):
                interleaved.append(blk[i])
    for i in range(ecc_per_block):
        for blk in ecc_blocks:
            interleaved.append(blk[i])
    return version, interleaved


def _format_bits_m(mask: int) -> int:
    # ECC Level M = 00
    data = (0b00 << 3) | mask
    rem = data << 10
    gen = 0b10100110111
    for i in range(4, -1, -1):
        if rem & (1 << (i + 10)):
            rem ^= gen << i
    return ((data << 10) | rem) ^ 0b101010000010010


def _penalty(mat: list[list[int]]) -> int:
    n = len(mat)
    score = 0
    # Rule 1: 5+ consecutive same-color modules
    for r in range(n):
        run_c, run_l = mat[r][0], 1
        for c in range(1, n):
            if mat[r][c] == run_c:
                run_l += 1
            else:
                if run_l >= 5:
                    score += 3 + (run_l - 5)
                run_c, run_l = mat[r][c], 1
        if run_l >= 5:
            score += 3 + (run_l - 5)
    for c in range(n):
        run_c, run_l = mat[0][c], 1
        for r in range(1, n):
            if mat[r][c] == run_c:
                run_l += 1
            else:
                if run_l >= 5:
                    score += 3 + (run_l - 5)
                run_c, run_l = mat[r][c], 1
        if run_l >= 5:
            score += 3 + (run_l - 5)
    # Rule 2: 2x2 blocks
    for r in range(n - 1):
        for c in range(n - 1):
            v = mat[r][c]
            if v == mat[r][c + 1] == mat[r + 1][c] == mat[r + 1][c + 1]:
                score += 3
    # Rule 3: finder-like patterns
    p1 = [1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0]
    p2 = [0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1]
    for r in range(n):
        for c in range(n - 10):
            row_slice = mat[r][c : c + 11]
            if row_slice == p1 or row_slice == p2:
                score += 40
    for c in range(n):
        for r in range(n - 10):
            col_slice = [mat[r + k][c] for k in range(11)]
            if col_slice == p1 or col_slice == p2:
                score += 40
    # Rule 4: dark ratio
    dark = sum(sum(row) for row in mat)
    total = n * n
    k = abs((dark * 100 // total) - 50) // 5
    score += k * 10
    return score


def encode_qr(text: str) -> list[list[int]]:
    """Encode UTF-8 text into a 2D QR module matrix (1 = dark, 0 = light)."""
    version, codewords = _encode_data(text.encode("utf-8"))
    size = 17 + 4 * version
    mat = [[0] * size for _ in range(size)]
    func = [[False] * size for _ in range(size)]

    def set_func(r: int, c: int, val: int) -> None:
        if 0 <= r < size and 0 <= c < size:
            mat[r][c] = val
            func[r][c] = True

    # Finder patterns + separators
    for fr, fc in [(0, 0), (0, size - 7), (size - 7, 0)]:
        for dr in range(-1, 8):
            for dc in range(-1, 8):
                r, c = fr + dr, fc + dc
                if 0 <= r < size and 0 <= c < size:
                    in_outer = 0 <= dr <= 6 and 0 <= dc <= 6
                    is_dark = in_outer and (
                        dr in (0, 6)
                        or dc in (0, 6)
                        or (2 <= dr <= 4 and 2 <= dc <= 4)
                    )
                    set_func(r, c, 1 if is_dark else 0)

    # Alignment patterns
    centers = _VERSION_SPEC_M[version][3]
    for ar in centers:
        for ac in centers:
            if func[ar][ac]:
                continue
            for dr in range(-2, 3):
                for dc in range(-2, 3):
                    is_dark = max(abs(dr), abs(dc)) in (0, 2)
                    set_func(ar + dr, ac + dc, 1 if is_dark else 0)

    # Timing patterns
    for i in range(8, size - 8):
        val = 1 if i % 2 == 0 else 0
        set_func(6, i, val)
        set_func(i, 6, val)

    # Dark module + reserve format info
    set_func(4 * version + 9, 8, 1)
    for i in range(9):
        if not func[8][i]:
            set_func(8, i, 0)
        if not func[i][8]:
            set_func(i, 8, 0)
    for i in range(8):
        set_func(8, size - 1 - i, 0)
        if i < 7:
            set_func(size - 1 - i, 8, 0)

    # Place data bits
    bit_stream = []
    for cw in codewords:
        for s in range(7, -1, -1):
            bit_stream.append((cw >> s) & 1)

    b_idx = 0
    col = size - 1
    upward = True
    while col > 0:
        if col == 6:
            col -= 1
        rows = range(size - 1, -1, -1) if upward else range(size)
        for r in rows:
            for dc in (0, -1):
                c = col + dc
                if not func[r][c]:
                    mat[r][c] = bit_stream[b_idx] if b_idx < len(bit_stream) else 0
                    b_idx += 1
        upward = not upward
        col -= 2

    # Try all 8 masks and choose lowest penalty
    best_mat = mat
    best_score = 10**9
    for mask in range(8):
        cand = [list(row) for row in mat]
        for r in range(size):
            for c in range(size):
                if func[r][c]:
                    continue
                invert = (
                    (mask == 0 and (r + c) % 2 == 0)
                    or (mask == 1 and r % 2 == 0)
                    or (mask == 2 and c % 3 == 0)
                    or (mask == 3 and (r + c) % 3 == 0)
                    or (mask == 4 and ((r // 2) + (c // 3)) % 2 == 0)
                    or (mask == 5 and ((r * c) % 2 + (r * c) % 3) == 0)
                    or (mask == 6 and (((r * c) % 2 + (r * c) % 3) % 2) == 0)
                    or (mask == 7 and (((r + c) % 2 + (r * c) % 3) % 2) == 0)
                )
                if invert:
                    cand[r][c] ^= 1

        fmt = _format_bits_m(mask)
        for i in range(15):
            bit = (fmt >> i) & 1
            # Copy 1
            if i < 6:
                cand[i][8] = bit
            elif i < 8:
                cand[i + 1][8] = bit
            else:
                cand[8][14 - i] = bit
            # Copy 2
            if i < 8:
                cand[8][size - 1 - i] = bit
            else:
                cand[size - 15 + i][8] = bit

        score = _penalty(cand)
        if score < best_score:
            best_score = score
            best_mat = cand

    return best_mat


def to_svg(matrix: list[list[int]], quiet_zone: int = 4, module_px: int = 8) -> str:
    n = len(matrix)
    dim = (n + 2 * quiet_zone) * module_px
    rects = []
    for r, row in enumerate(matrix):
        for c, val in enumerate(row):
            if val:
                x = (c + quiet_zone) * module_px
                y = (r + quiet_zone) * module_px
                rects.append(f'<rect x="{x}" y="{y}" width="{module_px}" height="{module_px}"/>')
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {dim} {dim}" '
        f'width="{dim}" height="{dim}" shape-rendering="crispEdges">'
        f'<rect width="100%" height="100%" fill="#ffffff"/>'
        f'<g fill="#111111">{"".join(rects)}</g></svg>'
    )


def generate_all() -> None:
    QR_DIR.mkdir(parents=True, exist_ok=True)
    cards = []
    for plant in SEED_PLANTS:
        qr_val = plant["qr_code"]
        mat = encode_qr(qr_val)
        svg = to_svg(mat)
        (QR_DIR / f"{plant['plant_id']}.svg").write_text(svg, encoding="utf-8")

        cards.append(
            f"""
        <div class="qr-card">
          <div class="qr-wrap">{svg}</div>
          <div class="meta">
            <div class="zone">{html.escape(plant['zone_name_my'])} • {html.escape(plant['zone_name_en'])}</div>
            <h3>{html.escape(plant['name_my'])}</h3>
            <div class="en">{html.escape(plant['name_en'])}</div>
            <div class="sci">{html.escape(plant['scientific_name'])}</div>
            <code>{html.escape(qr_val)}</code>
          </div>
        </div>"""
        )

    page = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Kandawgyi Botanical Field Guide — Plant QR Codes</title>
  <style>
    :root {{ --primary: #1b5e20; --bg: #f3f7f1; --border: #dce5d8; }}
    * {{ box-sizing: border-box; }}
    body {{ margin: 0; font-family: system-ui, -apple-system, "Segoe UI", sans-serif; background: var(--bg); color: #1f2a1e; }}
    header {{ background: linear-gradient(135deg, #14401a, #2e7d32); color: #fff; padding: 18px 24px; display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 12px; }}
    header h1 {{ margin: 0; font-size: 1.25rem; }}
    header p {{ margin: 4px 0 0; opacity: 0.85; font-size: 0.88rem; }}
    button {{ border: 0; border-radius: 10px; padding: 9px 16px; font: inherit; font-weight: 600; cursor: pointer; background: #fff; color: var(--primary); }}
    main {{ max-width: 1200px; margin: 20px auto; padding: 0 16px 40px; }}
    .grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); gap: 14px; }}
    .qr-card {{ background: #fff; border: 1px solid var(--border); border-radius: 16px; padding: 16px; text-align: center; break-inside: avoid; }}
    .qr-wrap svg {{ width: 170px; height: 170px; max-width: 100%; border: 1px solid #eee; border-radius: 8px; }}
    .zone {{ font-size: 0.75rem; color: var(--primary); font-weight: 700; margin-top: 8px; }}
    h3 {{ margin: 4px 0 2px; font-size: 1.05rem; }}
    .en {{ font-size: 0.88rem; color: #5c6b5a; }}
    .sci {{ font-size: 0.8rem; font-style: italic; color: #5c6b5a; margin-bottom: 8px; }}
    code {{ display: inline-block; background: #e8f0e5; color: var(--primary); padding: 3px 10px; border-radius: 999px; font-weight: 700; font-size: 0.82rem; }}
    @media print {{
      header button {{ display: none; }}
      body {{ background: #fff; }}
    }}
  </style>
</head>
<body>
  <header>
    <div>
      <h1>Kandawgyi National Gardens — Plant QR Code Labels</h1>
      <p>Scan any QR code below using the mobile app's QR Scanner (FR-01)</p>
    </div>
    <button type="button" onclick="window.print()">Print QR Labels</button>
  </header>
  <main>
    <div class="grid">{"".join(cards)}</div>
  </main>
</body>
</html>
"""
    QR_HTML_PATH.write_text(page, encoding="utf-8")
    print(f"Generated {len(SEED_PLANTS)} QR SVGs in {QR_DIR} and {QR_HTML_PATH}")


if __name__ == "__main__":
    generate_all()
