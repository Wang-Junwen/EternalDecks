## 《Eternal Decks》美术测试沙盒 (Art Test Sandbox)
## 支持：全卡牌图鉴预览、7 大美术要素独立热替换（卡框/卡背/卡底/Icon/数字/文字/立绘）、本地图片导入，
## 以及手牌整理、出牌、放置、双色牌 180° 旋转、永恒者复苏与净化等完整交互逻辑验证。
class_name ArtTestSandbox
extends Control

signal exit_requested()

const PREFAB_CARD_SLOT: PackedScene = preload("res://scenes/components/CardSlot.tscn")
const PREFAB_ETERNAL_CARD: PackedScene = preload("res://scenes/cards/EternalCardView.tscn")
const PREFAB_NUMBER_CARD: PackedScene = preload("res://scenes/cards/NumberCardView.tscn")
const PREFAB_ABILITY_CARD: PackedScene = preload("res://scenes/cards/AbilityCardView.tscn")

const FIELD_ROWS := 3
const FIELD_COLS := 4
const SHRINE_COUNT := 4

@onready var mode_toggle_btn: Button = $MainVBox/TopBar/TopHBox/ModeToggleBtn
@onready var flip_all_btn: Button = $MainVBox/TopBar/TopHBox/FlipAllBtn
@onready var rule_mode_check: CheckButton = $MainVBox/TopBar/TopHBox/RuleModeCheck
@onready var reset_arena_btn: Button = $MainVBox/TopBar/TopHBox/ResetArenaBtn
@onready var back_to_title_btn: Button = $MainVBox/TopBar/TopHBox/BackToTitleBtn

@onready var left_vbox: VBoxContainer = $MainVBox/BodyHBox/LeftPanel/LeftScroll/LeftVBox
@onready var arena_vbox: VBoxContainer = $MainVBox/BodyHBox/CenterPanel/CenterStack/ArenaVBox
@onready var gallery_scroll: ScrollContainer = $MainVBox/BodyHBox/CenterPanel/CenterStack/GalleryScroll
@onready var gallery_vbox: VBoxContainer = $MainVBox/BodyHBox/CenterPanel/CenterStack/GalleryScroll/GalleryVBox
@onready var right_vbox: VBoxContainer = $MainVBox/BodyHBox/RightPanel/RightVBox
@onready var texture_file_dialog: FileDialog = $TextureFileDialog

# --- 沙盒核心状态 ---
var sandbox_state: GameState = null
var _next_instance_id: int = 90001
var _strict_rule_mode: bool = false
var _is_gallery_mode: bool = false
var _all_face_down: bool = false
var _selected_hand_card_id: int = -1
var _selected_target_view: Control = null
var _pending_file_target_key: StringName = &""
var _hand_separation: int = 8

# --- 场景容器引用 ---
var _shrine_hbox: HBoxContainer = null
var _shrine_cards: Array[EternalCardView] = []
var _field_grid: GridContainer = null
var _field_slots: Array = [] # Array[Array[CardSlot]]
var _hand_hbox: HBoxContainer = null
var _hand_views: Dictionary = {} # card_id -> Control
var _hand_info_label: Label = null
var _status_banner_label: Label = null
var _preview_holder: CenterContainer = null
var _preview_card_view: Control = null
var _target_info_label: Label = null

# --- 资产索引与编辑控件引用 ---
var _discovered_textures: Array[String] = []
var _custom_loaded_textures: Dictionary = {} # path -> Texture2D
var _element_option_buttons: Dictionary = {} # key -> OptionButton
var _preset_card_option: OptionButton = null
var _preset_eternal_option: OptionButton = null
var _num_spin: SpinBox = null
var _primary_color_option: OptionButton = null
var _secondary_color_option: OptionButton = null
var _title_edit: LineEdit = null
var _desc_edit: LineEdit = null
var _icon_text_edit: LineEdit = null
var _alpha_slider: HSlider = null
var _tint_picker: ColorPickerButton = null
var _gallery_views: Array[Control] = []
var hover_3d_controller: CardHover3DController = null
var _medusa_depth_btn: Button = null

func _ready() -> void:
	_scan_project_textures()
	_init_sandbox_state()
	_bind_top_bar()
	_build_left_panel()
	_build_center_arena()
	_build_right_panel()
	_spawn_default_test_cards()
	_refresh_all()
	_setup_hover_3d_controller()

func _exit_tree() -> void:
	if hover_3d_controller != null and is_instance_valid(hover_3d_controller):
		hover_3d_controller.dispose()

func _setup_hover_3d_controller() -> void:
	if hover_3d_controller == null or not is_instance_valid(hover_3d_controller):
		hover_3d_controller = CardHover3DController.new()
		hover_3d_controller.name = "SandboxCardHover3DController"
		add_child(hover_3d_controller)
	hover_3d_controller.setup_custom(self, _pick_sandbox_hover_card, self, func(msg: String) -> void:
		_set_status(msg)
		_sync_medusa_depth_btn_text()
	)
	_ensure_medusa_depth_toggle_btn()
	if gallery_scroll != null:
		var vbar := gallery_scroll.get_v_scroll_bar()
		if vbar != null and not vbar.value_changed.is_connected(_on_gallery_scrolled):
			vbar.value_changed.connect(_on_gallery_scrolled)

func _ensure_medusa_depth_toggle_btn() -> void:
	if _medusa_depth_btn != null and is_instance_valid(_medusa_depth_btn):
		return
	var top_hbox := get_node_or_null("MainVBox/TopBar/TopHBox") as HBoxContainer
	if top_hbox == null:
		return
	_medusa_depth_btn = Button.new()
	_medusa_depth_btn.name = "MedusaDepthABBtn"
	ThemeStyles.apply_button_theme(_medusa_depth_btn)
	_sync_medusa_depth_btn_text()
	_medusa_depth_btn.pressed.connect(func() -> void:
		var v := ArtCatalog.toggle_medusa_depth_variant()
		_sync_medusa_depth_btn_text()
		var label := "A 版 (E-09-1-a)" if v == &"a" else "B 版 (E-09-1-b)"
		_set_status("【美杜莎深度图 A/B 对比】已切换为：%s（也可按 V 键瞬切）" % label)
	)
	top_hbox.add_child(_medusa_depth_btn)

func _sync_medusa_depth_btn_text() -> void:
	if _medusa_depth_btn != null and is_instance_valid(_medusa_depth_btn):
		_medusa_depth_btn.text = "美杜莎深度: %s (V)" % ("A" if ArtCatalog.medusa_depth_variant == &"a" else "B")

func _on_gallery_scrolled(_val: float) -> void:
	if hover_3d_controller != null and is_instance_valid(hover_3d_controller):
		hover_3d_controller.clear_hover()

func _pick_sandbox_hover_card(mouse_pos: Vector2) -> Control:
	if texture_file_dialog != null and texture_file_dialog.visible:
		return null

	# 1. 全图鉴画廊模式：仅拾取当前 ScrollContainer 可视裁剪区域内的卡牌
	if _is_gallery_mode:
		if gallery_scroll != null and not gallery_scroll.get_global_rect().has_point(mouse_pos):
			return null
		for gv in _gallery_views:
			if gv != null and is_instance_valid(gv) and gv.is_visible_in_tree():
				var r := gv.get_global_rect()
				if r.size.x > 1.0 and r.size.y > 1.0 and r.has_point(mouse_pos):
					return gv
		return null

	# 2. 演武场模式：复苏区永恒者 + 场地 3x4 卡槽内卡牌 + 右侧选中大预览卡
	for ev in _shrine_cards:
		if ev != null and is_instance_valid(ev) and ev.is_visible_in_tree():
			var r := ev.get_global_rect()
			if r.size.x > 1.0 and r.size.y > 1.0 and r.has_point(mouse_pos):
				return ev

	for row_arr in _field_slots:
		if row_arr is Array:
			for slot in row_arr:
				if slot != null and is_instance_valid(slot) and "current_card_view" in slot:
					var cv: Variant = slot.get("current_card_view")
					if cv is Control and is_instance_valid(cv) and (cv as Control).is_visible_in_tree():
						var r := (cv as Control).get_global_rect()
						if r.size.x > 1.0 and r.size.y > 1.0 and r.has_point(mouse_pos):
							return cv as Control

	if _preview_card_view != null and is_instance_valid(_preview_card_view) and _preview_card_view.is_visible_in_tree():
		var pr := _preview_card_view.get_global_rect()
		if pr.size.x > 1.0 and pr.size.y > 1.0 and pr.has_point(mouse_pos):
			return _preview_card_view

	return null

