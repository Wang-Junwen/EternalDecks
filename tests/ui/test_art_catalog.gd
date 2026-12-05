# ArtCatalog 美术资产目录服务与安全回退单测
class_name TestArtCatalog
extends TestCase

func _init() -> void:
	super("ArtCatalog 美术资产目录与安全加载测试")

func run_tests() -> void:
	ArtCatalog.clear_cache()

	# 1. 验证基础核心贴图均可成功加载
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BRAND_ICON), "品牌图标 A-03 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BG_TABLETOP), "对局桌面 B-03 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_REVIVAL_PANEL), "复苏区底板 C-01 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_ETERNAL_EMPTY_SHRINE), "永恒者空神座 C-02 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_ETERNAL_PURIFY_OVERLAY), "神座净化覆盖层 C-03 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_JEWEL_WORKSHOP_ASTROLABE), "宝石工坊面板 C-04 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_MOUNTAIN_TRACK), "山脉行底轨 C-08 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_FIELD_SLOT), "场地卡槽框 C-11 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_RIVER_TRACK), "生命之河底轨 C-15 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_RIVER_REWARD_BASE), "河流奖励牌堆底座 C-16 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_VORTEX_WELL), "漩涡弃牌井 C-17 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_TERRAIN_DECK_BASE), "地形卡牌堆底座 C-18 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_BOARD_SEAT_PANEL), "玩家席位面板 C-19 应可加载")
	assert_not_null(ArtCatalog.get_card_back_texture(), "通用卡背 D-01 应可加载")
	assert_not_null(ArtCatalog.get_card_base_texture(), "数字卡底板 D-09 应可加载")
	assert_not_null(ArtCatalog.get_ability_frame_texture(), "能力卡卡框 D-33 应可加载")
	assert_not_null(ArtCatalog.get_eternal_frame_texture(), "永恒者卡框 E-00 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_CHAR_GOLEM_ALPHA), "魔像 α F-01 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_ICON_RUBY), "红宝石图标 G-05 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_ICON_RED_NUMBER), "朱砂红标记 G-20 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_ICON_CURSE_BAN), "诅咒禁令图标 G-30 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_UI_PANEL_SMALL), "小面板 H-02 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_UI_BUTTON_PRIMARY), "主按钮 H-04 应可加载")
	assert_not_null(ArtCatalog.load_texture(ArtCatalog.PATH_VFX_CARD_SELECT), "卡牌选中特效 I-10 应可加载")

	# 2. 验证语义化查询接口（已生成资源返回贴图，未生成资源返回 null 以触发回退）
	assert_not_null(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.RED), "红色数字卡框 D-10 应可加载")
	assert_not_null(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.BLUE), "蓝色数字卡框 D-11 应可加载")
	assert_not_null(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.GREEN), "绿色数字卡框 D-12 应可加载")
	assert_not_null(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.YELLOW), "黄色数字卡框 D-13 应可加载")
	assert_not_null(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.PURPLE), "紫色数字卡框 D-14 应可加载")
	assert_not_null(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.RED, CardDefinition.CardColor.GREEN), "红绿双色数字卡框 D-15 应可加载")
	assert_not_null(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.BLUE, CardDefinition.CardColor.YELLOW), "蓝黄双色数字卡框 D-16 应可加载")
	assert_true(ArtCatalog.get_card_frame_texture(CardDefinition.CardColor.RED, CardDefinition.CardColor.NONE, true) == null, "R 牌应返回 null 以保留全息极光")

	assert_not_null(ArtCatalog.get_card_totem_texture(CardDefinition.CardColor.RED), "红色图腾 D-17 应可加载")
	assert_not_null(ArtCatalog.get_card_totem_texture(CardDefinition.CardColor.BLUE), "蓝色图腾 D-18 应可加载")
	assert_not_null(ArtCatalog.get_card_totem_texture(CardDefinition.CardColor.GREEN), "绿色图腾 D-19 应可加载")
	assert_not_null(ArtCatalog.get_card_totem_texture(CardDefinition.CardColor.YELLOW), "黄色图腾 D-20 应可加载")
	assert_not_null(ArtCatalog.get_card_totem_texture(CardDefinition.CardColor.PURPLE), "紫色图腾 D-21 应可加载")

	assert_not_null(ArtCatalog.get_ability_illustration_texture(&"ABILITY_PHOENIX"), "凤凰能力卡插画 D-34 应可加载")
	assert_true(ArtCatalog.get_ability_illustration_texture(&"ABILITY_MEDUSA") == null, "美杜莎能力卡插画暂未生成应安全返回 null")

	assert_not_null(ArtCatalog.get_eternal_portrait_texture(&"ET_PHOENIX"), "凤凰立绘 E-01 应可加载")
	assert_not_null(ArtCatalog.get_eternal_portrait_texture(&"ET_MERMAID"), "美人鱼立绘 E-02 应可加载")
	assert_not_null(ArtCatalog.get_eternal_portrait_texture(&"ET_MEDUSA"), "美杜莎立绘 E-09 应可加载")
	assert_not_null(ArtCatalog.get_eternal_seal_texture(&"ET_PHOENIX"), "凤凰印章 E-01-S 应可加载")
	assert_true(ArtCatalog.get_eternal_portrait_texture(&"ET_FAIRY") == null, "妖精立绘暂未生成应安全返回 null")

	assert_not_null(ArtCatalog.get_terrain_illustration_texture(&"TERRAIN_CAMP"), "营地地形插画 D-50 应可加载")
	assert_not_null(ArtCatalog.get_terrain_illustration_texture(&"TERRAIN_MOUNTAIN"), "山脉地形插画 D-51 应可加载")
	assert_not_null(ArtCatalog.get_terrain_illustration_texture(&"TERRAIN_CAVE"), "洞穴地形插画 D-52 应可加载")
	assert_true(ArtCatalog.get_terrain_illustration_texture(&"TERRAIN_RIVER") == null, "未生成地形插画应安全返回 null")

	# 3. 验证不存在路径安全兜底与缓存一致性
	assert_true(ArtCatalog.load_texture("res://assets/not_exist/fake.jpg") == null, "不存在的路径应安全返回 null")
	var tex1 := ArtCatalog.get_card_base_texture()
	var tex2 := ArtCatalog.get_card_base_texture()
	assert_equal(tex1, tex2, "重复加载同一资源应命中缓存并返回相同实例")

	# 4. 验证 StyleBoxTexture 构造辅助器
	var sb := ArtCatalog.make_texture_stylebox(tex1, 12, Color(1, 1, 1, 0.9))
	assert_not_null(sb, "StyleBoxTexture 应成功构造")
	assert_equal(sb.texture, tex1, "StyleBoxTexture 应绑定目标贴图")
	assert_equal(sb.texture_margin_left, 12.0, "九宫格左边距应生效")
	assert_equal(sb.texture_margin_right, 12.0, "九宫格右边距应生效")
