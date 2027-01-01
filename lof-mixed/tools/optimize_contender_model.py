#!/usr/bin/env python3
"""Reduce the vertex count of the shipped contender model without moving
its texture, skeleton or material.

Model under optimization (default):
    assets/models/contender/contender.glb
    -- the animated, rigidly-skinned character used by
       scripts/character/contender_visuals.gd.  It is a single primitive
       (8,637 vertices / 12,916 triangles originally), rigidly bound to
       13 of its 14 bones (exactly one bone with weight 1.0 per vertex),
       with one embedded 1024x1024 atlas PNG.

Why a plain Blender "merge by distance" / "remesh" is not safe here
--------------------------------------------------------------------
* Every vertex is rigidly skinned to exactly one bone and no triangle mixes
  bones, so any collapse across a bone boundary would tear when animated.
* 2,119 of the 8,637 vertices are positional duplicates (UV seams, sharp
  edges, pole fans, shared island borders).  Welding them blindly would
  destroy material seams/normals and the UV-region logic of the recolor
  shader in contender_visuals.gd (eye mask, neutral/gap/accent masks all
  key on atlas UV rectangles).
* A remesh would discard the authored UVs entirely; the shader paints by
  UV region, so the texture would have to be re-authored by hand.

Method (quadric edge collapse, per UV/bone island)
--------------------------------------------------
The indexed mesh is split into its 104 connected islands.  Each island is
decimated independently (islands never merge, so skinning and UV seams can
never be mixed), with Garland-Heckbert quadric costs for ordering.  Every
surviving vertex is an *original* vertex with its original position, UV,
normal and bone -- collapses are endpoint-only, never to invented points.
That makes cumulative drift impossible and keeps every kept attribute
byte-identical to the source.

Guards (a collapse is rejected if any fails)
--------------------------------------------
* link condition (topology stays manifold-with-boundary);
* no collapse of an interior edge joining two boundary vertices
  (that twists narrow ribbon/band islands and panel corners);
* protected vertices (island-boundary vertices, and vertices whose
  position is duplicated in another island) are never moved, and a
  protected boundary vertex may only be removed when its chord deviation
  along its boundary loop is <= --boundary-tol (protects corners/seams);
* local Hausdorff guard: the removed vertex must lie within --dev-tol of
  the new surface formed by its rewired triangles;
* normal-field guards: the interpolated shading normal at a removed
  vertex must stay within --normal-tol degrees of its original normal,
  and no rewired triangle may contain an edge whose endpoint normals
  differ by more than --normal-span-tol degrees.  Positional tolerance
  alone is not enough on this model: removing a few millimetres of a
  crease band (where the surface normal rotates ~90 degrees over a
  short distance, e.g. the head-dome side band) leaves a visible
  shading scratch/inch-perfect painted line kink even though every
  vertex stays within tolerance.  These two guards were calibrated
  against head close-up renders (see the report); without them the
  same settings produced a scratch line and a rim notch on the dome;
* no new edge longer than 2x the longest original edge of its island
  (prevents pole-fan stretching);
* no triangle normal flip (dot < 0.4), no sliver collapse, no UV-area
  sign flip (texture cannot invert/smear across an island);
* ordering penalties steer collapses away from painted detail: edges near
  strong atlas gradients (in both the embedded painted atlas and the
  neutral atlas beside the GLB, whose layout the game shader also reads)
  and long UV edges are deprioritised, as are boundary edges.

Targets are per island (keep 35% of vertices, at least 55% for islands
under 70 vertices, never below 8) but the guards above stop each island
earlier whenever the next collapse would exceed the deviation budget, so
the result is the smallest mesh this method can reach inside the budget
rather than a blind ratio.  See
report/CONTENDER_VERTEX_OPTIMIZATION_AR.md for the calibration sweep.

The output GLB preserves the scene graph, skin, inverse bind matrices,
material, sampler and the embedded PNG byte-for-byte; only the geometry
accessor counts (and POSITION min/max) change.  Accessor component types
are kept identical to the source (float32 attributes, uint8 joints,
uint16 indices).

Usage (from the project root, i.e. the folder containing project.godot):
    python3 tools/optimize_contender_model.py \\
        --input assets/models/contender/contender.glb \\
        --output assets/models/contender/contender.glb

Requires numpy + Pillow (same as tools/generate_textures.py).
"""
import argparse
import hashlib
import heapq
import io
import json
import math
import struct
import sys
import time
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

COMPONENT_TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
TYPE_COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# --------------------------------------------------------------------------
# glTF binary container helpers (single-primitive model, no extensions)
# --------------------------------------------------------------------------
def parse_glb(data):
    if data[:4] != b"glTF":
        raise ValueError("not a GLB file")
    length = struct.unpack_from("<I", data, 8)[0]
    offset = 12
    gltf = None
    binary = None
    while offset < length:
        chunk_len, chunk_type = struct.unpack_from("<I4s", data, offset)
        chunk = data[offset + 8: offset + 8 + chunk_len]
        if chunk_type == b"JSON":
            gltf = json.loads(chunk)
        elif chunk_type == b"BIN\x00":
            binary = chunk
        offset += 8 + chunk_len
    if gltf is None or binary is None:
        raise ValueError("GLB is missing its JSON or BIN chunk")
    return gltf, binary


