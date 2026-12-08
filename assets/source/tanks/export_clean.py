"""Keep foreign add-on properties out of exported glbs (B327).

The glTF exporter writes every registered ("system") property of a scene, object, mesh or material into the glb
as `extras` when `export_extras=True`. Our builders need extras (e.g. the Hull's `track_link_pitch_m`, structure
contracts), so extras stay on; but in a Blender driven through the `blender` MCP the mcp-for-blender add-on
registers its own scene properties (`blendermcp_use_polyhaven`, `blendermcp_server_running`), which then leak into
`scenes[0].extras`. Wrap every export in `foreign_props_stripped()`: it removes those values for the export and
puts them back afterwards, so the add-on keeps working and an MCP export is byte-identical to a headless one.

usage:
	from export_clean import foreign_props_stripped
	with foreign_props_stripped():
		bpy.ops.export_scene.gltf(...)
"""
from contextlib import contextmanager

import bpy

# Prefixes of properties registered by add-ons that are not ours (mcp-for-blender).
FOREIGN_PREFIXES = ("blendermcp_",)


def _collections():
	return (bpy.data.scenes, bpy.data.objects, bpy.data.meshes, bpy.data.materials)


@contextmanager
def foreign_props_stripped():
	"""Remove foreign add-on system properties for the duration of the block, then restore them."""
	saved = []
	for coll in _collections():
		for idb in coll:
			props = idb.bl_system_properties_get()
			if props is None:
				continue
			for key in [k for k in props.keys() if k.startswith(FOREIGN_PREFIXES)]:
				saved.append((idb, key, props[key]))
				del props[key]
	try:
		yield
	finally:
		for idb, key, value in saved:
			try:
				idb.bl_system_properties_get(do_create=True)[key] = value
			except (TypeError, ReferenceError, KeyError):
				pass
