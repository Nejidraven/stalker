extends SceneTree
var _t := 0.0
var _p: Node
func _initialize() -> void:
	var level: Node = (load("res://scenes/levels/level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	_p = level.get_node("Player")
func _process(delta: float) -> bool:
	_t += delta
	if _t > 1.0:
		var an := _p.get("_anim") as AnimationPlayer
		for n in ["jump", "jump_rifle", "jump_pistol", "walk", "run_rifle", "aim_idle_rifle"]:
			if an.has_animation(n):
				print("ANIMLEN ", n, " ", an.get_animation(n).length, " tracks=", an.get_animation(n).get_track_count())
		print("JV ", _p.get("jump_velocity"))
		quit()
	return false
