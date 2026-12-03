#!/usr/bin/env python3
"""Re-bake the team-dye vertex colour of a finished kit GLB without the raw source model.

    python3 tools/avatar_prep/dye_parts.py tools/avatar_prep/<name>.json <in.glb> <out.glb>

The runtime dyes a registered body toward its side's colour by luminance, scaled by the vertex colour's red (GSHumanoidAssets, "dye").
A body with one atlas material for everything (the team bodies) dyes boots and pants to the same navy, and the pale eyelids and
scalp of a face pick up pink and blue blotches. The config's `post_dye` key lowers the red of named parts:

    "post_dye": {"joints": {"Foot.L": 0.15, "Foot.R": 0.15},
                 "atlas": [1024, 512], "uv_rects": [[x0, y0, x1, y1, red], ...]}

`joints`: vertices whose strongest skin weight is that bone get red = min(red, value). `uv_rects`: vertices whose UV lands in the
pixel rectangle of the atlas get the same. A GLB with no COLOR_0 gets one (white: dyed, skin test on). Green and blue are kept.

A body whose one atlas is mostly camo or skin dyes only one part (the SWAT's black vest) with `base` and `dye`, applied first:

    "post_dye": {"base": 0.0, "dye": [{"rect": [0, 0, 512, 512], "max_luma": 0.22, "joints": ["Abdomen", "Torso"], "value": 0.7, "erode": 1}], ...}

`base`: every vertex's red starts at min(red, base). `dye`: a vertex gets red = max(red, value) when its UV lands in `rect` (atlas
pixels), the atlas colour there is no brighter than `max_luma` (0..1, Rec. 601) and its strongest bone is one of `joints`; each key
is optional. `erode` (rings, default 0) then clears the hits on a triangle with a missed vertex: a vertex colour blends across a
triangle, so a dyed edge vertex smears the dye onto the cloth beside it. The atlas is the primitive's base colour texture, read from the GLB (JPEG or WebP). `joints` and `uv_rects` lower after.
Run it on every file of a body (`<id>.glb` and `<id>.webp.glb`); `python3 tools/models.py pin` in fc-player-classes then re-hashes them.
"""
import io
import json
import struct
import sys

import numpy as np

CT = {5126: "f4", 5121: "u1", 5123: "u2", 5125: "u4"}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
	b = open(path, "rb").read()
	n = struct.unpack("<I", b[12:16])[0]
	return json.loads(b[20:20 + n]), bytearray(b[20 + n + 8:])


def array(j, binary, i):
	a = j["accessors"][i]
	v = j["bufferViews"][a["bufferView"]]
	assert "byteStride" not in v, "interleaved buffer views are not handled"
	off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
	return np.frombuffer(binary, dtype=CT[a["componentType"]], count=a["count"] * NC[a["type"]], offset=off).reshape(-1, NC[a["type"]]).copy()


def write(path, j, binary):
	while len(binary) % 4:
		binary.append(0)
	j["buffers"][0]["byteLength"] = len(binary)
	js = json.dumps(j, separators=(",", ":")).encode()
	js += b" " * (-len(js) % 4)
	out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binary))
	out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binary), 0x004E4942) + bytes(binary)
	open(path, "wb").write(out)


def atlas(j, binary, prim):
	"""The primitive's base colour texture as an RGB float array (rows top down), or None."""
	tex = j["materials"][prim["material"]].get("pbrMetallicRoughness", {}).get("baseColorTexture") if "material" in prim else None
	if tex is None:
		return None
	texture = j["textures"][tex["index"]]
	source = texture.get("source", texture.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))
	view = j["bufferViews"][j["images"][source]["bufferView"]]
	start = view.get("byteOffset", 0)
	from PIL import Image
	return np.asarray(Image.open(io.BytesIO(bytes(binary[start:start + view["byteLength"]]))).convert("RGB"), dtype="f4") / 255.0


def erode(hit, tris):
	"""Drop the hit vertices that share a triangle with a missed one, so a dye stops one ring inside its edge."""
	edge = ~hit[tris].all(1)
	out = hit.copy()
	out[tris[edge].ravel()] = False
	return out


def main():
	cfg = json.load(open(sys.argv[1]))["post_dye"]
	j, binary = read(sys.argv[2])
	names = [j["nodes"][x]["name"] for x in j["skins"][0]["joints"]]
	width, height = cfg.get("atlas", [1, 1])
	touched = 0
	for mesh in j["meshes"]:
		for prim in mesh["primitives"]:
			at = prim["attributes"]
			joints, weights = array(j, binary, at["JOINTS_0"]), array(j, binary, at["WEIGHTS_0"])
			dominant = np.array(names)[joints[np.arange(len(joints)), weights.argmax(1)]]
			uv = array(j, binary, at["TEXCOORD_0"]) * np.array([width, height])
			if "COLOR_0" in at:
				colour = array(j, binary, at["COLOR_0"]).copy()
			else:
				colour = np.ones((len(joints), 3), dtype="f4")
			red = colour[:, 0]
			if "base" in cfg:
				red = np.minimum(red, cfg["base"])
			if cfg.get("dye"):
				image = atlas(j, binary, prim)
				h, w = image.shape[:2]
				texel = image[np.clip((uv[:, 1] / height % 1.0) * h, 0, h - 1).astype(int), np.clip((uv[:, 0] / width % 1.0) * w, 0, w - 1).astype(int)]
				luma = texel @ np.array([0.299, 0.587, 0.114], dtype="f4")
				for rule in cfg["dye"]:
					hit = np.ones(len(red), dtype=bool)
					if "rect" in rule:
						x0, y0, x1, y1 = rule["rect"]
						hit &= (uv[:, 0] >= x0) & (uv[:, 0] <= x1) & (uv[:, 1] >= y0) & (uv[:, 1] <= y1)
					if "max_luma" in rule:
						hit &= luma <= rule["max_luma"]
					if "joints" in rule:
						hit &= np.isin(dominant, rule["joints"])
					red = np.where(hit, np.maximum(red, rule.get("value", 1.0)), red)
			for bone, value in cfg.get("joints", {}).items():
				red = np.where(dominant == bone, np.minimum(red, value), red)
			for x0, y0, x1, y1, value in cfg.get("uv_rects", []):
				inside = (uv[:, 0] >= x0) & (uv[:, 0] <= x1) & (uv[:, 1] >= y0) & (uv[:, 1] <= y1)
				red = np.where(inside, np.minimum(red, value), red)
			touched += int((red != colour[:, 0]).sum())
			colour[:, 0] = red
			data = colour.astype("<f4").tobytes()
			if "COLOR_0" in at:
				a = j["accessors"][at["COLOR_0"]]
				v = j["bufferViews"][a["bufferView"]]
				start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
				binary[start:start + len(data)] = data
			else:
				while len(binary) % 4:
					binary.append(0)
				j["bufferViews"].append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(data), "target": 34962})
				binary.extend(data)
				j["accessors"].append({"bufferView": len(j["bufferViews"]) - 1, "componentType": 5126, "count": len(colour), "type": "VEC3"})
				at["COLOR_0"] = len(j["accessors"]) - 1
	write(sys.argv[3], j, binary)
	print("%s: %d vertex colours changed" % (sys.argv[3], touched))


main()
