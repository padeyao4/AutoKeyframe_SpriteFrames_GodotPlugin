@tool  # 标记为工具脚本，使其在编辑器中运行
@icon("res://addons/AutoKey_SpriteFrames/icon.svg")  # 设置脚本图标
extends EditorInspectorPlugin  # 继承自编辑器检查器插件类

var _editor_interface: EditorInterface  # 编辑器接口引用，用于访问编辑器功能

# 判断插件是否可以处理指定对象
func _can_handle(object: Object) -> bool:
	return object is AnimatedSprite2D  # 只处理AnimatedSprite2D类型的对象

# 开始解析对象时调用
func _parse_begin(object: Object):
	if not (object is AnimatedSprite2D):
		return  # 如果不是AnimatedSprite2D类型，则直接返回

	# 创建一个按钮控件
	var hbox := HBoxContainer.new()
	var button := Button.new()
	button.text = "当前动画导入AnimationPlayer"  # 按钮文本
	button.icon = preload("res://addons/AutoKey_SpriteFrames/icon.svg")  # 按钮图标
	button.pressed.connect(_on_auto_keyframe_button_pressed.bind(object))  # 连接按钮点击信号到处理函数

	# 添加第二个按钮
	add_custom_control(hbox)  # 将按钮添加到检查器中
	var button2: Button = Button.new()
	button2.text = "全部动画导入AnimationPlayer"  # 按钮文本
	button2.icon = preload("res://addons/AutoKey_SpriteFrames/icon.svg")  # 按钮图标
	button2.pressed.connect(_on_import_all_animation_player.bind(object))  # 连接按钮点击信号到处理函数
	hbox.add_child(button2)
	hbox.add_child(button)

