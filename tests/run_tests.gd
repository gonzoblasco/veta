extends Node

func _ready():
    var passed = true
    var scene_res = load("res://scenes/main.tscn")
    if not scene_res:
        push_error("FAIL: main.tscn failed to load")
        passed = false
    else:
        var scene = scene_res.instantiate()
        add_child(scene)
        var cam = scene.get_node_or_null("Camera")
        if cam:
            print("PASS: Camera exists")
        else:
            push_error("FAIL: Camera missing")
            passed = false
    if passed:
        print("ALL TESTS PASS")
        get_tree().quit(0)
    else:
        print("TESTS FAILED")
        get_tree().quit(1)

