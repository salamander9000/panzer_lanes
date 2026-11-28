class_name HashCtx
extends RefCounted
## Collects state into a byte buffer in a fixed order and reduces it to a 64-bit hash (SHA-256, first 8 bytes).
##
## Every stateful sim class writes itself with `hash_into(ctx)`. Floats go in as 64-bit doubles, so two runs that
## differ in any bit of any float give different hashes. Never iterate a Dictionary in insertion order for this:
## write sorted keys.

var _buf: StreamPeerBuffer = StreamPeerBuffer.new()


func put_int(v: int) -> void:
	_buf.put_64(v)


func put_float(v: float) -> void:
	_buf.put_double(v)


func put_bool(v: bool) -> void:
	_buf.put_u8(1 if v else 0)


func put_vec2(v: Vector2) -> void:
	_buf.put_double(v.x)
	_buf.put_double(v.y)


func put_string(s: String) -> void:
	var bytes: PackedByteArray = s.to_utf8_buffer()
	_buf.put_32(bytes.size())
	_buf.put_data(bytes)


## The hash of everything written so far (does not reset the buffer).
func digest() -> int:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(_buf.data_array)
	return h.finish().decode_s64(0)