def get_accessor(gltf, binary, index):
    accessor = gltf["accessors"][index]
    view = gltf["bufferViews"][accessor["bufferView"]]
    offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    dtype = COMPONENT_TYPES[accessor["componentType"]]
    count = TYPE_COMPONENTS[accessor["type"]]
    flat = np.frombuffer(binary, dtype=dtype, count=accessor["count"] * count, offset=offset)
    if count > 1:
        return flat.reshape(accessor["count"], count).copy()
    return flat.copy()


def uv_signed_area(uv_list):
    (x0, y0), (x1, y1), (x2, y2) = uv_list
    return 0.5 * ((x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0))


def point_triangle_distance(point, a, b, c):
    """Exact distance from a point to a triangle (projection + edge cases)."""
    ab = b - a
    ac = c - a
    ap = point - a
    d00 = float(ab @ ab)
    d01 = float(ab @ ac)
    d11 = float(ac @ ac)
    d20 = float(ap @ ab)
    d21 = float(ap @ ac)
    denom = d00 * d11 - d01 * d01
    if denom > 1e-20:
        v = (d11 * d20 - d01 * d21) / denom
        w = (d00 * d21 - d01 * d20) / denom
        if v >= 0 and w >= 0 and v + w <= 1:
            return float(np.linalg.norm(point - (a + v * ab + w * ac)))
    best = math.inf
    for p0, p1 in ((a, b), (b, c), (c, a)):
        edge = p1 - p0
        t = float(np.clip(float((point - p0) @ edge) / max(float(edge @ edge), 1e-20), 0.0, 1.0))
        best = min(best, float(np.linalg.norm(point - (p0 + t * edge))))
    return best



def closest_point_triangle(point, a, b, c):
    """Closest point on triangle abc to point, with barycentric weights."""
    ab = b - a
    ac = c - a
    ap = point - a
    d00 = float(ab @ ab)
    d01 = float(ab @ ac)
    d11 = float(ac @ ac)
    d20 = float(ap @ ab)
    d21 = float(ap @ ac)
    denom = d00 * d11 - d01 * d01
    if denom > 1e-20:
        v = (d11 * d20 - d01 * d21) / denom
        w = (d00 * d21 - d01 * d20) / denom
        if v >= 0 and w >= 0 and v + w <= 1:
            return a + v * ab + w * ac, (1.0 - v - w, v, w)
    best = None
    best_w = None
    best_d = math.inf
    for (p0, p1, w0, w1) in ((a, b, (1.0, 0.0, 0.0), (0.0, 1.0, 0.0)),
                             (b, c, (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)),
                             (c, a, (0.0, 0.0, 1.0), (1.0, 0.0, 0.0))):
        edge = p1 - p0
        t = float(np.clip(float((point - p0) @ edge) / max(float(edge @ edge), 1e-20), 0.0, 1.0))
        q = p0 + t * edge
        d = float(np.linalg.norm(point - q))
        if d < best_d:
            best_d = d
            best = q
            best_w = tuple(w0[i] * (1.0 - t) + w1[i] * t for i in range(3))
    return best, best_w


