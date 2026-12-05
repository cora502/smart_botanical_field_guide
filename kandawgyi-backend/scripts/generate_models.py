"""Generate smooth-shaded, anatomically detailed botanical 3D .glb models.

All generated models use glTF 2.0 Y-up coordinates, smooth vertex normals,
double-sided organic petals/leaves, PBR roughness variation, and vertex color
gradients, while keeping each .glb well under 1 MB (NFR-01).
"""

from __future__ import annotations

import math
import shutil
from pathlib import Path

import numpy as np
import trimesh
from trimesh.visual.material import PBRMaterial

ROOT_DIR = Path(__file__).resolve().parents[1]
BACKEND_MODELS_DIR = ROOT_DIR / "static" / "models"
FRONTEND_MODELS_DIR = ROOT_DIR.parent / "kandawgyi" / "assets" / "models"


def _rgba(hex_color: str, alpha: int = 255) -> np.ndarray:
    h = hex_color.lstrip("#")
    return np.array(
        [int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), alpha],
        dtype=np.float32,
    )


def _lerp_color(c1: np.ndarray, c2: np.ndarray, t: np.ndarray) -> np.ndarray:
    t_col = np.clip(t, 0.0, 1.0)[..., None]
    return np.clip(c1 * (1.0 - t_col) + c2 * t_col, 0, 255).astype(np.uint8)


def _make_mesh(
    vertices: np.ndarray,
    faces: np.ndarray,
    vertex_colors: np.ndarray,
    *,
    roughness: float = 0.5,
    metallic: float = 0.0,
    double_sided: bool = True,
) -> trimesh.Trimesh:
    mesh = trimesh.Trimesh(
        vertices=np.asarray(vertices, dtype=np.float32),
        faces=np.asarray(faces, dtype=np.int64),
        process=False,
    )
    mesh.visual = trimesh.visual.ColorVisuals(
        mesh=mesh,
        vertex_colors=np.asarray(vertex_colors, dtype=np.uint8),
    )
    mesh.visual.material = PBRMaterial(
        baseColorFactor=[1.0, 1.0, 1.0, 1.0],
        roughnessFactor=roughness,
        metallicFactor=metallic,
        doubleSided=double_sided,
    )
    # Trigger smooth vertex normals computation
    _ = mesh.vertex_normals
    return mesh


def _grid_faces(nu: int, nv: int, closed_v: bool = False) -> np.ndarray:
    faces = []
    v_limit = nv if closed_v else nv - 1
    for i in range(nu - 1):
        for j in range(v_limit):
            jn = (j + 1) % nv
            a = i * nv + j
            b = (i + 1) * nv + j
            c = (i + 1) * nv + jn
            d = i * nv + jn
            faces.append([a, b, c])
            faces.append([a, c, d])
    return np.asarray(faces, dtype=np.int64)


def _transform_mesh(
    mesh: trimesh.Trimesh,
    *,
    translate: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rx: float = 0.0,
    ry: float = 0.0,
    rz: float = 0.0,
    scale: float = 1.0,
) -> trimesh.Trimesh:
    m = mesh.copy()
    mat = np.eye(4)
    if scale != 1.0:
        mat = trimesh.transformations.scale_matrix(scale) @ mat
    if rx:
        mat = trimesh.transformations.rotation_matrix(rx, [1, 0, 0]) @ mat
    if ry:
        mat = trimesh.transformations.rotation_matrix(ry, [0, 1, 0]) @ mat
    if rz:
        mat = trimesh.transformations.rotation_matrix(rz, [0, 0, 1]) @ mat
    mat[:3, 3] += np.array(translate, dtype=np.float64)
    m.apply_transform(mat)
    return m


