extends Node

func _ready():
    var scene = load("res://scenes/main.tscn").instantiate()
    add_child(scene)
    var viewport = get_viewport()
    viewport.size = Vector2(1280,720)
    # Wait a few frames to ensure rendering
    await get_tree().process_frame
    await get_tree().process_frame
    await get_tree().process_frame
    var img = viewport.get_texture().get_image()
    var save_path = "res://docs/capturas/e3-01.png"
    var err = img.save_png(save_path)
    if err == OK:
        print("Screenshot saved to ", save_path)
    else:
        push_error("Failed to save screenshot, error code: %s" % err)
    get_tree().quit(0)