# --------------------------------------------------------------------------
# Per-island quadric edge-collapse decimator
# --------------------------------------------------------------------------
class IslandDecimator:
    """Edge-collapse decimation of one connected island (endpoint-only)."""

    def __init__(self, pos, nor, uv, tris, seam_lock, vert_grad,
                 boundary_tol=0.001, flip_dot=0.4, dev_tol=0.003,
                 normal_tol_deg=20.0, normal_span_deg=60.0):
        self.pos = pos.copy()
        self.nor = nor.copy()
        self.uv = uv.copy()
        self.tris = [list(map(int, t)) for t in tris]
        self.n = len(pos)
        self.m = len(tris)
        self.alive = np.ones(self.n, dtype=bool)
        self.tri_alive = np.ones(self.m, dtype=bool)
        self.seam_lock = seam_lock.copy()
        self.vert_grad = vert_grad.copy()
        self.boundary_tol = boundary_tol
        self.flip_dot = flip_dot
        self.dev_tol = dev_tol
        self.normal_tol_deg = normal_tol_deg
        self.normal_span_deg = normal_span_deg
        # No rewired edge may exceed 2x the longest original edge here.
        edge_lengths = [
            float(np.linalg.norm(self.pos[a] - self.pos[b]))
            for t in self.tris
            for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0]))
        ]
        self.max_new_edge = 2.0 * (max(edge_lengths) if edge_lengths else 0.0)

        self.vert_tris = [set() for _ in range(self.n)]
        for ti, t in enumerate(self.tris):
            for v in t:
                self.vert_tris[v].add(ti)
        self.neighbors = [set() for _ in range(self.n)]
        for t in self.tris:
            for a in t:
                for b in t:
                    if b != a:
                        self.neighbors[a].add(b)
        edge_use = defaultdict(int)
        for t in self.tris:
            for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
                edge_use[tuple(sorted((a, b)))] += 1
        self.is_boundary = np.zeros(self.n, dtype=bool)
        for (a, b), count in edge_use.items():
            if count == 1:
                self.is_boundary[a] = True
                self.is_boundary[b] = True
        # Protected = on this island's boundary, or position-duplicated in
        # another island (seam-locked).  Protected vertices never move.
        self.protected = self.is_boundary | self.seam_lock

        # Area-weighted plane quadrics (Garland & Heckbert).
        self.quadric = np.zeros((self.n, 4, 4))
        self.quadric_weight = np.zeros(self.n)
        for t in self.tris:
            a, b, c = (self.pos[x] for x in t)
            normal = np.cross(b - a, c - a)
            area = 0.5 * float(np.linalg.norm(normal))
            if area < 1e-14:
                continue
            normal = normal / np.linalg.norm(normal)
            plane = np.array([normal[0], normal[1], normal[2], -float(normal @ a)])
            weighted = np.outer(plane, plane) * area
            for v in t:
                self.quadric[v] += weighted
                self.quadric_weight[v] += area
        self.version = np.zeros(self.n, dtype=int)
        self.alive_count = self.n
        self.stats = Counter()

    def placement(self, u, v):
        """Endpoint-only placement.  Returns (ordering_cost, raw, t)."""
        quadric = self.quadric[u] + self.quadric[v]
        pu, pv = self.pos[u], self.pos[v]

        def cost(t):
            point = pu * (1.0 - t) + pv * t
            homogeneous = np.array([point[0], point[1], point[2], 1.0])
            return float(homogeneous @ quadric @ homogeneous)

        u_protected = bool(self.protected[u])
        v_protected = bool(self.protected[v])
        if u_protected and not v_protected:
            t = 0.0
        elif v_protected and not u_protected:
            t = 1.0
        else:
            t = 0.0 if cost(0.0) <= cost(1.0) else 1.0
        raw = cost(t)
        weight = 1.0 + 8.0 * max(self.vert_grad[u], self.vert_grad[v])
        uv_len = float(np.linalg.norm(self.uv[u] - self.uv[v]))
        if uv_len > 0.03:
            weight *= 1.0 + (uv_len - 0.03) * 8.0
        if self.is_boundary[u] or self.is_boundary[v]:
            weight *= 20.0
        return raw * weight, raw, t

    def boundary_neighbors(self, x):
        edge_use = Counter()
        for ti in self.vert_tris[x]:
            if not self.tri_alive[ti]:
                continue
            t = self.tris[ti]
            for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
                edge_use[tuple(sorted((a, b)))] += 1
        result = []
        for (a, b), count in edge_use.items():
            if count == 1:
                if a == x:
                    result.append(b)
                elif b == x:
                    result.append(a)
        return result

    @staticmethod
    def triangle_quality(pts):
        a, b, c = pts
        area = 0.5 * float(np.linalg.norm(np.cross(b - a, c - a)))
        per2 = float(np.linalg.norm(b - a) ** 2 + np.linalg.norm(c - b) ** 2
                     + np.linalg.norm(a - c) ** 2)
        quality = (4.0 * math.sqrt(3.0) * area / per2) if per2 > 0 else 0.0
        return quality, area

    def can_collapse(self, u, v, t):
        # Link condition: common neighbours must be exactly the vertices
        # opposite the edge in its incident triangles.
        common = self.neighbors[u] & self.neighbors[v]
        opposite = set()
        n_edge_tris = 0
        for ti in self.vert_tris[u]:
            if not self.tri_alive[ti]:
                continue
            tri = self.tris[ti]
            if v in tri:
                n_edge_tris += 1
                for x in tri:
                    if x != u and x != v:
                        opposite.add(x)
        if common != opposite or n_edge_tris == 0 or n_edge_tris > 2:
            return False, "link"
        # Never collapse an interior edge joining two boundary vertices:
        # that deletes a boundary-loop point sideways and twists ribbons.
        if self.is_boundary[u] and self.is_boundary[v] and n_edge_tris != 1:
            return False, "cross_boundary"

        new_pos = self.pos[u] * (1.0 - t) + self.pos[v] * t
        new_uv = self.uv[u] * (1.0 - t) + self.uv[v] * t
        if t == 0.0:
            removed, kept = v, u
        elif t == 1.0:
            removed, kept = u, v
        else:  # pragma: no cover - endpoint-only placement never lands here
            removed = kept = None

        # Removing a protected boundary vertex: only along its own loop,
        # only with tiny chord deviation; seam-locked interior vertices
        # and boundary chain ends are never removed.
        if removed is not None and self.protected[removed]:
            if not self.is_boundary[removed]:
                return False, "seam_remove"
            loop = self.boundary_neighbors(removed)
            if len(loop) != 2:
                return False, "boundary_end"
            p0, p1, pr = self.pos[loop[0]], self.pos[loop[1]], self.pos[removed]
            segment = p1 - p0
            seg_len2 = float(segment @ segment)
            tt = 0.0 if seg_len2 < 1e-18 else max(
                0.0, min(1.0, float((pr - p0) @ segment) / seg_len2))
            if float(np.linalg.norm(pr - (p0 + tt * segment))) > self.boundary_tol:
                return False, "boundary_chord"

        # Flip / sliver / UV-inversion checks on every affected triangle.
        for ti in self.vert_tris[u] | self.vert_tris[v]:
            if not self.tri_alive[ti]:
                continue
            tri = self.tris[ti]
            if u in tri and v in tri:
                continue
            pts_old = [self.pos[x] for x in tri]
            normal_old = np.cross(pts_old[1] - pts_old[0], pts_old[2] - pts_old[0])
            len_old = float(np.linalg.norm(normal_old))
            if len_old < 1e-15:
                continue
            normal_old = normal_old / len_old
            pts_new = [new_pos if x in (u, v) else self.pos[x] for x in tri]
            if self.normal_span_deg > 0 and removed is not None:
                nors_new = [self.nor[kept] if x in (u, v) else self.nor[x] for x in tri]
                worst_angle = 0.0
                for i1 in range(3):
                    for i2 in range(i1 + 1, 3):
                        cosang = float(np.clip(float(nors_new[i1] @ nors_new[i2]), -1.0, 1.0))
                        worst_angle = max(worst_angle, math.degrees(math.acos(cosang)))
                if worst_angle > self.normal_span_deg:
                    return False, "normal_span"
            q_old, _ = self.triangle_quality(pts_old)
            q_new, area_new = self.triangle_quality(pts_new)
            if area_new < 1e-12:
                return False, "flip"
            normal_new = np.cross(pts_new[1] - pts_new[0], pts_new[2] - pts_new[0])
            len_new = float(np.linalg.norm(normal_new))
            if len_new < 1e-15 or float((normal_new / len_new) @ normal_old) < self.flip_dot:
                return False, "flip"
            if q_new < min(0.06, 0.3 * q_old):
                return False, "sliver"
            old_uv_area = uv_signed_area([self.uv[x] for x in tri])
            if abs(old_uv_area) > 1e-9:
                new_uv_list = [new_uv if x in (u, v) else self.uv[x] for x in tri]
                if uv_signed_area(new_uv_list) * old_uv_area <= 0:
                    return False, "uvflip"

        if removed is not None:
            # Long-edge guard on every rewired edge.
            for ti in self.vert_tris[removed]:
                if not self.tri_alive[ti]:
                    continue
                tri = self.tris[ti]
                if u in tri and v in tri:
                    continue
                for x in tri:
                    if x != removed and x != kept:
                        if float(np.linalg.norm(new_pos - self.pos[x])) > self.max_new_edge:
                            return False, "long_edge"
            # Local Hausdorff guard: removed vertex must stay within
            # dev_tol of the new (rewired) surface.
            removed_pos = self.pos[removed]
            best = math.inf
            for ti in self.vert_tris[removed]:
                if not self.tri_alive[ti]:
                    continue
                tri = self.tris[ti]
                if u in tri and v in tri:
                    continue
                pts_new = [new_pos if x in (u, v) else self.pos[x] for x in tri]
                best = min(best, point_triangle_distance(
                    removed_pos, pts_new[0], pts_new[1], pts_new[2]))
            if best > self.dev_tol:
                return False, "deviation"
            # Normal-deviation guard: shading normal at the removed vertex,
            # interpolated over the rewired triangles, must stay close to
            # its original normal (see module docstring).
            if self.normal_tol_deg > 0:
                removed_nor = self.nor[removed]
                best_angle = math.inf
                for ti in self.vert_tris[removed]:
                    if not self.tri_alive[ti]:
                        continue
                    tri = self.tris[ti]
                    if u in tri and v in tri:
                        continue
                    pts_new = [new_pos if x in (u, v) else self.pos[x] for x in tri]
                    nors_new = [self.nor[kept] if x in (u, v) else self.nor[x] for x in tri]
                    _, bary = closest_point_triangle(
                        removed_pos, pts_new[0], pts_new[1], pts_new[2])
                    interp = bary[0] * nors_new[0] + bary[1] * nors_new[1] + bary[2] * nors_new[2]
                    ilen = float(np.linalg.norm(interp))
                    if ilen < 1e-12:
                        continue
                    interp = interp / ilen
                    cosang = float(np.clip(float(interp @ removed_nor), -1.0, 1.0))
                    best_angle = min(best_angle, math.degrees(math.acos(cosang)))
                if best_angle > self.normal_tol_deg:
                    return False, "normal_dev"
        return True, ""

    def collapse(self, u, v, t):
        new_pos = self.pos[u] * (1.0 - t) + self.pos[v] * t
        new_uv = self.uv[u] * (1.0 - t) + self.uv[v] * t
        new_nor = self.nor[u] * (1.0 - t) + self.nor[v] * t
        length = float(np.linalg.norm(new_nor))
        if length > 1e-12:
            new_nor = new_nor / length
        self.pos[u] = new_pos
        self.uv[u] = new_uv
        self.nor[u] = new_nor
        for ti in list(self.vert_tris[v]):
            if not self.tri_alive[ti]:
                continue
            tri = self.tris[ti]
            if u in tri:
                self.tri_alive[ti] = False
                for x in tri:
                    self.vert_tris[x].discard(ti)
            else:
                self.tris[ti] = [u if x == v else x for x in tri]
                self.vert_tris[v].discard(ti)
                self.vert_tris[u].add(ti)
        self.alive[v] = False
        self.alive_count -= 1
        self.quadric[u] += self.quadric[v]
        self.quadric_weight[u] += self.quadric_weight[v]
        for x in set(self.neighbors[u]) | set(self.neighbors[v]) | {u}:
            if x == v:
                continue
            neighbours = set()
            for ti in self.vert_tris[x]:
                if self.tri_alive[ti]:
                    for y in self.tris[ti]:
                        if y != x:
                            neighbours.add(y)
            self.neighbors[x] = neighbours
        self.neighbors[v] = set()
        self.vert_tris[v] = set()
        self.version[u] += 1
        self.stats["collapsed"] += 1

    def run(self, target_count):
        heap = []
        counter = 0
        edges = set()
        for tri in self.tris:
            for a, b in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
                edges.add(tuple(sorted((a, b))))
        for a, b in sorted(edges):
            cost, _, _ = self.placement(a, b)
            heapq.heappush(heap, (cost, counter, a, b, self.version[a], self.version[b]))
            counter += 1
        while self.alive_count > target_count and heap:
            _, _, u, v, vu, vv = heapq.heappop(heap)
            if not self.alive[u] or not self.alive[v] or u == v:
                continue
            if vu != self.version[u] or vv != self.version[v]:
                continue
            if v not in self.neighbors[u]:
                continue
            _, _, t = self.placement(u, v)
            ok, why = self.can_collapse(u, v, t)
            if not ok:
                self.stats[why] += 1
                continue
            self.collapse(u, v, t)
            for nb in sorted(self.neighbors[u]):
                if not self.alive[nb] or nb == u:
                    continue
                a, b = (u, nb) if u < nb else (nb, u)
                cost, _, _ = self.placement(a, b)
                heapq.heappush(heap, (cost, counter, a, b, self.version[a], self.version[b]))
                counter += 1
        return self.alive_count