def _curved_tube(
    points: np.ndarray,
    radii: np.ndarray,
    color_start: str,
    color_end: str,
    *,
    sides: int = 12,
    roughness: float = 0.65,
    cap_end: bool = True,
) -> trimesh.Trimesh:
    """Build a smooth curved tubular stem/root along a 3D polyline."""
    pts = np.asarray(points, dtype=np.float64)
    n_pts = len(pts)
    tangents = np.zeros_like(pts)
    tangents[0] = pts[1] - pts[0]
    tangents[-1] = pts[-1] - pts[-2]
    for i in range(1, n_pts - 1):
        tangents[i] = pts[i + 1] - pts[i - 1]
    norms = np.linalg.norm(tangents, axis=1, keepdims=True)
    tangents = tangents / np.maximum(norms, 1e-8)

    # Parallel transport frame
    ref = np.array([0.0, 0.0, 1.0])
    if abs(np.dot(tangents[0], ref)) > 0.9:
        ref = np.array([1.0, 0.0, 0.0])
    normal = np.cross(tangents[0], ref)
    normal /= np.linalg.norm(normal)

    c1, c2 = _rgba(color_start), _rgba(color_end)
    angles = np.linspace(0, 2 * math.pi, sides, endpoint=False)
    verts = []
    colors = []

    for i in range(n_pts):
        t_vec = tangents[i]
        normal = normal - np.dot(normal, t_vec) * t_vec
        n_len = np.linalg.norm(normal)
        if n_len < 1e-6:
            alt = np.array([1.0, 0.0, 0.0]) if abs(t_vec[0]) < 0.8 else np.array([0.0, 1.0, 0.0])
            normal = np.cross(t_vec, alt)
            normal /= np.linalg.norm(normal)
        else:
            normal /= n_len
        binormal = np.cross(t_vec, normal)

        r = float(radii[i])
        col = _lerp_color(c1, c2, np.array([i / max(1, n_pts - 1)]))[0]
        for ang in angles:
            offset = r * (math.cos(ang) * normal + math.sin(ang) * binormal)
            verts.append(pts[i] + offset)
            colors.append(col)

    faces = list(_grid_faces(n_pts, sides, closed_v=True))
    if cap_end:
        tip_idx = len(verts)
        verts.append(pts[-1] + tangents[-1] * (radii[-1] * 0.4))
        colors.append(_lerp_color(c1, c2, np.array([1.0]))[0])
        base_ring = (n_pts - 1) * sides
        for j in range(sides):
            faces.append([base_ring + j, tip_idx, base_ring + (j + 1) % sides])

    return _make_mesh(
        np.asarray(verts),
        np.asarray(faces),
        np.asarray(colors),
        roughness=roughness,
        double_sided=False,
    )


def _petal_mesh(
    length: float,
    width: float,
    *,
    cup: float = 0.25,
    arch: float = 0.15,
    curl_tip: float = 0.0,
    ripple: float = 0.0,
    tip_power: float = 0.65,
    base_color: str = "#D81B60",
    tip_color: str = "#FCE4EC",
    mid_color: str | None = None,
    roughness: float = 0.36,
    nu: int = 16,
    nv: int = 13,
) -> trimesh.Trimesh:
    """Create a parametric curved botanical petal/leaf along +Z (upwards/outwards)."""
    u_vals = np.linspace(0.0, 1.0, nu)
    v_vals = np.linspace(-1.0, 1.0, nv)

    c_base = _rgba(base_color)
    c_tip = _rgba(tip_color)
    c_mid = _rgba(mid_color) if mid_color else (c_base * 0.45 + c_tip * 0.55)

    verts = np.zeros((nu, nv, 3), dtype=np.float32)
    colors = np.zeros((nu, nv, 4), dtype=np.uint8)

    for i, u in enumerate(u_vals):
        # Tapered botanical silhouette: narrow base, wide belly, pointed/rounded tip
        profile = math.sin(math.pi * (u ** tip_power))
        half_w = 0.5 * width * (0.14 + 0.86 * profile)
        # Longitudinal arch + tip recurve
        y_arch = arch * length * math.sin(math.pi * u) - curl_tip * length * (u ** 3)
        z_pos = u * length

        for j, v in enumerate(v_vals):
            x_pos = v * half_w
            # Cupping across width + gentle central midrib crease
            cup_y = cup * width * (v ** 2) * (1.0 - 0.35 * u)
            midrib = -0.015 * width * math.exp(-((v * 4.0) ** 2)) * (1.0 - u)
            wave = ripple * width * math.sin(v * math.pi * 2.5) * (u ** 1.4)
            verts[i, j] = [x_pos, y_arch + cup_y + midrib + wave, z_pos]

            # Color gradient along length + subtle midrib highlight
            t_len = u
            if t_len < 0.5:
                col = _lerp_color(c_base, c_mid, np.array([t_len * 2.0]))[0]
            else:
                col = _lerp_color(c_mid, c_tip, np.array([(t_len - 0.5) * 2.0]))[0]
            colors[i, j] = col

    faces = _grid_faces(nu, nv, closed_v=False)
    return _make_mesh(
        verts.reshape(-1, 3),
        faces,
        colors.reshape(-1, 4),
        roughness=roughness,
        double_sided=True,
    )


def _lathe_pot(
    profile: list[tuple[float, float]],
    color_bottom: str,
    color_top: str,
    *,
    sides: int = 28,
    roughness: float = 0.8,
) -> trimesh.Trimesh:
    """Create a smooth pottery / soil / receptacle surface of revolution around Y."""
    n = len(profile)
    angles = np.linspace(0, 2 * math.pi, sides, endpoint=False)
    c1, c2 = _rgba(color_bottom), _rgba(color_top)
    verts = []
    colors = []
    for i, (r, y) in enumerate(profile):
        col = _lerp_color(c1, c2, np.array([i / max(1, n - 1)]))[0]
        for ang in angles:
            verts.append([r * math.cos(ang), y, r * math.sin(ang)])
            colors.append(col)
    faces = _grid_faces(n, sides, closed_v=True)
    return _make_mesh(
        np.asarray(verts),
        faces,
        np.asarray(colors),
        roughness=roughness,
        double_sided=True,
    )


