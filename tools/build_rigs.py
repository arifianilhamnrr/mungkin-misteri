"""Computes skin weights for the two static apparition meshes (run once, offline).

Input: <id>.mesh.json with "verts" (flat xyz) and "tris", as dumped from the runtime
scene in the mesh's own order. Output: assets/rigs/<id>.bin holding the vertex count
followed by 4 bone indices and 4 weights (one byte each) per vertex. Only weights are
stored, never geometry. Needs numpy and scipy.

Usage: python tools/build_rigs.py <folder with mesh json>
"""
from pathlib import Path
import heapq, json, struct, sys
import numpy as np
from scipy.spatial import cKDTree

# joint: [parent, position, radius, end of the bone segment]
RIGS = json.loads(Path('assets/rigs/joints.json').read_text())


def segment_distance(p, a, b):
    ab = b - a
    t = np.clip((p - a) @ ab / max(ab @ ab, 1e-9), 0, 1)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1)


def solve(name, mesh):
    rig = RIGS[name]
    bones = list(rig)
    verts = np.array(mesh['verts']).reshape(-1, 3)
    tris = np.array(mesh['tris']).reshape(-1, 3)
    # weld UV seams so the surface is one piece
    keys, inverse = np.unique(np.round(verts, 4), axis=0, return_inverse=True)
    inverse = inverse.ravel()
    points = keys
    neighbours = [set() for _ in points]
    for a, b, c in inverse[tris]:
        neighbours[a] |= {b, c}; neighbours[b] |= {a, c}; neighbours[c] |= {a, b}

    score = np.full((len(bones), len(points)), 1e9)
    for i, bone in enumerate(bones):
        spec = rig[bone]
        score[i] = segment_distance(points, np.array(spec['at']), np.array(spec['end'])) / spec['radius']
        side = 1 if bone.startswith('Left') else (-1 if bone.startswith('Right') else 0)
        if side:
            score[i][points[:, 0] * side < -0.03] = 1e9
    # flyboy's arms hang against the body: separate them by distance from the centre line
    if name == 'flyboy':
        x, y = np.abs(points[:, 0]), points[:, 1]
        for i, bone in enumerate(bones):
            is_arm = bone.endswith(('Arm', 'Hand'))
            if is_arm:
                score[i][(x < 0.19) & (y < 1.42)] = 1e9
            else:
                score[i][(x > 0.215) & (y > 0.72) & (y < 1.42)] = 1e9

    # The scans are thousands of loose patches: treat points that nearly touch as
    # joined, or neighbouring patches follow different bones and the skin cracks.
    tree = cKDTree(points)
    for a, b in tree.query_pairs(0.014):
        neighbours[a].add(b); neighbours[b].add(a)

    nearest = score.argmin(0)
    cost = np.full(len(points), 1e9)
    label = np.full(len(points), -1)
    queue = []
    for i in range(len(points)):
        if score[nearest[i], i] < 1.0:
            cost[i] = 0.0; label[i] = nearest[i]
            queue.append((0.0, i))
    heapq.heapify(queue)
    while queue:
        here, i = heapq.heappop(queue)
        if here > cost[i]:
            continue
        for j in neighbours[i]:
            step = here + np.linalg.norm(points[i] - points[j])
            if step < cost[j] and score[label[i], j] < 1e8:
                cost[j] = step; label[j] = label[i]
                heapq.heappush(queue, (step, j))
    label = np.where(label < 0, nearest, label)

    weights = np.zeros((len(points), len(bones)))
    weights[np.arange(len(points)), label] = 1
    for _ in range(14):  # soften the joints along the surface
        smooth = weights.copy()
        for i, near in enumerate(neighbours):
            if near:
                smooth[i] = weights[i] * 0.5 + weights[list(near)].mean(0) * 0.5
        weights = smooth
    # Points on opposite sides of a crack must move identically.
    for _ in range(3):
        joined = weights.copy()
        for i, near in enumerate(tree.query_ball_point(points, 0.008)):
            joined[i] = weights[near].mean(0)
        weights = joined

    weights = weights[inverse]
    order = np.argsort(-weights, axis=1)[:, :4]
    top = np.take_along_axis(weights, order, 1)
    top /= top.sum(1, keepdims=True)
    quantised = np.round(top * 255).astype(np.uint8)
    data = struct.pack('<I', len(verts)) + np.hstack([order.astype(np.uint8), quantised]).tobytes()
    Path(f'assets/rigs/{name}.bin').write_bytes(data)
    print(name, len(verts), 'vertices', len(data), 'bytes')


if __name__ == '__main__':
    folder = Path(sys.argv[1])
    for name in RIGS:
        solve(name, json.loads((folder / f'{name}.mesh.json').read_text()))