# --------------------------------------------------------------------------
# Whole-model driver
# --------------------------------------------------------------------------
def atlas_gradient_map(image_array):
    """Per-texel paint-detail strength (local max gradient in a 5x5 window)."""
    tex = image_array.astype(np.float64) / 255.0
    grad_x = np.zeros(tex.shape[:2])
    grad_y = np.zeros(tex.shape[:2])
    grad_x[:, 1:-1] = np.abs(tex[:, 2:] - tex[:, :-2]).max(axis=2)
    grad_y[1:-1, :] = np.abs(tex[2:] - tex[:-2]).max(axis=2)
    grad = grad_x + grad_y
    padded = np.pad(grad, 2, mode="edge")
    local_max = np.zeros_like(grad)
    for dy in range(5):
        for dx in range(5):
            local_max = np.maximum(local_max, padded[dy:dy + grad.shape[0], dx:dx + grad.shape[1]])
    return local_max


def decimate_model(pos, nor, uv, tris, bone, vert_grad,
                   keep_frac=0.35, small_keep_frac=0.55, min_keep=8,
                   dev_tol=0.003, boundary_tol=0.001, normal_tol_deg=20.0,
                   normal_span_deg=60.0, verbose=True):
    count = len(pos)
    parent = list(range(count))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for tri in tris:
        for a, b in ((tri[0], tri[1]), (tri[1], tri[2])):
            ra, rb = find(int(a)), find(int(b))
            if ra != rb:
                parent[rb] = ra
    components = defaultdict(list)
    for i in range(count):
        components[find(i)].append(i)
    comp_tris = defaultdict(list)
    for ti, tri in enumerate(tris):
        comp_tris[find(int(tri[0]))].append(ti)

    comp_of = np.zeros(count, dtype=int)
    for ci, (_, vids) in enumerate(components.items()):
        for v in vids:
            comp_of[v] = ci
    position_to_comps = defaultdict(set)
    for i, point in enumerate(pos):
        position_to_comps[point.tobytes()].add(comp_of[i])
    seam_lock = np.array([len(position_to_comps[point.tobytes()]) > 1 for point in pos])

    out_pos, out_nor, out_uv, out_bone, out_tris = [], [], [], [], []
    total_stats = Counter()
    per_component = []
    started = time.time()
    ordered = sorted(components.items(), key=lambda kv: (-len(kv[1]), kv[0]))
    for ci, (root, vids) in enumerate(ordered):
        vids = np.array(vids)
        local_index = {g: i for i, g in enumerate(vids)}
        local_tris = np.array(
            [[local_index[int(x)] for x in tris[ti]] for ti in comp_tris[root]], dtype=int)
        local_bone = bone[vids]
        if len(set(local_bone.tolist())) != 1:
            raise ValueError("internal error: an island mixes skinning bones")
        n_local = len(vids)
        decimator = None
        if n_local > min_keep:
            fraction = keep_frac
            if small_keep_frac is not None and n_local < 70:
                fraction = max(keep_frac, small_keep_frac)
            target = min(n_local - 1, max(min_keep, int(round(n_local * fraction))))
            decimator = IslandDecimator(
                pos[vids], nor[vids], uv[vids], local_tris,
                seam_lock[vids], vert_grad[vids],
                boundary_tol=boundary_tol, dev_tol=dev_tol,
                normal_tol_deg=normal_tol_deg, normal_span_deg=normal_span_deg)
            decimator.run(target)
            total_stats.update(decimator.stats)
        if decimator is None:
            base = len(out_pos)
            out_pos.extend(pos[vids].tolist())
            out_nor.extend(nor[vids].tolist())
            out_uv.extend(uv[vids].tolist())
            out_bone.extend([int(local_bone[0])] * n_local)
            for tri in local_tris:
                out_tris.append([base + int(x) for x in tri])
            per_component.append((n_local, n_local, len(local_tris), int(local_bone[0])))
            if verbose:
                print(f"  island {ci}: bone={int(local_bone[0])} {n_local} verts (kept intact)")
            continue
        used = set()
        for ti, tri in enumerate(decimator.tris):
            if decimator.tri_alive[ti]:
                used.update(tri)
        kept = [i for i in range(n_local) if decimator.alive[i] and i in used]
        remap = {old: j for j, old in enumerate(kept)}
        base = len(out_pos)
        for old in kept:
            out_pos.append(decimator.pos[old].tolist())
            out_nor.append(decimator.nor[old].tolist())
            out_uv.append(decimator.uv[old].tolist())
            out_bone.append(int(local_bone[0]))
        n_tris = 0
        for ti, tri in enumerate(decimator.tris):
            if decimator.tri_alive[ti]:
                out_tris.append([base + remap[x] for x in tri])
                n_tris += 1
        per_component.append((n_local, len(kept), n_tris, int(local_bone[0])))
        if verbose:
            print(f"  island {ci}: bone={int(local_bone[0])} verts {n_local}->{len(kept)} "
                  f"tris {len(local_tris)}->{n_tris} stats={dict(decimator.stats)} "
                  f"({time.time() - started:.1f}s)")
    return (np.array(out_pos, dtype=np.float64), np.array(out_nor, dtype=np.float64),
            np.array(out_uv, dtype=np.float64), np.array(out_tris, dtype=np.int64),
            np.array(out_bone, dtype=np.int64), total_stats, per_component)