def _sphere_mesh(
    radius: float,
    color_center: str,
    color_top: str,
    *,
    subdivisions: int = 2,
    scale_xyz: tuple[float, float, float] = (1.0, 1.0, 1.0),
    roughness: float = 0.5,
) -> trimesh.Trimesh:
    sph = trimesh.creation.icosphere(subdivisions=subdivisions, radius=radius)
    sph.vertices *= np.array(scale_xyz, dtype=np.float64)
    y = sph.vertices[:, 1]
    t = (y - y.min()) / max(1e-6, y.max() - y.min())
    cols = _lerp_color(_rgba(color_center), _rgba(color_top), t)
    return _make_mesh(sph.vertices, sph.faces, cols, roughness=roughness, double_sided=False)


# ---------------------------------------------------------------------------
# 1. ORCHID (orchid.glb)
# ---------------------------------------------------------------------------
def build_orchid() -> trimesh.Scene:
    scene = trimesh.Scene()

    # Glazed ceramic orchid pot + dark bark mound
    pot = _lathe_pot(
        [
            (0.001, 0.0),
            (0.11, 0.0),
            (0.135, 0.08),
            (0.16, 0.19),
            (0.168, 0.21),
            (0.15, 0.215),
            (0.14, 0.18),
        ],
        "#5D4037",
        "#8D6E63",
        roughness=0.55,
    )
    scene.add_geometry(pot, node_name="orchid_pot")

    bark = _lathe_pot(
        [(0.145, 0.18), (0.11, 0.21), (0.05, 0.225), (0.001, 0.23)],
        "#3E2723",
        "#4E342E",
        roughness=0.92,
    )
    scene.add_geometry(bark, node_name="bark_medium")

    # Silvery-green aerial roots curving out over pot rim
    root_paths = [
        ([(0.02, 0.21, 0.03), (0.12, 0.24, 0.10), (0.19, 0.19, 0.16), (0.21, 0.09, 0.20)], [0.009, 0.008, 0.007, 0.004]),
        ([(-0.02, 0.21, 0.02), (-0.11, 0.24, 0.08), (-0.17, 0.17, 0.12), (-0.19, 0.07, 0.13)], [0.009, 0.008, 0.006, 0.004]),
        ([(0.01, 0.21, -0.02), (0.09, 0.23, -0.11), (0.16, 0.16, -0.17), (0.17, 0.06, -0.19)], [0.008, 0.007, 0.006, 0.003]),
    ]
    for idx, (pts, rads) in enumerate(root_paths):
        scene.add_geometry(
            _curved_tube(pts, rads, "#9CCC65", "#C5E1A5", sides=10, roughness=0.6),
            node_name=f"aerial_root_{idx}",
        )

    # Thick glossy arching orchid strap leaves
    leaf_configs = [
        (0.32, 0.085, 0.18, 0.22, 0.2),
        (0.30, 0.082, 0.18, 0.24, 2.3),
        (0.27, 0.078, 0.18, 0.20, 4.1),
        (0.24, 0.070, 0.19, 0.18, 5.4),
    ]
    for idx, (l, w, arch, pitch, yaw) in enumerate(leaf_configs):
        leaf = _petal_mesh(
            l,
            w,
            cup=0.22,
            arch=arch,
            curl_tip=0.06,
            tip_power=0.55,
            base_color="#1B5E20",
            mid_color="#2E7D32",
            tip_color="#66BB6A",
            roughness=0.28,
        )
        leaf = _transform_mesh(leaf, translate=(0.0, 0.215, 0.0), rx=-pitch, ry=yaw)
        scene.add_geometry(leaf, node_name=f"orchid_leaf_{idx}")

    # Graceful arching flower spike
    spike_pts = np.array([
        [0.0, 0.21, 0.0],
        [0.01, 0.36, 0.02],
        [0.03, 0.52, 0.05],
        [0.07, 0.66, 0.11],
        [0.12, 0.74, 0.20],
        [0.16, 0.74, 0.30],
    ])
    spike_r = np.array([0.009, 0.008, 0.007, 0.006, 0.005, 0.0035])
    scene.add_geometry(
        _curved_tube(spike_pts, spike_r, "#2E7D32", "#558B2F", sides=10, roughness=0.45),
        node_name="flower_spike",
    )

    def _add_orchid_blossom(origin: tuple[float, float, float], yaw: float, pitch: float, scale: float, idx: int) -> None:
        # 3 sepals (top + 2 lower)
        for s_idx, ang in enumerate([math.pi / 2, -math.pi / 6, -5 * math.pi / 6]):
            sep = _petal_mesh(
                0.085,
                0.036,
                cup=0.18,
                arch=0.08,
                curl_tip=0.04,
                base_color="#F57F17",
                mid_color="#FBC02D",
                tip_color="#FFF176",
                roughness=0.32,
            )
            # Orient in XY flower plane facing +Z
            sep = _transform_mesh(sep, rx=-math.pi / 2)
            sep = _transform_mesh(sep, rz=ang - math.pi / 2, rx=pitch, ry=yaw, scale=scale, translate=origin)
            scene.add_geometry(sep, node_name=f"blossom_{idx}_sepal_{s_idx}")

        # 2 broad lateral petals
        for p_idx, ang in enumerate([0.35, math.pi - 0.35]):
            pet = _petal_mesh(
                0.082,
                0.056,
                cup=0.22,
                arch=0.10,
                ripple=0.06,
                base_color="#F9A825",
                mid_color="#FFD54F",
                tip_color="#FFF59D",
                roughness=0.30,
            )
            pet = _transform_mesh(pet, rx=-math.pi / 2)
            pet = _transform_mesh(pet, rz=ang - math.pi / 2, rx=pitch, ry=yaw, scale=scale, translate=origin)
            scene.add_geometry(pet, node_name=f"blossom_{idx}_petal_{p_idx}")

        # Cupped velvety labellum (lip) with rich amber-orange throat
        lip = _petal_mesh(
            0.072,
            0.065,
            cup=-0.42,
            arch=-0.12,
            ripple=0.12,
            tip_power=0.75,
            base_color="#BF360C",
            mid_color="#E65100",
            tip_color="#FFD54F",
            roughness=0.42,
        )
        lip = _transform_mesh(lip, rx=-math.pi / 2 + 0.45)
        lip = _transform_mesh(lip, rx=pitch, ry=yaw, scale=scale, translate=origin)
        scene.add_geometry(lip, node_name=f"blossom_{idx}_lip")

        # Central column
        col = _sphere_mesh(0.014, "#FFF9C4", "#FBC02D", scale_xyz=(0.9, 0.9, 1.4), roughness=0.3)
        col = _transform_mesh(col, rx=pitch, ry=yaw, scale=scale, translate=origin)
        scene.add_geometry(col, node_name=f"blossom_{idx}_column")

    _add_orchid_blossom((0.08, 0.66, 0.13), yaw=0.35, pitch=0.15, scale=1.05, idx=0)
    _add_orchid_blossom((0.12, 0.74, 0.22), yaw=0.20, pitch=0.10, scale=1.0, idx=1)
    _add_orchid_blossom((0.16, 0.74, 0.31), yaw=0.10, pitch=0.08, scale=0.88, idx=2)

    return scene