func _bind_top_bar() -> void:
	if mode_toggle_btn:
		ThemeStyles.apply_button_theme(mode_toggle_btn)
		mode_toggle_btn.pressed.connect(func() -> void: switch_view_mode(not _is_gallery_mode))
	if flip_all_btn:
		ThemeStyles.apply_button_theme(flip_all_btn)
		flip_all_btn.pressed.connect(toggle_all_face_down)
	if rule_mode_check:
		rule_mode_check.button_pressed = _strict_rule_mode
		rule_mode_check.toggled.connect(func(pressed: bool) -> void:
			_strict_rule_mode = pressed
			_refresh_slot_highlights()
			_set_status("已切换为：%s" % ("严格规则校验模式" if pressed else "自由摆拍模式"))
		)
	if reset_arena_btn:
		ThemeStyles.apply_button_theme(reset_arena_btn)
		reset_arena_btn.pressed.connect(reset_sandbox)
	if back_to_title_btn:
		ThemeStyles.apply_button_theme(back_to_title_btn)
		back_to_title_btn.pressed.connect(func() -> void: exit_requested.emit())
	if texture_file_dialog:
		texture_file_dialog.file_selected.connect(_on_local_texture_selected)

# ==============================================================================
# 1. 资产扫描与沙盒状态初始化
# ==============================================================================

func _scan_project_textures() -> void:
	_discovered_textures.clear()
	_scan_dir_recursive("res://assets")
	_discovered_textures.sort()

func _scan_dir_recursive(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not fname.begins_with("."):
			var full := path.path_join(fname)
			if dir.current_is_dir():
				_scan_dir_recursive(full)
			else:
				var lower := fname.to_lower()
				if lower.ends_with(".png") or lower.ends_with(".jpg") or lower.ends_with(".jpeg") or lower.ends_with(".webp") or lower.ends_with(".svg"):
					_discovered_textures.append(full)
		fname = dir.get_next()
	dir.list_dir_end()

func _init_sandbox_state() -> void:
	sandbox_state = GameState.new()
	var player := PlayerState.new(0, "美术测试员")
	sandbox_state.players.append(player)
	sandbox_state.current_seat_id = 0
	sandbox_state.field = FieldState.new()
	for r in range(FIELD_ROWS):
		var row_arr: Array[int] = []
		row_arr.resize(FIELD_COLS)
		row_arr.fill(-1)
		sandbox_state.field.grid[r] = row_arr
		sandbox_state.field.row_capacities[r] = FIELD_COLS
		sandbox_state.field.row_sealed[r] = false

func _spawn_default_test_cards() -> void:
	# 预发 1 套典型测试手牌（单色数字、双色卡、稀有 R 牌、能力卡）
	spawn_number_card_to_hand(1, CardDefinition.CardColor.RED)
	spawn_number_card_to_hand(2, CardDefinition.CardColor.BLUE)
	spawn_dual_card_to_hand(3, CardDefinition.CardColor.RED, CardDefinition.CardColor.GREEN)
	spawn_dual_card_to_hand(4, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.YELLOW)
	spawn_rare_card_to_hand()
	spawn_ability_card_to_hand(&"ABILITY_PHOENIX")

	# 预置 3 个测试永恒者在复苏区
	spawn_eternal_to_shrine(&"ET_PHOENIX", 0)
	spawn_eternal_to_shrine(&"ET_MEDUSA", 1)
	spawn_eternal_to_shrine(&"ET_KRAKEN", 2)
	spawn_eternal_to_shrine(&"ET_MINOTAUR", 3)

# ==============================================================================
# 2. 左侧面板：卡牌生成器 + 7 大美术要素热替换器
# ==============================================================================

func _build_left_panel() -> void:
	if left_vbox == null:
		return
	_clear_children(left_vbox)

	# --- A. 卡牌与永恒者生成器 ---
	_add_section_header(left_vbox, "🃏 卡牌发牌与测试生成")

	_preset_card_option = OptionButton.new()
	for item in _get_card_preset_catalog():
		_preset_card_option.add_item(item["label"])
	left_vbox.add_child(_preset_card_option)

	var spawn_card_row := HBoxContainer.new()
	spawn_card_row.add_theme_constant_override("separation", 6)
	var add_hand_btn := Button.new()
	add_hand_btn.text = "+ 发到手牌"
	add_hand_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeStyles.apply_button_theme(add_hand_btn)
	add_hand_btn.pressed.connect(_on_spawn_selected_preset_to_hand)
	spawn_card_row.add_child(add_hand_btn)

	var deal_suite_btn := Button.new()
	deal_suite_btn.text = "+ 发全套示例"
	deal_suite_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeStyles.apply_button_theme(deal_suite_btn)
	deal_suite_btn.pressed.connect(_on_deal_sample_suite)
	spawn_card_row.add_child(deal_suite_btn)
	left_vbox.add_child(spawn_card_row)

	# 永恒者选择器
	var et_row := HBoxContainer.new()
	et_row.add_theme_constant_override("separation", 6)
	_preset_eternal_option = OptionButton.new()
	_preset_eternal_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for et_id in _get_all_eternal_ids():
		var spec := EternalDatabase.get_eternal(et_id)
		_preset_eternal_option.add_item("%s (%s)" % [spec.get("name", String(et_id)), spec.get("code", "")])
	et_row.add_child(_preset_eternal_option)

	var put_shrine_btn := Button.new()
	put_shrine_btn.text = "放入神座"
	ThemeStyles.apply_button_theme(put_shrine_btn)
	put_shrine_btn.pressed.connect(_on_put_eternal_to_next_shrine)
	et_row.add_child(put_shrine_btn)
	left_vbox.add_child(et_row)

	left_vbox.add_child(HSeparator.new())

	# --- B. 7 大美术要素热替换 ---
	_add_section_header(left_vbox, "🎨 美术要素热替换 (作用于当前选中)")

	_build_texture_override_row(&"base_tex", "1. 卡牌底 (Base)")
	_build_texture_override_row(&"frame_tex", "2. 卡牌框 (Frame)")
	_build_texture_override_row(&"back_tex", "3. 卡牌背 (Back)")
	_build_texture_override_row(&"icon_tex", "4. Icon / 图腾")
	_build_texture_override_row(&"illust_tex", "5. 立绘 / 插画")

	# 透明度与染色微调
	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 6)
	var alpha_lbl := Label.new()
	alpha_lbl.text = "贴图透明度:"
	style_row.add_child(alpha_lbl)
	_alpha_slider = HSlider.new()
	_alpha_slider.min_value = 0.0
	_alpha_slider.max_value = 1.0
	_alpha_slider.step = 0.05
	_alpha_slider.value = 0.9
	_alpha_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alpha_slider.value_changed.connect(_on_tint_or_alpha_changed)
	style_row.add_child(_alpha_slider)
	_tint_picker = ColorPickerButton.new()
	_tint_picker.custom_minimum_size = Vector2(44, 26)
	_tint_picker.color = Color.WHITE
	_tint_picker.color_changed.connect(func(_c: Color) -> void: _on_tint_or_alpha_changed(_alpha_slider.value))
	style_row.add_child(_tint_picker)
	left_vbox.add_child(style_row)

	left_vbox.add_child(HSeparator.new())

	# --- C. 数字 / 花色 / 文字实时编辑 ---
	_add_section_header(left_vbox, "🔢 数字、花色与文字")

	var num_row := HBoxContainer.new()
	num_row.add_theme_constant_override("separation", 6)
	var num_lbl := Label.new()
	num_lbl.text = "6. 数字:"
	num_row.add_child(num_lbl)
	_num_spin = SpinBox.new()
	_num_spin.min_value = 0
	_num_spin.max_value = 99
	_num_spin.value = 1
	_num_spin.value_changed.connect(_on_number_or_color_changed)
	num_row.add_child(_num_spin)

	_primary_color_option = OptionButton.new()
	_primary_color_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_populate_color_option(_primary_color_option, false)
	_primary_color_option.item_selected.connect(func(_idx: int) -> void: _on_number_or_color_changed(0))
	num_row.add_child(_primary_color_option)

	_secondary_color_option = OptionButton.new()
	_secondary_color_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_populate_color_option(_secondary_color_option, true)
	_secondary_color_option.item_selected.connect(func(_idx: int) -> void: _on_number_or_color_changed(0))
	num_row.add_child(_secondary_color_option)
	left_vbox.add_child(num_row)

	var icon_txt_row := HBoxContainer.new()
	var it_lbl := Label.new()
	it_lbl.text = "Icon符号:"
	icon_txt_row.add_child(it_lbl)
	_icon_text_edit = LineEdit.new()
	_icon_text_edit.placeholder_text = "如 ▲ ◆ 🔥 👑 (留空恢复默认)"
	_icon_text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_icon_text_edit.text_changed.connect(func(new_text: String) -> void:
		apply_art_override_to_target(&"custom_icon_text", new_text)
	)
	icon_txt_row.add_child(_icon_text_edit)
	left_vbox.add_child(icon_txt_row)

	var title_row := HBoxContainer.new()
	var t_lbl := Label.new()
	t_lbl.text = "7. 标题字:"
	title_row.add_child(t_lbl)
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "覆盖标题/角标文字 (留空恢复默认)"
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.text_changed.connect(func(new_text: String) -> void:
		apply_art_override_to_target(&"custom_title_text", new_text)
	)
	title_row.add_child(_title_edit)
	left_vbox.add_child(title_row)

	var desc_row := HBoxContainer.new()
	var d_lbl := Label.new()
	d_lbl.text = "描述文字:"
	desc_row.add_child(d_lbl)
	_desc_edit = LineEdit.new()
	_desc_edit.placeholder_text = "覆盖能力/诅咒描述 (留空恢复默认)"
	_desc_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desc_edit.text_changed.connect(func(new_text: String) -> void:
		apply_art_override_to_target(&"custom_desc_text", new_text)
	)
	desc_row.add_child(_desc_edit)
	left_vbox.add_child(desc_row)