# --------------------------------------------------------------------------
# GLB writer (preserves everything except geometry accessor counts)
# --------------------------------------------------------------------------
def build_glb(gltf, binary, new_pos, new_nor, new_uv, new_bone, new_tris):
    """Rebuild the GLB with new geometry arrays in the original layout.

    Accessors/bufferViews keep their original indices and component types:
    0 POSITION, 1 NORMAL, 2 TEXCOORD_0, 3 JOINTS_0, 4 WEIGHTS_0,
    5 indices, 6 embedded image (bufferView 6), 7 inverse bind matrices
    (bufferView 7).  Image and IBM payloads are copied byte-for-byte.
    """
    # new_bone holds the dominant bone per kept vertex (slot 0, weight 1.0;
    # the model is rigidly skinned -- enforced by main()).
    verts = len(new_pos)
    joints = np.zeros((verts, 4), dtype=np.uint8)
    joints[:, 0] = new_bone.astype(np.uint8)
    weights = np.zeros((verts, 4), dtype=np.float32)
    weights[:, 0] = 1.0
    indices = new_tris.reshape(-1).astype(
        np.uint16 if verts < 65536 else np.uint32)
    payloads = [
        new_pos.astype(np.float32).tobytes(),
        new_nor.astype(np.float32).tobytes(),
        new_uv.astype(np.float32).tobytes(),
        joints.tobytes(),
        weights.tobytes(),
        indices.tobytes(),
    ]
    # Original image (bufferView 6) and IBM (bufferView 7) payloads.
    for view_index in (6, 7):
        view = gltf["bufferViews"][view_index]
        start = view.get("byteOffset", 0)
        payloads.append(binary[start:start + view["byteLength"]])

    targets = [34962, 34962, 34962, 34962, 34962, 34963, None, None]
    new_binary = bytearray()
    new_views = []
    for payload, target in zip(payloads, targets):
        while len(new_binary) % 4:
            new_binary.append(0)
        view = {"buffer": 0, "byteLength": len(payload), "byteOffset": len(new_binary)}
        if target is not None:
            view["target"] = target
        new_views.append(view)
        new_binary.extend(payload)
    while len(new_binary) % 4:
        new_binary.append(0)

    gltf = json.loads(json.dumps(gltf))  # deep copy, preserves key order
    gltf["bufferViews"] = new_views
    gltf["buffers"] = [{"byteLength": len(new_binary)}]
    counts = [verts, verts, verts, verts, verts, len(indices), gltf["accessors"][6]["count"]]
    for accessor, count in zip(gltf["accessors"], counts):
        accessor["count"] = int(count)
    gltf["accessors"][5]["componentType"] = 5123 if verts < 65536 else 5125
    gltf["accessors"][0]["min"] = [float(v) for v in new_pos.min(axis=0)]
    gltf["accessors"][0]["max"] = [float(v) for v in new_pos.max(axis=0)]
    generator = gltf.get("asset", {}).get("generator", "")
    note = "LOF contender QEM vertex optimization (tools/optimize_contender_model.py)"
    if note not in generator:
        gltf["asset"]["generator"] = (generator + " + " + note).strip(" +")

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    total_length = 12 + 8 + len(json_bytes) + 8 + len(new_binary)
    out = bytearray()
    out += struct.pack("<4sII", b"glTF", 2, total_length)
    out += struct.pack("<I4s", len(json_bytes), b"JSON") + json_bytes
    out += struct.pack("<I4s", len(new_binary), b"BIN\x00") + new_binary
    return bytes(out)