# ---------------------------------------------------------------------------
# 2. ROSE (rose.glb)
# ---------------------------------------------------------------------------
def build_rose() -> trimesh.Scene:
    scene = trimesh.Scene()

    # Garden planter + rich dark soil
    pot = _lathe_pot(
        [(0.001, 0.0), (0.12, 0.0), (0.15, 0.16), (0.158, 0.18), (0.142, 0.18), (0.132, 0.15)],
        "#4E342E",
        "#6D4C41",
        roughness=0.82,
    )
    scene.add_geometry(pot, node_name="rose_pot")

    soil = _lathe_pot(
        [(0.136, 0.15), (0.09, 0.175), (0.001, 0.185)],
        "#261A15",
        "#3E2723",
        roughness=0.95,
    )
    scene.add_geometry(soil, node_name="rose_soil")

    # Main upright stem + side branch
    main_pts = np.array([
        [0.0, 0.17, 0.0],
        [0.008, 0.34, 0.005],
        [-0.005, 0.52, -0.008],
        [0.004, 0.68, 0.005],
        [0.0, 0.80, 0.0],
    ])
    scene.add_geometry(
        _curved_tube(main_pts, [0.015, 0.013, 0.011, 0.010, 0.009], "#2E5B27", "#4A7C38", sides=12, roughness=0.55),
        node_name="main_stem",
    )

    branch_pts = np.array([
        [-0.002, 0.44, -0.004],
        [0.06, 0.52, 0.04],
        [0.11, 0.62, 0.07],
    ])
    scene.add_geometry(
        _curved_tube(branch_pts, [0.009, 0.007, 0.005], "#2E5B27", "#4A7C38", sides=10, roughness=0.55),
        node_name="side_branch",
    )

    # Curved rose thorns (prickles) along the stem
    thorn_spots = [
        (0.28, 0.0),
        (0.36, 2.2),
        (0.45, 4.1),
        (0.56, 1.1),
        (0.64, 3.6),
    ]
    for idx, (y_h, yaw) in enumerate(thorn_spots):
        thorn_pts = np.array([[0.010, 0.0, 0.0], [0.024, -0.003, 0.0], [0.033, -0.014, 0.0]])
        thorn = _curved_tube(thorn_pts, [0.0055, 0.003, 0.0008], "#5D4037", "#8D2B3A", sides=8, roughness=0.45)
        thorn = _transform_mesh(thorn, translate=(0.0, y_h, 0.0), ry=yaw)
        scene.add_geometry(thorn, node_name=f"thorn_{idx}")

    # Compound rose leaves (petiole + 3 leaflets)
    def _add_rose_leaf(origin: tuple[float, float, float], yaw: float, scale: float, idx: int) -> None:
        pet_pts = np.array([[0.0, 0.0, 0.0], [0.0, 0.01, 0.06], [0.0, 0.005, 0.11]])
        pet = _curved_tube(pet_pts, [0.004, 0.003, 0.002], "#33691E", "#558B2F", sides=8, roughness=0.5)
        pet = _transform_mesh(pet, ry=yaw, scale=scale, translate=origin)
        scene.add_geometry(pet, node_name=f"rose_petiole_{idx}")

        leaflet_specs = [
            ((0.0, 0.005, 0.10), 0.0, 0.11, 0.065),
            ((-0.012, 0.008, 0.065), 1.05, 0.08, 0.048),
            ((0.012, 0.008, 0.065), -1.05, 0.08, 0.048),
        ]
        for j, (pos, lyaw, l, w) in enumerate(leaflet_specs):
            lf = _petal_mesh(
                l,
                w,
                cup=0.14,
                arch=0.06,
                curl_tip=0.04,
                tip_power=0.7,
                base_color="#1B5E20",
                mid_color="#2E7D32",
                tip_color="#558B2F",
                roughness=0.35,
            )
            lf = _transform_mesh(lf, ry=lyaw, translate=pos)
            lf = _transform_mesh(lf, ry=yaw, scale=scale, translate=origin)
            scene.add_geometry(lf, node_name=f"rose_leaflet_{idx}_{j}")

    _add_rose_leaf((0.0, 0.34, 0.0), yaw=0.4, scale=1.0, idx=0)
    _add_rose_leaf((0.0, 0.48, 0.0), yaw=2.5, scale=0.95, idx=1)
    _add_rose_leaf((0.0, 0.60, 0.0), yaw=4.4, scale=0.88, idx=2)

    def _add_rose_bloom(center: tuple[float, float, float], scale: float, prefix: str) -> None:
        # Green receptacle & 5 calyx sepals
        calyx = _sphere_mesh(0.028, "#2E7D32", "#4CAF50", scale_xyz=(1.0, 1.15, 1.0), roughness=0.45)
        scene.add_geometry(_transform_mesh(calyx, translate=center, scale=scale), node_name=f"{prefix}_calyx")
        for s in range(5):
            sep = _petal_mesh(
                0.058,
                0.022,
                cup=0.18,
                arch=-0.1,
                curl_tip=0.18,
                base_color="#2E7D32",
                tip_color="#66BB6A",
                roughness=0.45,
            )
            sep = _transform_mesh(sep, rx=0.55, ry=s * 2 * math.pi / 5, translate=(0, 0.015, 0))
            sep = _transform_mesh(sep, translate=center, scale=scale)
            scene.add_geometry(sep, node_name=f"{prefix}_sep_{s}")

        # Spiral phyllotaxis rose petals (28 overlapping cupped petals)
        golden_angle = 2.39996323
        total_petals = 28
        for k in range(total_petals):
            frac = k / (total_petals - 1)  # 0 = inner tight bud, 1 = outer open petals
            ang = k * golden_angle
            tilt = 0.22 + frac * 0.92
            rad = 0.008 + frac * 0.036
            p_len = 0.055 + frac * 0.055
            p_wid = 0.050 + frac * 0.058
            petal = _petal_mesh(
                p_len,
                p_wid,
                cup=0.38 - frac * 0.12,
                arch=0.12,
                curl_tip=0.12 * frac,
                ripple=0.05 * frac,
                tip_power=0.45,
                base_color="#880E4F",
                mid_color="#D81B60",
                tip_color="#F8BBD0" if frac > 0.35 else "#EC407A",
                roughness=0.34,
                nu=14,
                nv=11,
            )
            # Stand petal upward (+Y) and tilt outward
            petal = _transform_mesh(petal, rx=-math.pi / 2 + tilt)
            petal = _transform_mesh(
                petal,
                translate=(0.0, 0.02 + (1.0 - frac) * 0.01, rad),
                ry=ang,
            )
            petal = _transform_mesh(petal, translate=center, scale=scale)
            scene.add_geometry(petal, node_name=f"{prefix}_petal_{k}")

    _add_rose_bloom((0.0, 0.80, 0.0), scale=1.05, prefix="main_bloom")
    _add_rose_bloom((0.11, 0.62, 0.07), scale=0.68, prefix="bud_bloom")

    return scene


