# 战场弃牌区 (漩涡) UI 组件与能力卡打出交互专项测试 (Task #76)
class_name TestVortexAbilitySlot
extends TestCase

const BoardViewScene := preload("res://scenes/board/BoardView.tscn")
const PlayCardCommand := preload("res://scripts/core/commands/PlayCardCommand.gd")

func _init() -> void:
	super._init("【任务 #76】战场弃牌区 (漩涡) UI 组件与能力卡打出交互专属测试")

func run_tests() -> void:
	await test_vortex_slot_nodes_and_labels()
	await test_ability_card_vortex_highlight_and_play()

func _mount(node: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.add_child(node)
		await tree.process_frame

func _unmount(node: Node) -> void:
	if node == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and node.get_parent() == tree.root:
		tree.root.remove_child(node)
	node.free()
	if tree != null:
		await tree.process_frame

func test_vortex_slot_nodes_and_labels() -> void:
	print("  >>> 子测试 1: BoardView 必须具备 VortexSlot 节点并实时展示弃牌区状态")
	var board: BoardView = BoardViewScene.instantiate()
	assert_not_null(board, "BoardView.tscn 必须可加载")
	await _mount(board)

	assert_not_null(board.vortex_slot, "BoardView 必须具备 vortex_slot 节点")
	assert_not_null(board.vortex_slot_label, "BoardView 必须具备 vortex_slot_label 节点")
	assert_false(board.vortex_slot.is_legal, "初始状态下弃牌槽严禁高亮")
	assert_true(board.vortex_slot_label.text.contains("0 张"), "初始弃牌数量应为 0 张")

	await _unmount(board)

func test_ability_card_vortex_highlight_and_play() -> void:
	print("  >>> 子测试 2: 选中手牌中的专属能力卡必须高亮弃牌槽，点击后成功打出")
	var board: BoardView = BoardViewScene.instantiate()
	await _mount(board)

	var engine := GameEngine.new()
	var cfg := StageRunConfig.create_solo_golems("STAGE_A_NATURE_STAR", 42)
	engine.initialize_stage_a(cfg, 42)
	board.setup(engine)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var st := engine.get_state()
	var seat: int = st.current_seat_id

	# 1. 给玩家塞一张女巫能力卡
	var witch_def := CardDefinition.new()
	witch_def.card_id = &"CARD_ABILITY_WITCH"
	witch_def.card_type = CardDefinition.CardType.ABILITY
	witch_def.ability_id = &"ABILITY_WITCH"
	witch_def.description = "女巫专属：免费合成宝石"
	var witch_card := st.create_card_instance(witch_def, seat)
	CardZones.move_card(st, witch_card.instance_id, CardInstance.Zone.PLAYER_HAND, {"seat_id": seat})

	# 确保神殿有未解咒神明
	st.revival_shrine = [&"ET_PHOENIX"]
	var et: EternalState = st.get_eternal(&"ET_PHOENIX")
	if et:
		et.status = EternalState.Status.REVIVED

	# 2. 模拟玩家点击手牌中的女巫能力卡
	board.state_machine.on_hand_card_clicked(witch_card.instance_id)
	await tree.process_frame

	# 3. 验证 VortexSlot 必须被高亮激活
	assert_true(board.vortex_slot.is_legal, "选中女巫专属能力卡后，弃牌槽必须被高亮激活 (is_legal = true)")

	# 4. 模拟点击 VortexSlot -> 进入 ABILITY_TARGET_MODE，由玩家选择配方并选择永恒者解咒
	board.vortex_slot.slot_clicked.emit(witch_card.instance_id)
	await tree.process_frame
	assert_equal(board.state_machine.current_state, InputStateMachine.State.ABILITY_TARGET_MODE, "女巫打入漩涡后必须进入目标选择模式")

	board.recipe_buttons[RuleEngine.RECIPE_2].emit_signal("pressed")
	await tree.process_frame
	board.revival_area.shrine_slot_selected.emit(0, &"ET_PHOENIX")
	await tree.process_frame

	# 5. 验证女巫能力卡已打入弃牌堆且生效
	assert_true(st.vortex_cards.has(witch_card.instance_id), "女巫能力卡必须已进入弃牌区 (vortex_cards)")
	assert_equal(board.state_machine.current_state, InputStateMachine.State.IDLE, "打出后状态机必须返回 IDLE")
	assert_false(board.vortex_slot.is_legal, "打出完成后弃牌槽高亮必须熄灭")

	await _unmount(board)
