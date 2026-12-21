extends SceneTree
# Builds icon.png from assets/sprites/port_key.png: the tile in the home amber on the home background.
func _init():
	var tile := Image.load_from_file("res://assets/sprites/port_key.png")
	tile.convert(Image.FORMAT_RGBA8)
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color("#14110f"))
	for y in 16:
		for x in 16:
			if tile.get_pixel(x, y).a > 0.5:
				img.set_pixel(x, y, Color("#d1b187"))
	img.resize(128, 128, Image.INTERPOLATE_NEAREST)
	img.save_png("res://icon.png")
	quit()