# ---------------------------------------------------------------------------
# 3. WATERLILY / SACRED LOTUS (waterlily.glb)
# ---------------------------------------------------------------------------
def _lily_pad(radius: float, notch_angle: float = 0.42, nr: int = 12, na: int = 32) -> trimesh.Trimesh:
    """Create a realistic floating lily pad with V-notch and upturned rim."""
    r_vals = np.linspace(0.005, radius, nr)
    a_vals = np.linspace(notch_angle * 0.5, 2 * math.pi - notch_angle * 0.5, na)

    c_center = _rgba("#558B2F")
    c_mid = _rgba("#2E7D32")
    c_rim = _rgba("#7CB342")

    verts = np.zeros((nr, na, 3), dtype=np.float32)
    colors = np.zeros((nr, na, 4), dtype=np.uint8)

    for i, r in enumerate(r_vals):
        t = i / (nr - 1)
        # Subtle dish depression in center + gently upturned outer rim
        y_val = 0.004 * (t ** 3) - 0.002 * math.sin(t * math.pi)
        col = _lerp_color(c_center, c_mid, np.array([min(1.0, t * 1.4)]))[0]
        if t > 0.82:
            col = _lerp_color(col.astype(np.float32), c_rim, np.array([(t - 0.82) / 0.18]))[0]
        for j, ang in enumerate(a_vals):
            wave = 0.0025 * math.sin(ang * 7.0) * (t ** 2)
            verts[i, j] = [r * math.cos(ang), y_val + wave, r * math.sin(ang)]
            colors[i, j] = col

    faces = _grid_faces(nr, na, closed_v=False)
    return _make_mesh(verts.reshape(-1, 3), faces, colors.reshape(-1, 4), roughness=0.38, double_sided=True)


