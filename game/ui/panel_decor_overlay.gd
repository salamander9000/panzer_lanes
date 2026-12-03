class_name PanelDecorOverlay
extends Control
## The code-drawn panel decoration ([PanelDecor]: the German dash row, the Allied brackets) of a menu panel (a [PanelContainer] with the skin's
## `menu_bg` style): a top-level child that follows the host's rectangle and draws over the panel's border zone, above the style box and
## under the host's content. Also keeps the host on whole screen pixels. Follows a skin switch.

var _host: Control = null
var _panel: String = "menu_bg"


## Attaches the overlay to [param host] (call once, host in or out of the tree).
func attach(host: Control, panel_name: String = "menu_bg") -> void:
	_host = host
	_panel = panel_name
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(self)
	host.resized.connect(_follow)
	host.item_rect_changed.connect(_follow)
	host.visibility_changed.connect(_follow)
	HudSkin.shared().changed.connect(queue_redraw)
	_follow.call_deferred()


func _exit_tree() -> void:
	if HudSkin.shared().changed.is_connected(queue_redraw):
		HudSkin.shared().changed.disconnect(queue_redraw)


## Moves the host to a whole screen pixel and takes its rectangle.
func _follow() -> void:
	if _host == null or not _host.is_inside_tree():
		return
	var s := UiPixels.scale_of(self)
	var snapped := Vector2(UiPixels.snap(_host.position.x, s), UiPixels.snap(_host.position.y, s))
	if snapped != _host.position and _host.get_parent() != null and not (_host.get_parent() is Container):
		_host.position = snapped
	global_position = _host.global_position
	size = _host.size
	visible = _host.is_visible_in_tree()
	queue_redraw()


func _draw() -> void:
	if _host == null:
		return
	var s := UiPixels.scale_of(self)
	PanelDecor.draw(self, HudSkin.shared(), _panel, UiPixels.snap_rect(Rect2(Vector2.ZERO, size), s), s)