def validate_glb(original_gltf, original_binary, new_data, expected_verts, expected_tris):
    """Re-parse the written file and check the invariants that matter."""
    gltf, binary = parse_glb(new_data)
    problems = []
    pos = get_accessor(gltf, binary, 0)
    joints = get_accessor(gltf, binary, 3)
    weights = get_accessor(gltf, binary, 4)
    indices = get_accessor(gltf, binary, 5)
    if len(pos) != expected_verts:
        problems.append(f"vertex count {len(pos)} != {expected_verts}")
    if len(indices) // 3 != expected_tris:
        problems.append(f"triangle count {len(indices) // 3} != {expected_tris}")
    if indices.size and int(indices.max()) >= len(pos):
        problems.append("index out of range")
    if not np.allclose(weights.sum(axis=1), 1.0):
        problems.append("skin weights do not sum to 1")
    if np.any((weights > 1e-6).sum(axis=1) != 1):
        problems.append("a vertex is not rigidly bound to exactly one bone")
    tris = indices.reshape(-1, 3)
    a, b, c = (pos[tris[:, 0]].astype(np.float64), pos[tris[:, 1]].astype(np.float64),
               pos[tris[:, 2]].astype(np.float64))
    areas = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
    if np.any(areas <= 0):
        problems.append("degenerate triangle present")
    for key in ("nodes", "skins", "materials", "textures", "samplers", "scenes", "scene"):
        if gltf.get(key) != original_gltf.get(key):
            problems.append(f"glTF '{key}' changed")
    for key in ("images",):
        if gltf.get(key) != original_gltf.get(key):
            problems.append(f"glTF '{key}' changed")
    def payload(g, bin_data, view_index):
        view = g["bufferViews"][view_index]
        start = view.get("byteOffset", 0)
        return bin_data[start:start + view["byteLength"]]
    if payload(gltf, binary, 6) != payload(original_gltf, original_binary, 6):
        problems.append("embedded texture bytes changed")
    if payload(gltf, binary, 7) != payload(original_gltf, original_binary, 7):
        problems.append("inverse bind matrix bytes changed")
    return problems


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    here = Path(__file__).resolve().parent
    default_input = here.parent / "assets" / "models" / "contender" / "contender.glb"
    parser.add_argument("--input", type=Path, default=default_input,
                        help="source GLB (default: %(default)s)")
    parser.add_argument("--output", type=Path, default=None,
                        help="destination GLB (default: overwrite --input)")
    parser.add_argument("--keep-frac", type=float, default=0.35,
                        help="per-island vertex target fraction (default: 0.35)")
    parser.add_argument("--dev-tol", type=float, default=0.003,
                        help="local Hausdorff guard in model units (default: 0.003)")
    parser.add_argument("--boundary-tol", type=float, default=0.001,
                        help="boundary chord-deviation guard (default: 0.001)")
    parser.add_argument("--normal-tol", type=float, default=20.0,
                        help="max shading-normal deviation at a removed vertex, degrees (default: 20)")
    parser.add_argument("--normal-span-tol", type=float, default=60.0,
                        help="max angle between normals of any edge of a rewired triangle, degrees (default: 60)")
    args = parser.parse_args(argv)
    output_path = args.output or args.input

    data = args.input.read_bytes()
    gltf, binary = parse_glb(data)
    if len(gltf.get("meshes", [])) != 1 or len(gltf["meshes"][0]["primitives"]) != 1:
        parser.error("expected the single-primitive contender model")
    primitive = gltf["meshes"][0]["primitives"][0]
    attrs = primitive["attributes"]
    pos = get_accessor(gltf, binary, attrs["POSITION"]).astype(np.float64)
    nor = get_accessor(gltf, binary, attrs["NORMAL"]).astype(np.float64)
    uv = get_accessor(gltf, binary, attrs["TEXCOORD_0"]).astype(np.float64)
    joints = get_accessor(gltf, binary, attrs["JOINTS_0"])
    weights = get_accessor(gltf, binary, attrs["WEIGHTS_0"]).astype(np.float64)
    indices = get_accessor(gltf, binary, primitive["indices"]).astype(np.int64)
    tris = indices.reshape(-1, 3)

    dominant_slot = np.argmax(weights, axis=1)
    if not (np.allclose(weights.max(axis=1), 1.0)
            and np.all((weights > 1e-6).sum(axis=1) == 1)):
        parser.error("model is not rigidly skinned (one bone, weight 1): "
                     "this optimizer is written for that skinning model")
    bone = joints[np.arange(len(pos)), dominant_slot].astype(int)
    joint_names = [gltf["nodes"][j]["name"] for j in gltf["skins"][0]["joints"]]
    print(f"input: {args.input}")
    print(f"  vertices {len(pos)}  triangles {len(tris)}  "
          f"bytes {len(data)}  sha256 {hashlib.sha256(data).hexdigest()}")
    print(f"  bones used: {sorted(set(bone.tolist()))} "
          f"({[joint_names[b] for b in sorted(set(bone.tolist()))]})")

    # Paint-detail gradient at each vertex: max over the embedded painted
    # atlas and the neutral atlas next to the GLB (both are sampled by the
    # recolor shader in contender_visuals.gd).
    image_view = gltf["bufferViews"][gltf["images"][0]["bufferView"]]
    img_start = image_view.get("byteOffset", 0)
    embedded_png = binary[img_start:img_start + image_view["byteLength"]]
    gradient = atlas_gradient_map(
        np.asarray(Image.open(io.BytesIO(embedded_png)).convert("RGB")))
    neutral_path = args.input.parent / "contender_atlas.png"
    if neutral_path.exists():
        gradient = np.maximum(gradient, atlas_gradient_map(
            np.asarray(Image.open(neutral_path).convert("RGB"))))
        print(f"  paint gradient: embedded atlas + {neutral_path.name}")
    else:
        print("  paint gradient: embedded atlas only (neutral atlas not found)")
    tex_h, tex_w = gradient.shape
    tex_x = np.clip((uv[:, 0] * tex_w).astype(int), 0, tex_w - 1)
    tex_y = np.clip(((1.0 - uv[:, 1]) * tex_h).astype(int), 0, tex_h - 1)
    vert_grad = gradient[tex_y, tex_x]

    print("decimating per island ...")
    new_pos, new_nor, new_uv, new_tris, new_bone, stats, per_component = decimate_model(
        pos, nor, uv, tris, bone, vert_grad,
        keep_frac=args.keep_frac, dev_tol=args.dev_tol,
        boundary_tol=args.boundary_tol, normal_tol_deg=args.normal_tol,
        normal_span_deg=args.normal_span_tol)
    print(f"guard rejections: {dict(stats)}")
    guard_total = sum(v for k, v in stats.items() if k != "collapsed")
    print(f"  ({guard_total} rejected collapse attempts, {stats.get('collapsed', 0)} accepted)")

    new_data = build_glb(gltf, binary, new_pos, new_nor, new_uv, new_bone, new_tris)
    problems = validate_glb(gltf, binary, new_data, len(new_pos), len(new_tris))
    if problems:
        for problem in problems:
            print(f"VALIDATION FAILURE: {problem}", file=sys.stderr)
        return 1
    output_path.write_bytes(new_data)
    print(f"output: {output_path}")
    print(f"  vertices {len(pos)} -> {len(new_pos)} "
          f"({100.0 * (1.0 - len(new_pos) / len(pos)):.1f}% fewer)")
    print(f"  triangles {len(tris)} -> {len(new_tris)} "
          f"({100.0 * (1.0 - len(new_tris) / len(tris)):.1f}% fewer)")
    print(f"  bytes {len(data)} -> {len(new_data)} "
          f"sha256 {hashlib.sha256(new_data).hexdigest()}")
    print("  per-bone vertices (original -> optimized):")
    for bone_id in sorted(set(bone.tolist())):
        before = int(np.sum(bone == bone_id))
        after = int(np.sum(new_bone == bone_id))
        print(f"    {joint_names[bone_id]:8s} {before:5d} -> {after:5d}")
    print("validation: PASS (counts, rigid weights, no degenerate triangles,")
    print("  nodes/skins/materials/texture/IBM byte-identical to the source)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