def build_waterlily() -> trimesh.Scene:
    scene = trimesh.Scene()

    # Rippled pond water surface
    nr, na = 16, 40
    r_vals = np.linspace(0.002, 0.46, nr)
    a_vals = np.linspace(0, 2 * math.pi, na, endpoint=False)
    w_verts = np.zeros((nr, na, 3), dtype=np.float32)
    w_cols = np.zeros((nr, na, 4), dtype=np.uint8)
    c_deep, c_edge = _rgba("#0277BD"), _rgba("#4FC3F7")
    for i, r in enumerate(r_vals):
        t = i / (nr - 1)
        ripple = 0.003 * math.sin(t * math.pi * 6.0) * (1.0 - t)
        col = _lerp_color(c_deep, c_edge, np.array([t]))[0]
        for j, ang in enumerate(a_vals):
            w_verts[i, j] = [r * math.cos(ang), ripple, r * math.sin(ang)]
            w_cols[i, j] = col
    water = _make_mesh(
        w_verts.reshape(-1, 3),
        _grid_faces(nr, na, closed_v=True),
        w_cols.reshape(-1, 4),
        roughness=0.14,
        metallic=0.05,
        double_sided=True,
    )
    scene.add_geometry(water, node_name="pond_water")

    # 4 floating notched lily pads
    pad_specs = [
        (0.14, (-0.18, 0.008, 0.14), 0.7),
        (0.125, (0.20, 0.008, 0.12), 2.8),
        (0.115, (-0.15, 0.008, -0.19), 4.6),
        (0.105, (0.18, 0.008, -0.16), 5.6),
    ]
    for idx, (rad, pos, yaw) in enumerate(pad_specs):
        pad = _transform_mesh(_lily_pad(rad), ry=yaw, translate=pos)
        scene.add_geometry(pad, node_name=f"lotus_pad_{idx}")

    # Graceful curved lotus stem rising above water
    stem_pts = np.array([
        [0.0, 0.0, 0.0],
        [-0.01, 0.08, 0.01],
        [0.01, 0.18, -0.005],
        [0.0, 0.28, 0.0],
    ])
    scene.add_geometry(
        _curved_tube(stem_pts, [0.012, 0.011, 0.010, 0.009], "#2E7D32", "#689F38", sides=12, roughness=0.48),
        node_name="lotus_stem",
    )

    # Sculpted golden lotus seed pod (receptacle) at flower center
    pod = _lathe_pot(
        [(0.001, 0.27), (0.022, 0.285), (0.042, 0.325), (0.045, 0.342), (0.030, 0.344), (0.001, 0.342)],
        "#9E9D24",
        "#FBC02D",
        sides=20,
        roughness=0.45,
    )
    scene.add_geometry(pod, node_name="lotus_seed_pod")

    # Ring of golden stamens around the seed pod
    for s in range(18):
        ang = s * 2 * math.pi / 18
        st_pts = np.array([[0.040, 0.31, 0.0], [0.056, 0.335, 0.0], [0.058, 0.352, 0.0]])
        stamen = _curved_tube(st_pts, [0.0022, 0.0020, 0.0030], "#F57F17", "#FFF176", sides=6, roughness=0.4)
        scene.add_geometry(_transform_mesh(stamen, ry=ang), node_name=f"stamen_{s}")

    # 3 concentric tiers of deeply cupped lotus petals (22 petals total)
    tiers = [
        # (count, tilt_from_up, length, width, radius, y_offset, phase, base_col, tip_col)
        (6, 0.42, 0.115, 0.058, 0.032, 0.295, 0.0, "#FCE4EC", "#F06292"),
        (8, 0.78, 0.135, 0.068, 0.036, 0.288, 0.39, "#F8BBD0", "#E91E63"),
        (8, 1.15, 0.145, 0.070, 0.034, 0.280, 0.18, "#C2185B", "#F48FB1"),
    ]
    for t_idx, (count, tilt, p_len, p_wid, rad, y_off, phase, b_col, t_col) in enumerate(tiers):
        for k in range(count):
            ang = phase + k * 2 * math.pi / count
            petal = _petal_mesh(
                p_len,
                p_wid,
                cup=0.42,
                arch=0.14,
                tip_power=0.6,
                base_color=b_col,
                tip_color=t_col,
                roughness=0.30,
                nu=15,
                nv=11,
            )
            petal = _transform_mesh(petal, rx=-math.pi / 2 + tilt)
            petal = _transform_mesh(petal, translate=(0.0, y_off, rad), ry=ang)
            scene.add_geometry(petal, node_name=f"lotus_tier{t_idx}_petal_{k}")

    return scene