# 将AnimatedSprite2D的全部动画导入到AnimationPlayer中
# 这里object是AnimatedSprite2D
func _on_import_all_animation_player(object):
	# --- 1. 验证对象和获取必要组件 ---
	if not is_instance_valid(object) or not object is AnimatedSprite2D:
		push_error("AnimatedSprite2D instance is not valid.")  # 输出错误信息
		return
		
	var animated_sprite: AnimatedSprite2D = object
	var sprite_frames: SpriteFrames = animated_sprite.sprite_frames  # 获取精灵帧资源
	if not sprite_frames:
		_show_warning_dialog("No SpriteFrames resource assigned.")  # 显示警告对话框
		return
		
	# 尝试在父节点中查找AnimationPlayer节点
	var anim_player: AnimationPlayer = animated_sprite.get_parent().find_child("AnimationPlayer", true, false)
	if not anim_player:
		# 如果在父节点中找不到，则在整个场景中查找
		anim_player = _editor_interface.get_edited_scene_root().find_child("AnimationPlayer", true, false)
	if not anim_player:
		_show_warning_dialog("No AnimationPlayer node found.")  # 显示警告对话框
		return
		
	# --- 2. 获取或创建动画库 ---
	var library: AnimationLibrary = anim_player.get_animation_library("") # 获取默认动画库
	if not library:
		library = AnimationLibrary.new()  # 如果不存在则创建新的动画库
		anim_player.add_animation_library("", library)  # 添加到动画播放器
		
	# --- 3. 设置撤销/重做管理器 ---
	var undo_redo: EditorUndoRedoManager = _editor_interface.get_editor_undo_redo()
	undo_redo.create_action("Import All SpriteFrames Animations")  # 创建撤销/重做操作
	
	# --- 4. 处理每个动画 ---
	var success_count: int = 0
	var animation_names = sprite_frames.get_animation_names()
	
	for anim_name in animation_names:
		var frame_count: int = sprite_frames.get_frame_count(anim_name)  # 获取动画帧数
		if frame_count <= 0:
			continue
			
		# 创建或获取动画资源
		var animation: Animation
		if library.has_animation(anim_name):
			animation = library.get_animation(anim_name)  # 获取已有动画
		else:
			animation = Animation.new()  # 创建新动画
			undo_redo.add_do_method(library, "add_animation", anim_name, animation)  # 添加到动画库
			
		# 设置动画步长
		var time_step = 1.0 / sprite_frames.get_animation_speed(anim_name)  # 使用SpriteFrames中设置的FPS
		if time_step <= 0:
			time_step = 1.0 / 12.0  # 如果未设置，默认使用12 FPS
			
		# 定义轨道路径
		var node_path_to_sprite = NodePath(animated_sprite.name)  # 获取精灵节点路径
		var anim_track_path = "%s:animation" % node_path_to_sprite  # 动画名称轨道路径
		var frame_track_path = "%s:frame" % node_path_to_sprite  # 帧索引轨道路径
		
		# 查找或创建轨道
		var anim_track_idx = animation.find_track(anim_track_path, Animation.TYPE_VALUE)
		if anim_track_idx == -1:
			anim_track_idx = animation.add_track(Animation.TYPE_VALUE)
			undo_redo.add_do_method(animation, "track_set_path", anim_track_idx, anim_track_path)
		else:
			# 清除现有关键帧
			for i in range(animation.track_get_key_count(anim_track_idx) - 1, -1, -1):
				undo_redo.add_do_method(animation, "track_remove_key", anim_track_idx, i)
				
		var frame_track_idx = animation.find_track(frame_track_path, Animation.TYPE_VALUE)
		if frame_track_idx == -1:
			frame_track_idx = animation.add_track(Animation.TYPE_VALUE)
			undo_redo.add_do_method(animation, "track_set_path", frame_track_idx, frame_track_path)
		else:
			# 清除现有关键帧
			for i in range(animation.track_get_key_count(frame_track_idx) - 1, -1, -1):
				undo_redo.add_do_method(animation, "track_remove_key", frame_track_idx, i)
				
		# 设置轨道插值类型
		undo_redo.add_do_method(animation, "track_set_interpolation_type", anim_track_idx, Animation.INTERPOLATION_NEAREST)
		undo_redo.add_do_method(animation, "track_set_interpolation_type", frame_track_idx, Animation.INTERPOLATION_NEAREST)
		
		# 插入关键帧
		undo_redo.add_do_method(animation, "track_insert_key", anim_track_idx, 0.0, anim_name)
		
		for i in range(frame_count):
			var time: float = i * time_step
			undo_redo.add_do_method(animation, "track_insert_key", frame_track_idx, time, i)
			
		# 设置动画长度和步长
		var total_length: float = frame_count * time_step
		undo_redo.add_do_method(animation, "set_length", total_length)
		undo_redo.add_do_method(animation, "set_step", time_step)
		
		success_count += 1
		
	# --- 5. 提交操作并通知用户 ---
	undo_redo.commit_action()  # 提交撤销/重做操作
	
	if success_count > 0:
		_show_warning_dialog("Successfully imported %d animations." % success_count, "Success")
	else:
		_show_warning_dialog("No animations were imported.", "Warning")