func _build_texture_override_row(key: StringName, label_text: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 13)
	box.add_child(lbl)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.clip_text = true
	opt.add_item("（默认 ArtCatalog）")
	for path in _discovered_textures:
		opt.add_item(path.replace("res://assets/", ""))
	opt.item_selected.connect(func(idx: int) -> void:
		if idx == 0:
			apply_art_override_to_target(key, null)
		else:
			var path_idx := idx - 1
			if path_idx >= 0 and path_idx < _discovered_textures.size():
				var tex := ArtCatalog.load_texture(_discovered_textures[path_idx])
				apply_art_override_to_target(key, tex)
	)
	row.add_child(opt)
	_element_option_buttons[key] = opt

	var import_btn := Button.new()
	import_btn.text = "📁导入"
	import_btn.tooltip_text = "从本地电脑任意路径选择图片导入测试"
	ThemeStyles.apply_button_theme(import_btn)
	import_btn.pressed.connect(func() -> void:
		_pending_file_target_key = key
		if texture_file_dialog:
			texture_file_dialog.popup_centered()
	)
	row.add_child(import_btn)

	var clear_btn := Button.new()
	clear_btn.text = "✕"
	clear_btn.tooltip_text = "清除此项覆盖"
	ThemeStyles.apply_button_theme(clear_btn)
	clear_btn.pressed.connect(func() -> void:
		opt.select(0)
		apply_art_override_to_target(key, null)
	)
	row.add_child(clear_btn)

	box.add_child(row)
	left_vbox.add_child(box)

# ==============================================================================
# 3. 中央核心区：永恒者复苏区 + 3×4 场地 + 手牌整理与操作区
# ==============================================================================

func _build_center_arena() -> void:
	if arena_vbox == null:
		return
	_clear_children(arena_vbox)

	# --- A. 顶部永恒者复苏测试区 ---
	var shrine_panel := PanelContainer.new()
	var shrine_sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_MD, 1)
	shrine_panel.add_theme_stylebox_override("panel", shrine_sb)
	var shrine_inner := VBoxContainer.new()
	shrine_inner.add_theme_constant_override("separation", 6)

	var shrine_header := HBoxContainer.new()
	var shrine_title := Label.new()
	shrine_title.text = "✨ 永恒者复苏测试区 (左键选中调试 | 右键切换：沉睡 ➔ 复苏翻面 ➔ 净化)"
	shrine_title.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
	shrine_header.add_child(shrine_title)
	shrine_inner.add_child(shrine_header)

	_shrine_hbox = HBoxContainer.new()
	_shrine_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_shrine_hbox.add_theme_constant_override("separation", 18)
	_shrine_cards.clear()
	for i in range(SHRINE_COUNT):
		var ev: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
		ev.display_context = EternalCardView.DisplayContext.REVIVAL_SHRINE
		ev.current_status = EternalState.Status.SLEEPING
		ev.is_interactive = true
		ev.mouse_filter = Control.MOUSE_FILTER_STOP
		var slot_idx := i
		ev.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed:
				if event.button_index == MOUSE_BUTTON_LEFT:
					_select_target_view(ev)
					_set_status("已选中永恒者 %s（右键或再点下方状态按钮可切换沉睡/复苏/净化）" % String(ev.eternal_id))
				elif event.button_index == MOUSE_BUTTON_RIGHT:
					_select_target_view(ev)
					cycle_eternal_status(slot_idx)
		)
		_shrine_hbox.add_child(ev)
		# REVIVAL_SHRINE 的 _ready() 会将 mouse_filter 设为 IGNORE，必须在入树后恢复 STOP 以支持点击选中调试
		ev.mouse_filter = Control.MOUSE_FILTER_STOP
		ev.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_shrine_cards.append(ev)
	shrine_inner.add_child(_shrine_hbox)
	shrine_panel.add_child(shrine_inner)
	arena_vbox.add_child(shrine_panel)

	# --- B. 中部 3×4 场地放置区 ---
	var field_panel := PanelContainer.new()
	field_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var field_sb := ThemeStyles.make_flat_style(Color(0.08, 0.10, 0.14, 0.9), ThemeStyles.COLOR_BORDER_SUBTLE, ThemeStyles.RADIUS_MD, 1)
	field_panel.add_theme_stylebox_override("panel", field_sb)

	var field_vbox := VBoxContainer.new()
	field_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	field_vbox.add_theme_constant_override("separation", 6)

	var field_header := HBoxContainer.new()
	var field_lbl := Label.new()
	field_lbl.text = "🗺 场域放置测试区 (3×4) — 支持点击手牌后点槽位放置，或直接鼠标拖拽手牌入槽"
	field_header.add_child(field_lbl)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field_header.add_child(spacer)
	var clear_field_btn := Button.new()
	clear_field_btn.text = "清空场地"
	ThemeStyles.apply_button_theme(clear_field_btn)
	clear_field_btn.pressed.connect(clear_field)
	field_header.add_child(clear_field_btn)
	field_vbox.add_child(field_header)

	var grid_center := CenterContainer.new()
	grid_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_field_grid = GridContainer.new()
	_field_grid.columns = FIELD_COLS
	_field_grid.add_theme_constant_override("h_separation", 14)
	_field_grid.add_theme_constant_override("v_separation", 10)
	_field_slots.clear()
	for r in range(FIELD_ROWS):
		var row_slots: Array[CardSlot] = []
		for c in range(FIELD_COLS):
			var slot: CardSlot = PREFAB_CARD_SLOT.instantiate()
			slot.setup(r, c, false)
			slot.slot_clicked.connect(_on_field_slot_clicked)
			_field_grid.add_child(slot)
			row_slots.append(slot)
		_field_slots.append(row_slots)
	grid_center.add_child(_field_grid)
	field_vbox.add_child(grid_center)
	field_panel.add_child(field_vbox)
	arena_vbox.add_child(field_panel)

	# --- C. 底部手牌整理与交互区 ---
	var hand_panel := PanelContainer.new()
	hand_panel.custom_minimum_size = Vector2(0, 236)
	var hand_sb := ThemeStyles.make_flat_style(ThemeStyles.COLOR_SURFACE_OBSIDIAN, ThemeStyles.COLOR_BORDER_SUBTLE, ThemeStyles.RADIUS_MD, 1)
	hand_panel.add_theme_stylebox_override("panel", hand_sb)

	var hand_vbox := VBoxContainer.new()
	hand_vbox.add_theme_constant_override("separation", 6)

	var hand_toolbar := HBoxContainer.new()
	hand_toolbar.add_theme_constant_override("separation", 6)
	_hand_info_label = Label.new()
	_hand_info_label.text = "🖐 手牌区 (0)"
	hand_toolbar.add_child(_hand_info_label)

	for btn_cfg in [
		{"text": "按花色整理", "mode": "color"},
		{"text": "按数字整理", "mode": "number"},
		{"text": "按类型整理", "mode": "type"},
		{"text": "洗牌打乱", "mode": "shuffle"}
	]:
		var sort_btn := Button.new()
		sort_btn.text = btn_cfg["text"]
		ThemeStyles.apply_button_theme(sort_btn)
		var mode: String = btn_cfg["mode"]
		sort_btn.pressed.connect(func() -> void: sort_hand(mode))
		hand_toolbar.add_child(sort_btn)

	var sep_lbl := Label.new()
	sep_lbl.text = "间距:"
	hand_toolbar.add_child(sep_lbl)
	var sep_slider := HSlider.new()
	sep_slider.min_value = -24
	sep_slider.max_value = 28
	sep_slider.value = _hand_separation
	sep_slider.custom_minimum_size = Vector2(90, 0)
	sep_slider.value_changed.connect(func(v: float) -> void:
		_hand_separation = int(v)
		if _hand_hbox:
			_hand_hbox.add_theme_constant_override("separation", _hand_separation)
	)
	hand_toolbar.add_child(sep_slider)

	var clear_hand_btn := Button.new()
	clear_hand_btn.text = "清空手牌"
	ThemeStyles.apply_button_theme(clear_hand_btn)
	clear_hand_btn.pressed.connect(clear_hand)
	hand_toolbar.add_child(clear_hand_btn)
	hand_vbox.add_child(hand_toolbar)

	var hand_scroll := ScrollContainer.new()
	hand_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hand_hbox = HBoxContainer.new()
	_hand_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hand_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_hand_hbox.add_theme_constant_override("separation", _hand_separation)
	hand_scroll.add_child(_hand_hbox)
	hand_vbox.add_child(hand_scroll)

	_status_banner_label = Label.new()
	_status_banner_label.text = "提示：点击任意卡牌选中；右键或按 R 旋转双色牌；拖拽或点击槽位出牌放置。"
	_status_banner_label.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
	_status_banner_label.add_theme_font_size_override("font_size", 12)
	hand_vbox.add_child(_status_banner_label)

	hand_panel.add_child(hand_vbox)
	arena_vbox.add_child(hand_panel)