# ---------------------------------------------------------------------------
# 4. MEDICINAL HERB (medicinal.glb)
# ---------------------------------------------------------------------------
def build_medicinal() -> trimesh.Scene:
    scene = trimesh.Scene()

    # Natural soil mound + exposed golden rhizomes/roots at base
    soil = _lathe_pot(
        [(0.22, 0.0), (0.18, 0.022), (0.10, 0.042), (0.001, 0.05)],
        "#3E2723",
        "#5D4037",
        roughness=0.95,
    )
    scene.add_geometry(soil, node_name="herb_soil")

    rhizome_paths = [
        ([(0.0, 0.035, 0.0), (0.08, 0.032, 0.04), (0.14, 0.022, 0.09)], [0.022, 0.018, 0.008]),
        ([(0.0, 0.035, 0.0), (-0.07, 0.030, -0.05), (-0.13, 0.018, -0.08)], [0.020, 0.015, 0.007]),
        ([(0.0, 0.035, 0.0), (-0.05, 0.028, 0.08), (-0.10, 0.016, 0.14)], [0.018, 0.013, 0.006]),
    ]
    for idx, (pts, rads) in enumerate(rhizome_paths):
        scene.add_geometry(
            _curved_tube(pts, rads, "#E65100", "#FFB300", sides=10, roughness=0.68),
            node_name=f"rhizome_{idx}",
        )

    # Central + 2 branching herbal stems
    stems = [
        ([(0.0, 0.04, 0.0), (0.01, 0.25, 0.0), (-0.005, 0.50, 0.008), (0.0, 0.72, 0.0)], [0.013, 0.011, 0.008, 0.005]),
        ([(0.005, 0.22, 0.0), (0.09, 0.34, 0.06), (0.14, 0.48, 0.10)], [0.009, 0.007, 0.004]),
        ([(-0.004, 0.28, 0.0), (-0.09, 0.40, -0.06), (-0.14, 0.54, -0.09)], [0.009, 0.007, 0.004]),
    ]
    for idx, (pts, rads) in enumerate(stems):
        scene.add_geometry(
            _curved_tube(pts, rads, "#2E7D32", "#66BB6A", sides=10, roughness=0.48),
            node_name=f"herb_stem_{idx}",
        )

    # Opposite decussate lanceolate leaves along main stem + branches
    node_heights = [0.14, 0.26, 0.38, 0.50, 0.60]
    for n_idx, y_h in enumerate(node_heights):
        base_yaw = (n_idx % 2) * (math.pi / 2)
        scale = 1.0 - n_idx * 0.11
        for side in (0.0, math.pi):
            leaf = _petal_mesh(
                0.19 * scale,
                0.068 * scale,
                cup=0.14,
                arch=0.10,
                curl_tip=0.05,
                tip_power=0.55,
                base_color="#1B5E20",
                mid_color="#2E7D32",
                tip_color="#81C784",
                roughness=0.34,
            )
            leaf = _transform_mesh(leaf, rx=-0.32, ry=base_yaw + side, translate=(0.0, y_h, 0.0))
            scene.add_geometry(leaf, node_name=f"herb_leaf_{n_idx}_{int(side)}")

    # Small white/lavender herbal flower clusters at stem tips
    tip_positions = [(0.0, 0.72, 0.0), (0.14, 0.48, 0.10), (-0.14, 0.54, -0.09)]
    for b_idx, tip in enumerate(tip_positions):
        center = _sphere_mesh(0.015, "#FBC02D", "#FFF176", roughness=0.4)
        scene.add_geometry(_transform_mesh(center, translate=tip), node_name=f"herb_center_{b_idx}")
        for p in range(5):
            ang = p * 2 * math.pi / 5
            pet = _petal_mesh(
                0.048,
                0.024,
                cup=0.18,
                arch=0.08,
                base_color="#CE93D8",
                mid_color="#F3E5F5",
                tip_color="#FFFFFF",
                roughness=0.35,
            )
            pet = _transform_mesh(pet, rx=-0.35, ry=ang, translate=tip)
            scene.add_geometry(pet, node_name=f"herb_flower_{b_idx}_p{p}")

    return scene