# 按钮点击事件处理函数
func _on_auto_keyframe_button_pressed(animated_sprite: AnimatedSprite2D):
	# --- 1. 获取所有必要的对象和数据 ---
	if not is_instance_valid(animated_sprite):
		push_error("AnimatedSprite2D instance is not valid.")  # 输出错误信息
		return

	var sprite_frames: SpriteFrames = animated_sprite.sprite_frames  # 获取精灵帧资源
	if not sprite_frames:
		_show_warning_dialog("No SpriteFrames resource assigned.")  # 显示警告对话框
		return

	var anim_name: StringName = animated_sprite.animation  # 获取当前动画名称
	if anim_name.is_empty() or not sprite_frames.has_animation(anim_name):
		_show_warning_dialog("No animation selected in AnimatedSprite2D.")  # 显示警告对话框
		return

	# 尝试在父节点中查找AnimationPlayer节点
	var anim_player: AnimationPlayer = animated_sprite.get_parent().find_child("AnimationPlayer", true, false)
	if not anim_player:
		# 如果在父节点中找不到，则在整个场景中查找
		anim_player = _editor_interface.get_edited_scene_root().find_child("AnimationPlayer", true, false)
	if not anim_player:
		_show_warning_dialog("No AnimationPlayer node found.")  # 显示警告对话框
		return

	var frame_count: int = sprite_frames.get_frame_count(anim_name)  # 获取动画帧数

	# --- 2. 获取或创建动画资源 ---
	var library: AnimationLibrary = anim_player.get_animation_library("") # 获取默认动画库
	if not library:
		library = AnimationLibrary.new()  # 如果不存在则创建新的动画库
		anim_player.add_animation_library("", library)  # 添加到动画播放器

	var animation: Animation
	if library.has_animation(anim_name):
		animation = library.get_animation(anim_name)  # 获取已有动画
	else:
		animation = Animation.new()  # 创建新动画
		library.add_animation(anim_name, animation)  # 添加到动画库

	# --- 3. 使用动画自身的步长/FPS值 ---
	var time_step = animation.step
	if time_step <= 0:
		time_step = 1.0 / 12.0 # 如果未设置，默认使用12 FPS

	# --- 4. 定义轨道路径 ---
	var node_path_to_sprite = NodePath(animated_sprite.name)  # 获取精灵节点路径
	var anim_track_path = "%s:animation" % node_path_to_sprite  # 动画名称轨道路径
	var frame_track_path = "%s:frame" % node_path_to_sprite  # 帧索引轨道路径

	# --- 5. 查找或创建轨道并直接清除它们 ---
	var anim_track_idx = animation.find_track(anim_track_path, Animation.TYPE_VALUE)  # 查找动画名称轨道
	if anim_track_idx == -1:
		anim_track_idx = animation.add_track(Animation.TYPE_VALUE)  # 如果不存在则创建新轨道
		animation.track_set_path(anim_track_idx, anim_track_path)  # 设置轨道路径
	else:
		# 正确的清除方式：从后向前循环并移除每个关键帧
		for i in range(animation.track_get_key_count(anim_track_idx) - 1, -1, -1):
			animation.track_remove_key(anim_track_idx, i)
	
	var frame_track_idx = animation.find_track(frame_track_path, Animation.TYPE_VALUE)  # 查找帧索引轨道
	if frame_track_idx == -1:
		frame_track_idx = animation.add_track(Animation.TYPE_VALUE)  # 如果不存在则创建新轨道
		animation.track_set_path(frame_track_idx, frame_track_path)  # 设置轨道路径
	else:
		# 正确的清除方式：从后向前循环并移除每个关键帧
		for i in range(animation.track_get_key_count(frame_track_idx) - 1, -1, -1):
			animation.track_remove_key(frame_track_idx, i)

	# --- 6. 为创建新关键帧设置撤销/重做管理器 ---
	var undo_redo: EditorUndoRedoManager = _editor_interface.get_editor_undo_redo()
	undo_redo.create_action("Auto Keyframe SpriteFrames")  # 创建撤销/重做操作

	# --- 7. 将所有修改加入事务队列 ---
	undo_redo.add_do_method(animation, "track_set_interpolation_type", anim_track_idx, Animation.INTERPOLATION_NEAREST)  # 设置动画名称轨道插值类型
	undo_redo.add_do_method(animation, "track_set_interpolation_type", frame_track_idx, Animation.INTERPOLATION_NEAREST)  # 设置帧索引轨道插值类型

	undo_redo.add_do_method(animation, "track_insert_key", anim_track_idx, 0.0, anim_name)  # 在时间0处插入动画名称关键帧

	for i in range(frame_count):
		var time: float = i * time_step  # 计算每一帧的时间点
		undo_redo.add_do_method(animation, "track_insert_key", frame_track_idx, time, i)  # 在对应时间点插入帧索引关键帧

	var total_length: float = frame_count * time_step  # 计算动画总长度
	undo_redo.add_do_method(animation, "set_length", total_length)  # 设置动画长度
	undo_redo.add_do_method(animation, "set_step", time_step)  # 设置动画步长

	# --- 8. 提交操作并通知用户 ---
	undo_redo.commit_action()  # 提交撤销/重做操作
	_show_warning_dialog("Keyframes generated for '%s'." % anim_name, "Success")  # 显示成功对话框

# 显示警告/提示对话框
func _show_warning_dialog(text: String, title: String = "Warning"):
	var dialog := AcceptDialog.new()  # 创建确认对话框
	dialog.title = title  # 设置对话框标题
	dialog.dialog_text = text  # 设置对话框文本
	_editor_interface.get_editor_main_screen().add_child(dialog)  # 将对话框添加到编辑器主屏幕
	dialog.popup_centered()  # 居中显示对话框
	dialog.confirmed.connect(dialog.queue_free)  # 连接确认信号到销毁对话框