# ==============================================================================
# 4. 右侧面板：放大实时预览台 + 单卡/批量控制动作
# ==============================================================================

func _build_right_panel() -> void:
	if right_vbox == null:
		return
	_clear_children(right_vbox)

	_add_section_header(right_vbox, "🔍 当前选中卡牌实时预览")

	_target_info_label = Label.new()
	_target_info_label.text = "未选中卡牌"
	_target_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_vbox.add_child(_target_info_label)

	var preview_bg := PanelContainer.new()
	preview_bg.custom_minimum_size = Vector2(0, 260)
	var p_sb := ThemeStyles.make_flat_style(Color(0.05, 0.06, 0.09, 1.0), ThemeStyles.COLOR_GOLD_ACCENT, ThemeStyles.RADIUS_MD, 1)
	preview_bg.add_theme_stylebox_override("panel", p_sb)
	_preview_holder = CenterContainer.new()
	preview_bg.add_child(_preview_holder)
	right_vbox.add_child(preview_bg)

	_add_section_header(right_vbox, "⚡ 卡牌逻辑与批量控制")

	var action_specs := [
		{"text": "🔄 旋转双色牌 (180°)", "cb": rotate_selected_card},
		{"text": "🃏 翻面当前选中卡 (正/背)", "cb": toggle_selected_face_down},
		{"text": "▶ 打出到首个合法槽位", "cb": play_selected_to_first_valid_slot},
		{"text": "✨ 批量应用当前美术到全部卡牌", "cb": apply_current_overrides_to_all_cards},
		{"text": "🩹 清除当前卡牌美术覆盖", "cb": clear_selected_art_overrides},
		{"text": "💾 保存美术到游戏资源 (.tres)", "cb": func() -> void: save_selected_to_game_resource(false)},
		{"text": "💾 保存全部(含数值/花色)到资源", "cb": func() -> void: save_selected_to_game_resource(true)}
	]
	for spec in action_specs:
		var btn := Button.new()
		btn.text = spec["text"]
		ThemeStyles.apply_button_theme(btn)
		btn.pressed.connect(spec["cb"])
		right_vbox.add_child(btn)

	right_vbox.add_child(HSeparator.new())
	_add_section_header(right_vbox, "🌟 复苏区快捷动作")

	var rev_row := HBoxContainer.new()
	rev_row.add_theme_constant_override("separation", 6)
	for st_info in [
		{"text": "全沉睡", "st": EternalState.Status.SLEEPING},
		{"text": "全复苏", "st": EternalState.Status.AWAKENED},
		{"text": "全净化", "st": EternalState.Status.PURIFIED}
	]:
		var b := Button.new()
		b.text = st_info["text"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ThemeStyles.apply_button_theme(b)
		var st: EternalState.Status = st_info["st"]
		b.pressed.connect(func() -> void:
			for idx in range(_shrine_cards.size()):
				set_eternal_status(idx, st)
		)
		rev_row.add_child(b)
	right_vbox.add_child(rev_row)

# ==============================================================================
# 5. 全卡牌图鉴模式 (一次预览并调试全部卡牌)
# ==============================================================================

func switch_view_mode(gallery_mode: bool) -> void:
	if hover_3d_controller != null and is_instance_valid(hover_3d_controller):
		hover_3d_controller.clear_hover()
	_is_gallery_mode = gallery_mode
	if arena_vbox:
		arena_vbox.visible = not gallery_mode
	if gallery_scroll:
		gallery_scroll.visible = gallery_mode
	if mode_toggle_btn:
		mode_toggle_btn.text = "🎮 返回交互桌面" if gallery_mode else "📚 切换全卡牌图鉴"
	if gallery_mode and _gallery_views.is_empty():
		build_all_cards_gallery()

func build_all_cards_gallery() -> void:
	if gallery_vbox == null:
		return
	_clear_children(gallery_vbox)
	_gallery_views.clear()

	# 1. 游戏真实基础与特殊卡牌 (data/cards/*.tres)
	var real_defs := CardDatabase.get_all_card_defs()
	_add_gallery_group_title("1. 游戏真实基础与特殊卡牌 (%d 张 | data/cards/*.tres，支持修改后保存同步)" % real_defs.size())
	var real_flow := _create_gallery_flow()
	for def in real_defs:
		var inst := CardInstance.new(_alloc_id(), def, 0)
		var cv := CardViewFactory.create_card_view(inst, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
		if cv != null:
			cv.set_meta("real_card_def", def)
			_register_gallery_card(real_flow, cv)

	# 2. 游戏真实永恒者展示牌 (data/eternals/*.tres)
	var et_defs := EternalDatabase.get_all_eternal_defs()
	_add_gallery_group_title("2. 游戏真实永恒者展示牌 (%d 位 | data/eternals/*.tres，支持修改后保存同步)" % et_defs.size())
	var et_flow := _create_gallery_flow()
	for et_def in et_defs:
		var ev: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
		ev.eternal_id = et_def.eternal_id
		ev.display_context = EternalCardView.DisplayContext.REVIVAL_SHRINE
		ev.current_status = EternalState.Status.AWAKENED
		ev.set_meta("real_eternal_def", et_def)
		ev.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				_select_target_view(ev)
		)
		et_flow.add_child(ev)
		ev.mouse_filter = Control.MOUSE_FILTER_STOP
		ev.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_gallery_views.append(ev)

	# 3. 游戏真实永恒者专属牌库 (12 位 × 8 张 = 96 张)
	_add_gallery_group_title("3. 永恒者真实专属牌库 (各 8 张 | 嵌入于 data/eternals/*.tres，支持修改后保存同步)")
	for et_def in et_defs:
		if et_def.deck_cards.is_empty():
			continue
		var sub_lbl := Label.new()
		sub_lbl.text = "  • %s (%s) — %d 张" % [et_def.display_name, et_def.code, et_def.deck_cards.size()]
		sub_lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_TEXT_SECONDARY)
		gallery_vbox.add_child(sub_lbl)
		var deck_flow := _create_gallery_flow()
		for card_def in et_def.deck_cards:
			if card_def == null:
				continue
			var inst := CardInstance.new(_alloc_id(), card_def, -1)
			var cv := CardViewFactory.create_card_view(inst, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
			if cv != null:
				cv.set_meta("real_card_def", card_def)
				cv.set_meta("owner_eternal_def", et_def)
				_register_gallery_card(deck_flow, cv)

	# 4. 补充美术预览：全 1~9 数字与常用双色预览
	_add_gallery_group_title("4. 补充测试样本 (6~9 高数字、双色与全 12 种能力样式预览)")
	var extra_flow := _create_gallery_flow()
	for col in [CardDefinition.CardColor.RED, CardDefinition.CardColor.BLUE, CardDefinition.CardColor.GREEN, CardDefinition.CardColor.YELLOW, CardDefinition.CardColor.PURPLE]:
		for n in [6, 7, 8, 9]:
			var def := CardDefinition.new()
			def.card_id = StringName("GAL_%d_%d" % [col, n])
			def.card_type = CardDefinition.CardType.NUMBER
			def.number_value = n
			def.primary_color = col
			var cv := CardViewFactory.create_card_view(CardInstance.new(_alloc_id(), def, 0), CardViewFactory.DisplayContext.INTERACTIVE_HAND)
			_register_gallery_card(extra_flow, cv)
	for ab_id in AbilityCardView.ABILITY_DISPLAY_CONFIG.keys():
		var def := CardDefinition.new()
		def.card_id = StringName("GAL_%s" % String(ab_id))
		def.card_type = CardDefinition.CardType.ABILITY
		def.ability_id = ab_id
		_register_gallery_card(extra_flow, CardViewFactory.create_card_view(CardInstance.new(_alloc_id(), def, 0), CardViewFactory.DisplayContext.INTERACTIVE_HAND))

func _add_gallery_group_title(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_GOLD_ACCENT)
	gallery_vbox.add_child(lbl)

func _create_gallery_flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	gallery_vbox.add_child(flow)
	return flow

func _register_gallery_card(parent: Control, cv: Control) -> void:
	if cv == null:
		return
	# 图鉴由 CardHover3DController 统一接管 3D 悬停，关闭手牌上浮避免 FlowContainer 内多行卡牌飞向 y=0
	if "enable_hover_lift" in cv:
		cv.set("enable_hover_lift", false)
	parent.add_child(cv)
	_gallery_views.append(cv)
	if cv.has_signal("card_clicked"):
		cv.card_clicked.connect(func(_v: Control) -> void: _select_target_view(cv))

# ==============================================================================
# 6. 核心交互逻辑：发牌、手牌整理、出牌放置、双色旋转、永恒者复苏
# ==============================================================================

func _alloc_id() -> int:
	var id := _next_instance_id
	_next_instance_id += 1
	return id

func spawn_number_card_to_hand(num: int, color: CardDefinition.CardColor) -> int:
	var color_names := {
		CardDefinition.CardColor.RED: "RED",
		CardDefinition.CardColor.BLUE: "BLUE",
		CardDefinition.CardColor.GREEN: "GREEN",
		CardDefinition.CardColor.YELLOW: "YELLOW",
		CardDefinition.CardColor.PURPLE: "PURPLE"
	}
	var real_id := StringName("STARTER_%s_%d" % [color_names.get(color, "RED"), num])
	var def := CardDatabase.get_card_def(real_id)
	if def == null:
		def = CardDefinition.new()
		def.card_id = StringName("SB_NUM_%d_%d" % [color, num])
		def.card_type = CardDefinition.CardType.NUMBER
		def.number_value = num
		def.primary_color = color
	return _add_definition_to_hand(def)

func spawn_dual_card_to_hand(num: int, primary: CardDefinition.CardColor, secondary: CardDefinition.CardColor) -> int:
	var def := CardDefinition.new()
	def.card_id = StringName("SB_DUAL_%d_%d_%d" % [primary, secondary, num])
	def.card_type = CardDefinition.CardType.DUAL_COLOR
	def.number_value = num
	def.primary_color = primary
	def.secondary_color = secondary
	return _add_definition_to_hand(def)

func spawn_rare_card_to_hand() -> int:
	var def := CardDatabase.get_card_def(&"RARE_WILD_DEER")
	if def == null:
		def = CardDefinition.new()
		def.card_id = &"RARE_SANDBOX"
		def.card_type = CardDefinition.CardType.RARE
		def.rarity = CardDefinition.Rarity.RARE
	return _add_definition_to_hand(def)

func spawn_ability_card_to_hand(ability_id: StringName) -> int:
	var def := CardDefinition.new()
	def.card_id = StringName("SB_%s" % String(ability_id))
	def.card_type = CardDefinition.CardType.ABILITY
	def.ability_id = ability_id
	return _add_definition_to_hand(def)

func _add_definition_to_hand(def: CardDefinition) -> int:
	var cid := _alloc_id()
	var inst := CardInstance.new(cid, def, 0)
	inst.current_zone = CardInstance.Zone.PLAYER_HAND
	sandbox_state.card_instances[cid] = inst
	sandbox_state.get_player(0).hand.append(cid)
	_refresh_hand_views()
	select_hand_card(cid)
	return cid

## 手牌整理：支持 color / number / type / shuffle
func sort_hand(mode: String) -> void:
	var player := sandbox_state.get_player(0)
	if player == null or player.hand.is_empty():
		return
	if mode == "shuffle":
		player.hand.shuffle()
	else:
		player.hand.sort_custom(func(a_id: int, b_id: int) -> bool:
			var a := sandbox_state.get_card(a_id)
			var b := sandbox_state.get_card(b_id)
			if a == null or b == null or a.definition == null or b.definition == null:
				return a_id < b_id
			match mode:
				"color":
					if a.definition.primary_color != b.definition.primary_color:
						return int(a.definition.primary_color) < int(b.definition.primary_color)
					return a.get_effective_number() < b.get_effective_number()
				"number":
					if a.get_effective_number() != b.get_effective_number():
						return a.get_effective_number() < b.get_effective_number()
					return int(a.definition.primary_color) < int(b.definition.primary_color)
				"type":
					if a.definition.card_type != b.definition.card_type:
						return int(a.definition.card_type) < int(b.definition.card_type)
					return a.get_effective_number() < b.get_effective_number()
				_:
					return a_id < b_id
		)
	_refresh_hand_views()
	_set_status("已完成手牌整理 (%s)" % mode)

func select_hand_card(card_id: int) -> void:
	_selected_hand_card_id = card_id
	for cid in _hand_views:
		var cv: Control = _hand_views[cid]
		if is_instance_valid(cv) and cv.has_method("set_selected"):
			cv.set_selected(cid == card_id)
	if _hand_views.has(card_id):
		_select_target_view(_hand_views[card_id])
	_refresh_slot_highlights()

func rotate_selected_card() -> void:
	if _selected_hand_card_id <= 0:
		_set_status("请先在手牌中选中一张双色牌")
		return
	rotate_card(_selected_hand_card_id)

func rotate_card(card_id: int) -> void:
	var inst := sandbox_state.get_card(card_id)
	if inst == null:
		return
	inst.is_rotated = not inst.is_rotated
	var cv: Control = _hand_views.get(card_id, null)
	if cv != null and is_instance_valid(cv) and cv.has_method("rotate_colors"):
		cv.rotate_colors(true)
	if _preview_card_view != null and is_instance_valid(_preview_card_view) and _preview_card_view.has_method("rotate_colors"):
		_preview_card_view.rotate_colors(false)
	_refresh_slot_highlights()
	_set_status("已旋转卡牌 #%d (双色主副边缘对调)" % card_id)

func play_card_to_slot(card_id: int, row: int, slot_col: int) -> bool:
	var player := sandbox_state.get_player(0)
	var inst := sandbox_state.get_card(card_id)
	if player == null or inst == null or not player.has_card_in_hand(card_id):
		return false
	if row < 0 or row >= FIELD_ROWS or slot_col < 0 or slot_col >= FIELD_COLS:
		return false

	if _strict_rule_mode:
		var res := PlacementValidator.validate_placement(sandbox_state, 0, card_id, row, slot_col)
		if not res.is_valid:
			_set_status("放置被规则拦截：%s" % res.error_message)
			return false
	elif sandbox_state.field.grid[row][slot_col] != -1:
		_set_status("该卡槽已有卡牌，请先点击槽位收回或清空")
		return false

	# 保留当前手牌视图上的美术覆盖配置，带入场地槽位
	var prev_overrides: Dictionary = {}
	var prev_face_down := false
	var old_view: Control = _hand_views.get(card_id, null)
	if old_view != null and is_instance_valid(old_view):
		if "art_overrides" in old_view:
			prev_overrides = (old_view.get("art_overrides") as Dictionary).duplicate()
		if "is_face_down" in old_view:
			prev_face_down = bool(old_view.get("is_face_down"))

	player.hand.erase(card_id)
	inst.current_zone = CardInstance.Zone.FIELD
	inst.slot_coord = Vector2i(row, slot_col)
	sandbox_state.field.grid[row][slot_col] = card_id

	var slot_node: CardSlot = _field_slots[row][slot_col]
	var slot_card_view := CardViewFactory.create_card_view(inst, CardViewFactory.DisplayContext.FIELD_SLOT)
	if slot_card_view != null:
		if not prev_overrides.is_empty() and slot_card_view.has_method("apply_art_overrides"):
			slot_card_view.apply_art_overrides(prev_overrides)
		if prev_face_down and slot_card_view.has_method("set_face_down"):
			slot_card_view.set_face_down(true, false)
		slot_node.set_card_view(slot_card_view, card_id)
		if is_inside_tree():
			CardAnimator.animate_card_snap_to_slot(slot_card_view, slot_node, get_tree())
		_select_target_view(slot_card_view)

	if _selected_hand_card_id == card_id:
		_selected_hand_card_id = -1
	_refresh_hand_views()
	_refresh_slot_highlights()
	_set_status("已将卡牌 #%d 放置到 (%d, %d)" % [card_id, row, slot_col])
	return true

func return_slot_card_to_hand(row: int, slot_col: int) -> void:
	if row < 0 or row >= FIELD_ROWS or slot_col < 0 or slot_col >= FIELD_COLS:
		return
	var slot_node: CardSlot = _field_slots[row][slot_col]
	var cid := slot_node.current_card_id
	if cid <= 0:
		return
	var inst := sandbox_state.get_card(cid)
	if inst != null:
		inst.current_zone = CardInstance.Zone.PLAYER_HAND
		inst.slot_coord = Vector2i(-1, -1)
		sandbox_state.get_player(0).hand.append(cid)
	sandbox_state.field.grid[row][slot_col] = -1
	slot_node.clear_card_view()
	_refresh_hand_views()
	_refresh_slot_highlights()
	_set_status("已将槽位 (%d, %d) 的卡牌收回手牌" % [row, slot_col])

func play_selected_to_first_valid_slot() -> void:
	if _selected_hand_card_id <= 0:
		_set_status("请先选中一张手牌")
		return
	for r in range(FIELD_ROWS):
		for c in range(FIELD_COLS):
			if _is_slot_valid_for_card(_selected_hand_card_id, r, c):
				play_card_to_slot(_selected_hand_card_id, r, c)
				return
	_set_status("当前没有可放置的合法空槽")

func spawn_eternal_to_shrine(eternal_id: StringName, shrine_idx: int) -> void:
	if shrine_idx < 0 or shrine_idx >= _shrine_cards.size():
		return
	var ev := _shrine_cards[shrine_idx]
	ev.eternal_id = eternal_id
	ev.current_status = EternalState.Status.SLEEPING
	ev.set_display_context(EternalCardView.DisplayContext.REVIVAL_SHRINE)
	ev.mouse_filter = Control.MOUSE_FILTER_STOP
	ev.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if ev.is_inside_tree():
		ev._update_view()

func cycle_eternal_status(shrine_idx: int) -> void:
	if shrine_idx < 0 or shrine_idx >= _shrine_cards.size():
		return
	var ev := _shrine_cards[shrine_idx]
	match ev.current_status:
		EternalState.Status.SLEEPING, EternalState.Status.UNREVIVED:
			set_eternal_status(shrine_idx, EternalState.Status.AWAKENED)
		EternalState.Status.AWAKENED, EternalState.Status.REVIVED:
			set_eternal_status(shrine_idx, EternalState.Status.PURIFIED)
		_:
			set_eternal_status(shrine_idx, EternalState.Status.SLEEPING)

func set_eternal_status(shrine_idx: int, target_status: EternalState.Status) -> void:
	if shrine_idx < 0 or shrine_idx >= _shrine_cards.size():
		return
	var ev := _shrine_cards[shrine_idx]
	if target_status == EternalState.Status.AWAKENED:
		ev.current_status = EternalState.Status.AWAKENED
		if ev.is_inside_tree():
			CardAnimator.animate_card_spin_180(ev, get_tree(), func() -> void:
				ev._update_view()
			)
		else:
			ev._update_view()
		_set_status("永恒者 %s 已复苏（全彩觉醒态）" % String(ev.eternal_id))
	elif target_status == EternalState.Status.PURIFIED:
		if ev.is_inside_tree():
			ev.play_curse_purify_transition()
		else:
			ev.current_status = EternalState.Status.PURIFIED
			ev._update_view()
		_set_status("永恒者 %s 诅咒已净化" % String(ev.eternal_id))
	else:
		ev.current_status = EternalState.Status.SLEEPING
		ev._update_view()
		_set_status("永恒者 %s 重置为沉睡灰雕态" % String(ev.eternal_id))
	if _selected_target_view == ev:
		_rebuild_preview_card()

# ==============================================================================
# 7. 美术热替换与目标同步
# ==============================================================================

func _select_target_view(view: Control) -> void:
	_selected_target_view = view
	if _target_info_label:
		if view is NumberCardView:
			var nv := view as NumberCardView
			_target_info_label.text = "数字/特殊卡 #%d (数值:%d)" % [nv.card_instance_id, nv.number_value]
			if _num_spin:
				_num_spin.set_value_no_signal(nv.number_value)
			if _primary_color_option:
				_select_color_option(_primary_color_option, nv.primary_color)
			if _secondary_color_option:
				_select_color_option(_secondary_color_option, nv.secondary_color)
		elif view is AbilityCardView:
			var av := view as AbilityCardView
			_target_info_label.text = "能力卡：%s" % av.ability_title
		elif view is EternalCardView:
			var ev := view as EternalCardView
			_target_info_label.text = "永恒者：%s (%s)" % [ev.eternal_id, ev.name_label.text if ev.name_label else ""]
	_rebuild_preview_card()

func apply_art_override_to_target(key: StringName, value: Variant) -> void:
	if _selected_target_view == null or not is_instance_valid(_selected_target_view):
		return
	if _selected_target_view.has_method("set_art_override"):
		_selected_target_view.set_art_override(key, value)
	_rebuild_preview_card()

func apply_current_overrides_to_all_cards() -> void:
	if _selected_target_view == null or not is_instance_valid(_selected_target_view) or not ("art_overrides" in _selected_target_view):
		return
	var src_overrides: Dictionary = (_selected_target_view.get("art_overrides") as Dictionary).duplicate()
	for cv in _get_all_editable_views():
		if cv != _selected_target_view and cv.has_method("apply_art_overrides"):
			cv.apply_art_overrides(src_overrides)
	_set_status("已将当前选中卡牌的美术配置批量应用到桌面与图鉴全部卡牌")

func clear_selected_art_overrides() -> void:
	if _selected_target_view != null and is_instance_valid(_selected_target_view) and _selected_target_view.has_method("clear_art_overrides"):
		_selected_target_view.clear_art_overrides()
		_rebuild_preview_card()
		_set_status("已重置当前卡牌的美术覆盖")

## 将当前选中卡牌的美术（及可选数值）保存回真实的 .tres 游戏资源，同步至正式对局
func save_selected_to_game_resource(include_gameplay_stats: bool = false) -> bool:
	if _selected_target_view == null or not is_instance_valid(_selected_target_view):
		_set_status("请先选中一张卡牌或永恒者")
		return false

	var ov: Dictionary = _selected_target_view.get("art_overrides") if "art_overrides" in _selected_target_view else {}

	# 情况 1：永恒者展示牌 (EternalDefinition)
	if _selected_target_view is EternalCardView:
		var ev := _selected_target_view as EternalCardView
		var et_def: EternalDefinition = ev.get_meta("real_eternal_def", null) as EternalDefinition
		if et_def == null:
			et_def = EternalDatabase.get_eternal_def(ev.eternal_id)
		if et_def == null or et_def.resource_path == "":
			_set_status("未找到 %s 对应的 .tres 资源文件，无法保存" % String(ev.eternal_id))
			return false
		var slug := String(et_def.eternal_id).to_lower()
		if ov.has(&"base_tex"): et_def.base_texture = _ensure_res_texture(ov[&"base_tex"] as Texture2D, slug, "base")
		if ov.has(&"frame_tex"): et_def.frame_texture = _ensure_res_texture(ov[&"frame_tex"] as Texture2D, slug, "frame")
		if ov.has(&"back_tex"): et_def.back_texture = _ensure_res_texture(ov[&"back_tex"] as Texture2D, slug, "back")
		if ov.has(&"icon_tex"): et_def.icon_texture = _ensure_res_texture(ov[&"icon_tex"] as Texture2D, slug, "icon")
		if ov.has(&"illust_tex"): et_def.portrait_texture = _ensure_res_texture(ov[&"illust_tex"] as Texture2D, slug, "portrait")
		if ov.has(&"custom_icon_text"): et_def.custom_icon_text = String(ov[&"custom_icon_text"])
		if ov.has(&"custom_title_text"): et_def.custom_title_text = String(ov[&"custom_title_text"])
		if ov.has(&"custom_desc_text"): et_def.custom_desc_text = String(ov[&"custom_desc_text"])
		if ov.has(&"custom_number_text"): et_def.custom_number_text = String(ov[&"custom_number_text"])
		var err := ResourceSaver.save(et_def, et_def.resource_path)
		if err == OK:
			_set_status("💾 已同步永恒者资源：%s" % et_def.resource_path)
			return true
		_set_status("保存失败 (错误码 %d)" % err)
		return false

	# 情况 2：普通/特殊/能力卡牌 (CardDefinition)
	var card_def: CardDefinition = _selected_target_view.get_meta("real_card_def", null) as CardDefinition if _selected_target_view.has_meta("real_card_def") else null
	var owner_et: EternalDefinition = _selected_target_view.get_meta("owner_eternal_def", null) as EternalDefinition if _selected_target_view.has_meta("owner_eternal_def") else null
	if card_def == null and "card_instance_id" in _selected_target_view:
		var inst := sandbox_state.get_card(int(_selected_target_view.get("card_instance_id")))
		if inst != null and inst.definition != null and inst.definition.resource_path != "":
			card_def = inst.definition

	if card_def == null:
		_set_status("当前选中的是临时测试样本，请从「全卡牌图鉴」1~3区选择真实卡牌保存")
		return false

	var c_slug := String(card_def.card_id).to_lower()
	if ov.has(&"base_tex"): card_def.base_texture = _ensure_res_texture(ov[&"base_tex"] as Texture2D, c_slug, "base")
	if ov.has(&"frame_tex"): card_def.frame_texture = _ensure_res_texture(ov[&"frame_tex"] as Texture2D, c_slug, "frame")
	if ov.has(&"back_tex"): card_def.back_texture = _ensure_res_texture(ov[&"back_tex"] as Texture2D, c_slug, "back")
	if ov.has(&"icon_tex"): card_def.icon_texture = _ensure_res_texture(ov[&"icon_tex"] as Texture2D, c_slug, "icon")
	if ov.has(&"illust_tex"): card_def.illust_texture = _ensure_res_texture(ov[&"illust_tex"] as Texture2D, c_slug, "illust")
	if ov.has(&"custom_icon_text"): card_def.custom_icon_text = String(ov[&"custom_icon_text"])
	if ov.has(&"custom_title_text"): card_def.custom_title_text = String(ov[&"custom_title_text"])
	if ov.has(&"custom_desc_text"): card_def.custom_desc_text = String(ov[&"custom_desc_text"])

	if include_gameplay_stats and _selected_target_view is NumberCardView:
		var nv := _selected_target_view as NumberCardView
		card_def.number_value = nv.number_value
		card_def.primary_color = nv.primary_color
		card_def.secondary_color = nv.secondary_color

	var save_err := ERR_CANT_CREATE
	var saved_path := ""
	if owner_et != null and owner_et.resource_path != "":
		save_err = ResourceSaver.save(owner_et, owner_et.resource_path)
		saved_path = owner_et.resource_path
	else:
		save_err = CardDatabase.save_card_def(card_def)
		saved_path = card_def.resource_path

	if save_err == OK:
		_set_status("💾 已同步卡牌资源：%s (%s)" % [String(card_def.card_id), saved_path])
		return true
	_set_status("保存失败 (错误码 %d)" % save_err)
	return false

## 确保贴图归档到 res://assets/custom_art/ 下，避免保存 .tres 时丢失外部绝对路径
func _ensure_res_texture(tex: Texture2D, slug: String, key_name: String) -> Texture2D:
	if tex == null:
		return null
	if tex.resource_path != "" and tex.resource_path.begins_with("res://"):
		return tex
	var img := tex.get_image()
	if img == null or img.is_empty():
		return tex
	var dir_path := "res://assets/custom_art"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var out_res_path := "%s/%s_%s.png" % [dir_path, slug, key_name]
	var abs_out := ProjectSettings.globalize_path(out_res_path)
	if img.save_png(abs_out) == OK:
		var reloaded := ImageTexture.create_from_image(img)
		reloaded.take_over_path(out_res_path)
		return reloaded
	return tex

func toggle_selected_face_down() -> void:
	if _selected_target_view == null or not is_instance_valid(_selected_target_view):
		return
	if _selected_target_view.has_method("set_face_down") and "is_face_down" in _selected_target_view:
		var next_state := not bool(_selected_target_view.get("is_face_down"))
		_selected_target_view.set_face_down(next_state, true)
		_rebuild_preview_card()

func toggle_all_face_down() -> void:
	_all_face_down = not _all_face_down
	for cv in _get_all_editable_views():
		if cv.has_method("set_face_down"):
			cv.set_face_down(_all_face_down, false)
	_rebuild_preview_card()
	_set_status("全部卡牌已切换为：%s" % ("背面 (卡背)" if _all_face_down else "正面"))

func _on_local_texture_selected(file_path: String) -> void:
	if _pending_file_target_key == &"":
		return
	var img := Image.load_from_file(file_path)
	if img == null or img.is_empty():
		_set_status("加载本地图片失败：%s" % file_path)
		return
	var tex := ImageTexture.create_from_image(img)
	_custom_loaded_textures[file_path] = tex
	var opt: OptionButton = _element_option_buttons.get(_pending_file_target_key, null)
	if opt != null:
		opt.add_item("[本地] %s" % file_path.get_file())
		opt.select(opt.item_count - 1)
	apply_art_override_to_target(_pending_file_target_key, tex)
	_set_status("已导入本地贴图并应用：%s" % file_path.get_file())

func _on_tint_or_alpha_changed(alpha_val: float) -> void:
	if _tint_picker == null:
		return
	var c := _tint_picker.color
	c.a = alpha_val
	apply_art_override_to_target(&"base_modulate", c)
	apply_art_override_to_target(&"frame_modulate", c)

func _on_number_or_color_changed(_val: float) -> void:
	if _selected_target_view is NumberCardView:
		var nv := _selected_target_view as NumberCardView
		nv.number_value = int(_num_spin.value)
		nv.primary_color = _get_selected_color(_primary_color_option)
		nv.secondary_color = _get_selected_color(_secondary_color_option)
		nv._update_view()
		var inst := sandbox_state.get_card(nv.card_instance_id)
		if inst != null and inst.definition != null:
			inst.definition.number_value = nv.number_value
			inst.definition.primary_color = nv.primary_color
			inst.definition.secondary_color = nv.secondary_color
		_refresh_slot_highlights()
		_rebuild_preview_card()
	elif _selected_target_view is EternalCardView:
		apply_art_override_to_target(&"custom_number_text", str(int(_num_spin.value)))

func _rebuild_preview_card() -> void:
	if _preview_holder == null:
		return
	_clear_children(_preview_holder)
	_preview_card_view = null
	if _selected_target_view == null or not is_instance_valid(_selected_target_view):
		return

	var clone: Control = null
	if _selected_target_view is NumberCardView:
		var src := _selected_target_view as NumberCardView
		var c: NumberCardView = PREFAB_NUMBER_CARD.instantiate()
		c.is_interactive = false
		c.is_rare_wild = src.is_rare_wild
		c.is_camp_reward = src.is_camp_reward
		c.setup(src.card_instance_id, src.number_value, src.primary_color, src.secondary_color, src.is_rare_wild)
		c.art_overrides = src.art_overrides.duplicate()
		c.is_face_down = src.is_face_down
		clone = c
	elif _selected_target_view is AbilityCardView:
		var src := _selected_target_view as AbilityCardView
		var c: AbilityCardView = PREFAB_ABILITY_CARD.instantiate()
		c.is_interactive = false
		c._ability_id = src._ability_id
		c.setup(src.card_instance_id, src.ability_title, src.ability_symbol, src.ability_desc)
		c.art_overrides = src.art_overrides.duplicate()
		c.is_face_down = src.is_face_down
		clone = c
	elif _selected_target_view is EternalCardView:
		var src := _selected_target_view as EternalCardView
		var c: EternalCardView = PREFAB_ETERNAL_CARD.instantiate()
		c.is_interactive = false
		c.eternal_id = src.eternal_id
		c.current_status = src.current_status
		c.display_context = src.display_context
		c.art_overrides = src.art_overrides.duplicate()
		c.is_face_down = src.is_face_down
		clone = c

	if clone != null:
		var wrapper := Control.new()
		wrapper.custom_minimum_size = Vector2(165, 231)
		clone.scale = Vector2(1.45, 1.45)
		wrapper.add_child(clone)
		_preview_holder.add_child(wrapper)
		_preview_card_view = clone

# ==============================================================================
# 8. 刷新与辅助方法
# ==============================================================================

func _refresh_all() -> void:
	if hover_3d_controller != null and is_instance_valid(hover_3d_controller):
		hover_3d_controller.clear_hover()
	_refresh_hand_views()
	_refresh_slot_highlights()

func _refresh_hand_views() -> void:
	if _hand_hbox == null:
		return
	_clear_children(_hand_hbox)
	_hand_views.clear()
	var hand := sandbox_state.get_player(0).hand
	for cid in hand:
		var inst := sandbox_state.get_card(cid)
		var cv := CardViewFactory.create_card_view(inst, CardViewFactory.DisplayContext.INTERACTIVE_HAND)
		if cv != null:
			var captured_cid := cid
			if cv.has_signal("card_clicked"):
				cv.card_clicked.connect(func(_v: Control) -> void: select_hand_card(captured_cid))
			if cv.has_signal("card_rotated"):
				cv.card_rotated.connect(func(_v: Control) -> void:
					inst.is_rotated = not inst.is_rotated
					_refresh_slot_highlights()
				)
			cv.set_selected(cid == _selected_hand_card_id)
			_hand_hbox.add_child(cv)
			_hand_views[cid] = cv
	if _hand_info_label:
		_hand_info_label.text = "🖐 手牌区 (%d)" % hand.size()

func _refresh_slot_highlights() -> void:
	for r in range(FIELD_ROWS):
		for c in range(FIELD_COLS):
			var slot_node: CardSlot = _field_slots[r][c]
			if _selected_hand_card_id > 0:
				slot_node.set_legal(_is_slot_valid_for_card(_selected_hand_card_id, r, c))
			else:
				slot_node.set_legal(false)

func _is_slot_valid_for_card(card_id: int, row: int, slot_col: int) -> bool:
	if _strict_rule_mode:
		return PlacementValidator.validate_placement(sandbox_state, 0, card_id, row, slot_col).is_valid
	return sandbox_state.field.grid[row][slot_col] == -1

func _on_field_slot_clicked(row: int, slot_col: int, _is_river: bool) -> void:
	var slot_node: CardSlot = _field_slots[row][slot_col]
	if _selected_hand_card_id > 0 and _is_slot_valid_for_card(_selected_hand_card_id, row, slot_col):
		play_card_to_slot(_selected_hand_card_id, row, slot_col)
		return
	if slot_node.is_occupied():
		if Input.is_key_pressed(KEY_SHIFT):
			return_slot_card_to_hand(row, slot_col)
		elif slot_node.current_card_view != null:
			_select_target_view(slot_node.current_card_view)
			_set_status("已选中场上卡牌 (%d, %d)，可编辑美术（按住 Shift 点击可收回手牌）" % [row, slot_col])

func clear_field() -> void:
	for r in range(FIELD_ROWS):
		for c in range(FIELD_COLS):
			sandbox_state.field.grid[r][c] = -1
			(_field_slots[r][c] as CardSlot).clear_card_view()
	_refresh_slot_highlights()

func clear_hand() -> void:
	sandbox_state.get_player(0).hand.clear()
	_selected_hand_card_id = -1
	_refresh_hand_views()
	_refresh_slot_highlights()

func reset_sandbox() -> void:
	clear_field()
	clear_hand()
	_all_face_down = false
	_init_sandbox_state()
	_spawn_default_test_cards()
	_refresh_all()
	_set_status("沙盒桌面已重置")

func _on_spawn_selected_preset_to_hand() -> void:
	var catalog := _get_card_preset_catalog()
	var idx := _preset_card_option.selected
	if idx < 0 or idx >= catalog.size():
		return
	var entry: Dictionary = catalog[idx]
	match entry["kind"]:
		"number":
			spawn_number_card_to_hand(entry["num"], entry["color"])
		"dual":
			spawn_dual_card_to_hand(entry["num"], entry["p_color"], entry["s_color"])
		"rare":
			spawn_rare_card_to_hand()
		"camp":
			_add_definition_to_hand(CardFactory.get_camp_reward_definition())
		"ability":
			spawn_ability_card_to_hand(entry["ability_id"])

func _on_deal_sample_suite() -> void:
	_spawn_default_test_cards()
	_refresh_all()

func _on_put_eternal_to_next_shrine() -> void:
	var ids := _get_all_eternal_ids()
	var idx := _preset_eternal_option.selected
	if idx < 0 or idx >= ids.size():
		return
	var et_id := ids[idx]
	spawn_eternal_to_shrine(et_id, 0)
	_select_target_view(_shrine_cards[0])

func _get_all_editable_views() -> Array[Control]:
	var result: Array[Control] = []
	for cv in _hand_views.values():
		if is_instance_valid(cv):
			result.append(cv)
	for r in range(FIELD_ROWS):
		for c in range(FIELD_COLS):
			var slot_node: CardSlot = _field_slots[r][c]
			if slot_node.current_card_view != null and is_instance_valid(slot_node.current_card_view):
				result.append(slot_node.current_card_view)
	for ev in _shrine_cards:
		if is_instance_valid(ev):
			result.append(ev)
	for gv in _gallery_views:
		if is_instance_valid(gv):
			result.append(gv)
	return result

func _get_card_preset_catalog() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var color_names := {
		CardDefinition.CardColor.RED: "红",
		CardDefinition.CardColor.BLUE: "蓝",
		CardDefinition.CardColor.GREEN: "绿",
		CardDefinition.CardColor.YELLOW: "黄",
		CardDefinition.CardColor.PURPLE: "紫"
	}
	for col in color_names.keys():
		for n in [1, 2, 3, 4, 5]:
			list.append({"label": "数字牌：%s %d" % [color_names[col], n], "kind": "number", "num": n, "color": col})
	list.append({"label": "双色牌：红/绿 3", "kind": "dual", "num": 3, "p_color": CardDefinition.CardColor.RED, "s_color": CardDefinition.CardColor.GREEN})
	list.append({"label": "双色牌：蓝/黄 4", "kind": "dual", "num": 4, "p_color": CardDefinition.CardColor.BLUE, "s_color": CardDefinition.CardColor.YELLOW})
	list.append({"label": "双色牌：紫/红 5", "kind": "dual", "num": 5, "p_color": CardDefinition.CardColor.PURPLE, "s_color": CardDefinition.CardColor.RED})
	list.append({"label": "稀有牌：万能神鹿 R", "kind": "rare"})
	list.append({"label": "特殊牌：营地奖励卡", "kind": "camp"})
	for ab_id in AbilityCardView.ABILITY_DISPLAY_CONFIG.keys():
		list.append({"label": "能力卡：%s" % String(ab_id), "kind": "ability", "ability_id": ab_id})
	return list

func _get_all_eternal_ids() -> Array[StringName]:
	var ids: Array[StringName] = EternalDatabase.get_all_ids()
	ids.sort()
	return ids

func _populate_color_option(opt: OptionButton, include_none: bool) -> void:
	if include_none:
		opt.add_item("无 (单色)", CardDefinition.CardColor.NONE)
	opt.add_item("红 ▲", CardDefinition.CardColor.RED)
	opt.add_item("蓝 ◆", CardDefinition.CardColor.BLUE)
	opt.add_item("绿 ✚", CardDefinition.CardColor.GREEN)
	opt.add_item("黄 ●", CardDefinition.CardColor.YELLOW)
	opt.add_item("紫 ⬣", CardDefinition.CardColor.PURPLE)

func _select_color_option(opt: OptionButton, col: CardDefinition.CardColor) -> void:
	for i in range(opt.item_count):
		if opt.get_item_id(i) == int(col):
			opt.select(i)
			return

func _get_selected_color(opt: OptionButton) -> CardDefinition.CardColor:
	var idx := opt.selected
	if idx < 0:
		return CardDefinition.CardColor.NONE
	return opt.get_item_id(idx) as CardDefinition.CardColor

func _add_section_header(parent: Control, title: String) -> void:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", ThemeStyles.COLOR_HIGHLIGHT_SELECT)
	parent.add_child(lbl)

func _set_status(msg: String) -> void:
	if _status_banner_label:
		_status_banner_label.text = msg

func _clear_children(node: Node) -> void:
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()