# ---------------------------------------------------------------------------
# 5. SAMPLE PLANT (sample_plant.glb)
# ---------------------------------------------------------------------------
def build_sample() -> trimesh.Scene:
    scene = trimesh.Scene()
    pot = _lathe_pot(
        [(0.001, 0.0), (0.11, 0.0), (0.14, 0.16), (0.145, 0.18), (0.125, 0.18)],
        "#5D4037",
        "#8D6E63",
        roughness=0.72,
    )
    scene.add_geometry(pot, node_name="sample_pot")

    stem_pts = np.array([[0.0, 0.16, 0.0], [0.008, 0.34, 0.0], [0.0, 0.56, 0.0]])
    scene.add_geometry(
        _curved_tube(stem_pts, [0.014, 0.011, 0.007], "#2E7D32", "#558B2F", sides=10),
        node_name="sample_stem",
    )

    for i in range(6):
        ang = i * 2 * math.pi / 6
        leaf = _petal_mesh(
            0.21,
            0.075,
            cup=0.16,
            arch=0.14,
            curl_tip=0.06,
            base_color="#1B5E20",
            mid_color="#388E3C",
            tip_color="#81C784",
            roughness=0.34,
        )
        scene.add_geometry(
            _transform_mesh(leaf, rx=-0.35, ry=ang, translate=(0.0, 0.24 + (i % 2) * 0.08, 0.0)),
            node_name=f"sample_leaf_{i}",
        )

    center = _sphere_mesh(0.026, "#F57F17", "#FDD835", roughness=0.45)
    scene.add_geometry(_transform_mesh(center, translate=(0.0, 0.57, 0.0)), node_name="sample_center")
    for p in range(8):
        ang = p * 2 * math.pi / 8
        pet = _petal_mesh(
            0.095,
            0.044,
            cup=0.22,
            arch=0.10,
            base_color="#F57F17",
            mid_color="#FFCA28",
            tip_color="#FFF59D",
            roughness=0.32,
        )
        scene.add_geometry(
            _transform_mesh(pet, rx=-0.3, ry=ang, translate=(0.0, 0.56, 0.0)),
            node_name=f"sample_petal_{p}",
        )
    return scene


def main() -> None:
    BACKEND_MODELS_DIR.mkdir(parents=True, exist_ok=True)
    FRONTEND_MODELS_DIR.mkdir(parents=True, exist_ok=True)

    builders = {
        "orchid.glb": build_orchid,
        "rose.glb": build_rose,
        "waterlily.glb": build_waterlily,
        "medicinal.glb": build_medicinal,
        "sample_plant.glb": build_sample,
    }

    for filename, builder in builders.items():
        scene = builder()
        # Center horizontally around X=0, Z=0 and rest cleanly at Y=0
        bounds = scene.bounds
        shift = np.array([
            -(bounds[0][0] + bounds[1][0]) * 0.5,
            -bounds[0][1],
            -(bounds[0][2] + bounds[1][2]) * 0.5,
        ])
        mat = np.eye(4)
        mat[:3, 3] = shift
        scene.apply_transform(mat)

        out_backend = BACKEND_MODELS_DIR / filename
        out_frontend = FRONTEND_MODELS_DIR / filename
        scene.export(out_backend)
        shutil.copy2(out_backend, out_frontend)

        size_kb = out_backend.stat().st_size / 1024.0
        ext = np.round(scene.extents, 3)
        print(f"Generated {filename:18s} | {len(scene.geometry):2d} meshes | {size_kb:6.1f} KB | extents={ext}")


if __name__ == "__main__":
    main()
