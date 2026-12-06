# P0 牌桌粒子特效 (pixelfx_particles + BoardVfxController) 资产与全事件触发测试
class_name TestBoardVfxP0
extends TestCase

const PREFAB_BOARD := preload("res://scenes/board/BoardView.tscn")
const REGISTRY := preload("res://addons/pixelfx_particles/fx/registry.gd")

func _init() -> void:
	super._init("P0 牌桌粒子特效 (pixelfx_particles) 资产加载与 7 大事件触发测试")

func run_tests() -> void:
	test_p0_effect_scenes_loadable()
	test_all_12_eternals_revival_aura_and_shader_uniforms()
	await test_board_vfx_controller_triggers_all_p0_events()

func _get_tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func test_p0_effect_scenes_loadable() -> void:
	for fx_id in BoardVfxController.P0_EFFECT_IDS:
		assert_true(REGISTRY.EFFECTS.has(fx_id), "Registry 必须包含 P0 特效: %s" % fx_id)
		var path: String = String(REGISTRY.EFFECTS[fx_id]["path"])
		assert_true(ResourceLoader.exists(path), "P0 特效场景文件必须存在: %s" % path)
		var scene := ResourceLoader.load(path)
		assert_true(scene is PackedScene, "P0 特效必须可加载为 PackedScene: %s" % path)

func test_board_vfx_controller_triggers_all_p0_events() -> void:
	var eng := GameEngine.new()
	eng.set_presentation_sync_enabled(false)
	eng.initialize_stage_a(StageRunConfig.create_solo_golems(&"STAGE_A"), 2026)

	var board: BoardView = PREFAB_BOARD.instantiate() as BoardView
	_get_tree().root.add_child(board)
	board.setup(eng)
	await _get_tree().process_frame

	var vfx: BoardVfxController = board.vfx_controller
	assert_not_null(vfx, "BoardView 必须挂载 BoardVfxController")
	assert_true(vfx.enable_pixelfx_sound, "默认应保留 pixelfx 8-bit 音效试听开关")
	assert_equal(vfx.sound_bus, &"SFX", "pixelfx 音效必须走 SFX 总线以受设置面板控制")

	var spawned: Array[String] = []
	vfx.vfx_spawned.connect(func(fx_id: String, _pos: Vector2) -> void:
		spawned.append(fx_id)
	)

	var ev := eng.get_events()
	var r := eng.get_state().resources

	# 1. 永恒者复苏唤醒
	ev.eternal_awakened.emit(&"ET_PHOENIX", 0)
	assert_true(spawned.has(BoardVfxController.FX_ETERNAL_AWAKEN), "永恒者复苏应触发 holy/holy-pillar")

	# 2. 永恒者诅咒激活
	ev.eternal_curse_activated.emit(&"CURSE_PHOENIX", &"ET_PHOENIX")
	assert_true(spawned.has(BoardVfxController.FX_CURSE_ACTIVATE), "诅咒激活应触发 shadow/curse")

	# 3. 诅咒净化破碎
	ev.eternal_curse_appeased.emit(&"CURSE_PHOENIX")
	assert_true(spawned.has(BoardVfxController.FX_CURSE_SHATTER), "诅咒净化应触发 ice/ice-shatter")
	assert_true(spawned.has(BoardVfxController.FX_CURSE_BLESSING), "诅咒净化应叠加 holy/blessing")

	# 4. 宝石工坊普通合成
	ev.resources_changed.emit(r.available_hearts, r.spent_hearts, r.jewel_count - 1, r.star_count)
	assert_true(spawned.has(BoardVfxController.FX_JEWEL_CRAFT), "普通宝石合成应触发 pickups/collect-burst")

	# 5. 配方 8 奇迹星合成（宝石 -1 且 星星 +1）
	ev.resources_changed.emit(r.available_hearts, r.spent_hearts, r.jewel_count - 2, r.star_count + 1)
	assert_true(spawned.has(BoardVfxController.FX_MIRACLE_CRAFT), "奇迹星合成应触发 holy/holy-pillar")
	assert_true(spawned.has(BoardVfxController.FX_STAR_GAIN), "获得胜利之星应触发 ui/achievement")

	# 6. 生命之心消耗与恢复
	ev.resources_changed.emit(r.available_hearts - 1, r.spent_hearts + 1, r.jewel_count - 2, r.star_count + 1)
	assert_true(spawned.has(BoardVfxController.FX_HEART_LOST), "生命之心消耗应触发 ui/heart-lost")

	ev.resources_changed.emit(r.available_hearts, r.spent_hearts, r.jewel_count - 2, r.star_count + 1)
	assert_true(spawned.has(BoardVfxController.FX_HEART_HEAL), "生命之心恢复应触发 holy/heal")

	# 7. 胜利结算庆祝
	ev.game_victory.emit("4_STARS")
	assert_true(spawned.has(BoardVfxController.FX_VICTORY_CONFETTI), "胜利结算应触发 ui/confetti")

	# 8. 永恒者中央 3D 复苏围绕特效（Headless 下安全记录事件且无报错）
	var dummy_anchor := Node2D.new()
	board.add_child(dummy_anchor)
	vfx.spawn_eternal_revival_aura(dummy_anchor, &"ET_PHOENIX", Vector2(260, 360))
	assert_equal(vfx.last_vfx_id, "eternal_aura/phoenix_flame", "凤凰复苏围绕特效应记录 eternal_aura/phoenix_flame")
	assert_true(spawned.has("eternal_aura/phoenix_flame"), "凤凰复苏应发出 eternal_aura/phoenix_flame 信号")
	dummy_anchor.queue_free()

	board.queue_free()
	await _get_tree().process_frame

func test_all_12_eternals_revival_aura_and_shader_uniforms() -> void:
	var eternal_ids: Array[StringName] = [
		&"ET_PHOENIX", &"ET_MERMAID", &"ET_KING", &"ET_FAIRY",
		&"ET_GHOST", &"ET_SKELETON", &"ET_WITCH", &"ET_VAMPIRE",
		&"ET_MEDUSA", &"ET_MINOTAUR", &"ET_KRAKEN", &"ET_MUMMY",
	]
	var seen_tags: Dictionary = {}
	for et_id in eternal_ids:
		var theme: Dictionary = BoardVfxController.get_eternal_revival_theme(et_id)
		var tag: String = String(theme.get("tag", ""))
		assert_true(tag != "" and tag != "default_gold", "永恒者 %s 必须有专属复苏特效主题 tag" % String(et_id))
		assert_false(seen_tags.has(tag), "永恒者 %s 的专属特效 tag 不得重复: %s" % [String(et_id), tag])
		seen_tags[tag] = true
		assert_true(theme.get("tint") is Color, "永恒者 %s 必须定义主色调 tint" % String(et_id))
		assert_true(ResourceLoader.exists(String(theme.get("tex", ""))), "永恒者 %s 专属粒子贴图必须存在" % String(et_id))

	var shader := load("res://assets/shaders/card_3d_tilt.gdshader") as Shader
	assert_not_null(shader, "card_3d_tilt.gdshader 必须可加载")
	assert_true(shader.code.contains("desaturate_amount"), "3D 卡牌着色器必须支持 desaturate_amount 变彩参数")
	assert_true(shader.code.contains("awaken_flash"), "3D 卡牌着色器必须支持 awaken_flash 觉醒闪光参数")
	assert_true(shader.code.contains("awaken_tint"), "3D 卡牌着色器必须支持 awaken_tint 主题色参数")
