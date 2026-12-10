class_name Terrain
extends RefCounted
## Seabed height field. Heights are metres relative to high tide (0 = high-tide sea level).

const CELL := 12.0
const HMIN := -40.0
const HMAX := 16.0

var cols: int
var rows: int
var h: PackedFloat32Array


func _init(p_cols: int = 200, p_rows: int = 140) -> void:
	cols = p_cols
	rows = p_rows
	h = PackedFloat32Array()
	h.resize(cols * rows)


func world_size() -> Vector2:
	return Vector2(cols * CELL, rows * CELL)


func set_cell(i: int, j: int, v: float) -> void:
	h[j * cols + i] = v


func cell_height(i: int, j: int) -> float:
	return h[clampi(j, 0, rows - 1) * cols + clampi(i, 0, cols - 1)]


## Bilinear height at a world position (px).
func height_at(p: Vector2) -> float:
	var gx := p.x / CELL - 0.5
	var gy := p.y / CELL - 0.5
	var x0 := int(floor(gx))
	var y0 := int(floor(gy))
	var fx := gx - float(x0)
	var fy := gy - float(y0)
	var a := lerpf(cell_height(x0, y0), cell_height(x0 + 1, y0), fx)
	var b := lerpf(cell_height(x0, y0 + 1), cell_height(x0 + 1, y0 + 1), fx)
	return lerpf(a, b, fy)


## Slope vector in metres per pixel.
func gradient_at(p: Vector2) -> Vector2:
	var d := CELL
	return Vector2(
		(height_at(p + Vector2(d, 0.0)) - height_at(p - Vector2(d, 0.0))) / (2.0 * d),
		(height_at(p + Vector2(0.0, d)) - height_at(p - Vector2(0.0, d))) / (2.0 * d))


## Pack heights into an RGBA8 image (R = high byte, G = low byte of a 16-bit value)
## so the shader can decode them exactly on any GPU (no float texture support needed).
func to_image() -> Image:
	var img := Image.create(cols, rows, false, Image.FORMAT_RGBA8)
	for j in range(rows):
		for i in range(cols):
			var v := clampf((h[j * cols + i] - HMIN) / (HMAX - HMIN), 0.0, 1.0)
			var q := int(round(v * 65535.0))
			img.set_pixel(i, j, Color8(q >> 8, q & 255, 0, 255))
	return img
