extends Node

# This was built off of this tutorial:
# https://www.youtube.com/watch?v=m4PfHg3hmSo
# *correct* way to Load and Switch Scenes in Godot!
# by Queble https://www.youtube.com/@queblegamedevelopment4143
# And is to be used in conjunction with loading_screen.tscn

# More info can be found here:
# https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html
# And here are some alternative tutorials I have not yet looked into:
# https://www.gotut.net/loading-screen-in-godot-4/
# https://www.youtube.com/watch?v=-renxc-EmUg
# https://www.youtube.com/watch?v=dl2rUzXJtIU

# However, there were still major flaws with this code, mainly
# unhandled fail states. I (Neal Holtschulte) have made an attempt
# to address these problems.

signal progress_changed(progress:float)
signal load_finished
signal load_failed(error: Error)

# According to this: https://forum.godotengine.org/t/parse-error-referenced-non-existent-resource/95356/5
# "you shouldn’t use preload in autoload script because there will
# be a 'race' of loading files and your program will try to load
# non referenced file or things like that."
# The error is this "Parse Error: referenced non-existent resource"
# and it can be caused by circular references.
var loading_screen:PackedScene = load('uid://dclw1gwerq6n') # Reference to loading_screen.tscn
var loaded_resource:PackedScene
var scene_path:String
var progress:Array = []
# I was getting a nasty (near impossible to track down) bug when
# use_sub_threads was set to true in the Platformer3D project.
# The error message said:
#     The caller thread can't call the function get_script() on
#     this node. Use call_deferred() or
#     call_deferred_thread_group() instead.
# but didn't say where the issue was coming from. For now, I'm
# not using sub threads.
var use_sub_threads:bool = false
var new_load_screen:LoadingScreen

# Prevent simultaneous calls to scene loader using this
var is_loading:bool = false


func _ready() -> void:
	set_process(false)


func load_scene(_scene_path:String, skip_screen:bool=false) -> void:
	# Prevent simultaneous calls to load_scene
	if is_loading:
		push_warning('Scene loader is already loading a scene.')
		return
	is_loading = true
	
	scene_path = _scene_path
	
	# Whether or not to use a loading screen
	if !skip_screen:
		cleanup_loading_screen()
		new_load_screen = loading_screen.instantiate()
		add_child(new_load_screen)
		progress_changed.connect(new_load_screen._on_progress_changed)
		load_finished.connect(new_load_screen._on_load_finished)
		
		await new_load_screen.loading_screen_ready
	
	start_load()


func start_load() -> void:
	loaded_resource = null
	progress.clear()
	
	var state: Error = ResourceLoader.load_threaded_request(scene_path, "", use_sub_threads)
	
	if state == OK or state == ERR_BUSY:
		# ERR_BUSY can mean this resource is already being loaded.
		# We can still monitor its existing load request.
		set_process(true)
	else:
		finish_load_failed(state)


func _process(_delta: float) -> void:
	var load_status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(scene_path, progress)
	
	if !progress.is_empty():
		progress_changed.emit(progress[0])
	
	match load_status:
		ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			finish_load_failed(ERR_INVALID_PARAMETER)
		
		ResourceLoader.THREAD_LOAD_FAILED:
			finish_load_failed(ERR_CANT_OPEN)
		
		ResourceLoader.THREAD_LOAD_LOADED:
			var resource: Resource = ResourceLoader.load_threaded_get(scene_path)
			if resource is PackedScene:
				loaded_resource = resource as PackedScene
				finish_loading()
			else:
				finish_load_failed(ERR_FILE_UNRECOGNIZED)
		
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			pass


func finish_loading() -> void:
	set_process(false)
	is_loading = false
	load_finished.emit()


func finish_load_failed(error: Error) -> void:
	push_warning("SceneLoader failed to load scene [%s] with error [%s]" % [
		scene_path, error_string(error)
	])
	set_process(false)
	is_loading = false
	loaded_resource = null
	load_failed.emit(error)
	load_finished.emit()


# Don't call this until the scene is fully loaded!
func get_loaded_scene() -> PackedScene:
	return loaded_resource


func get_load_screen() -> LoadingScreen:
	return new_load_screen


# Disconnect and remove any previous loading screens.
func cleanup_loading_screen() -> void:
	if is_instance_valid(new_load_screen):
		progress_changed.disconnect(new_load_screen._on_progress_changed)
		load_finished.disconnect(new_load_screen._on_load_finished)
		new_load_screen.queue_free()
	new_load_screen = null
