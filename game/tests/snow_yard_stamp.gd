extends SceneTree
## 雪人印章独立验收：family_craft / family_craft_art / family_craft_menu 三层。
## 只使用内存中的角色与前院记录，日记使用正式实现；不写真实档。
const Craft := preload("res://snow_street/family_craft.gd")
const Art := preload("res://snow_street/family_craft_art.gd")
const Menu := preload("res://snow_street/family_craft_menu.gd")
const Notes := preload("res://snow_street/family_craft_notes.gd")
const Pages := preload("res://snow_street/family_pages.gd")
const Diary := preload("res://snow_street/family_diary.gd")
const Wishes := preload("res://snow_street/snow_wishes.gd")

const BODY_AT := Vector2(-.3, .55)
const EDGE_AT := Vector2(.362, -.299)


class Habits:
    func remember(_sim, _kind: String, _who: Array, _detail: String) -> void:
        pass


class Tale:
    var key := ""
    var active_lock := false

    func active() -> bool:
        return active_lock


class Days:
    var diary := Diary.new()
    var craft := Craft.new()
    var habits := Habits.new()
    var bonds := Habits.new()
    var mail := Habits.new()
    var tale := Tale.new()
    var purse := {"unlocked": true, "coins": 60}
    var photos := []
    var wave := 0


class Sim:
    const HEROES := Craft.Cast.HEROES
    var days := Days.new()
    var done := {}
    var year := 2026
    var month := 12
    var date := 26
    var minutes := 750
    var selected := 0
    var people := [{"busy": ""}, {"busy": ""}, {"busy": "睡觉"}, {"busy": ""}, {"busy": ""}]
    var notes: Array = []

    func nearby(_a: int, b: int) -> bool:
        return b != 3

    func note(text: String) -> void:
        notes.append(text)


class Game extends Node3D:
    var sim := Sim.new()

    func photo_path(id: String) -> String:
        return "user://stamp-test-" + id + ".png"


class TestPanel:
    var game: Game
    var menu := Menu.new()
    var phone := false
    var regular := FontFile.new()
    var badge := Label.new()
    var scroll := ScrollContainer.new()
    var content := VBoxContainer.new()
    var sim
    var craft_menu: Menu
    var family_pages
    var page := ""

    func _init(source: Game) -> void:
        game = source
        sim = source.sim
        craft_menu = menu
        scroll.add_child(content)

    func style(color: String, pad := 10) -> StyleBoxFlat:
        var box := StyleBoxFlat.new()
        box.bg_color = Color(color)
        box.set_corner_radius_all(3)
        box.content_margin_left = pad
        box.content_margin_right = pad
        box.content_margin_top = 7
        box.content_margin_bottom = 7
        box.border_color = Color("946d4929")
        box.border_width_bottom = 1
        return box

    func show_page(name: String) -> void:
        page = name
        rebuild()

    func dress_page(_tint: String) -> void:
        pass

    func bar(parent: Node) -> HBoxContainer:
        var line := HBoxContainer.new()
        parent.add_child(line)
        return line

    func label(parent: Node, text: String, _size: int, _color: String) -> Label:
        var line := Label.new()
        line.text = text
        line.add_theme_font_override("font", regular)
        line.add_theme_font_size_override("font_size", _size)
        line.add_theme_color_override("font_color", Color(_color))
        parent.add_child(line)
        return line

    func button(parent: Node, text: String, fn: Callable, _active: bool, _size: int) -> Button:
        var b := Button.new()
        b.text = text
        b.focus_mode = Control.FOCUS_NONE
        b.add_theme_font_override("font", regular)
        b.add_theme_font_size_override("font_size", _size)
        b.add_theme_color_override("font_color", Color("f7f3e8") if _active else Color("3e2f2a"))
        b.add_theme_color_override("font_hover_color", Color("79292e"))
        b.add_theme_stylebox_override("normal", style("244941ed" if _active else "ebdcc385"))
        b.add_theme_stylebox_override("hover", style("e7cda8"))
        b.add_theme_stylebox_override("pressed", style("6b4f6b"))
        b.pressed.connect(fn)
        parent.add_child(b)
        return b

    func rebuild() -> void:
        for child: Node in content.get_children():
            content.remove_child(child)
            child.queue_free()
        menu.page(self)

    func press(text: String) -> bool:
        for b: Button in content.find_children("*", "Button", true, false):
            if b.text == text and not b.disabled:
                b.pressed.emit()
                return true
        return false

    func labels() -> Array:
        return content.find_children("*", "Label", true, false)

    func paper() -> Menu.Pad:
        var pad := content.find_child("CraftPaper", true, false) as Menu.Pad
        pad.size = Vector2(480, 320)
        return pad


var checks := 0
var errors := 0
var batch := ""
var shot_dir := ""
var mouse_count := 0
var touch_count := 0
var photos := 0
var view_fails := 0


func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        errors += 1
        printerr("FAIL ", label)


func base_record(scarf: int, face: int, hat: int, bare := false, rounds := 6) -> Dictionary:
    var rec := {"v": 1, "scarf": scarf, "face": face, "hat": 0 if bare else hat,
            "memory": -1, "rounds": rounds}
    if bare:
        rec["bare"] = true
    return rec


func set_look(sim: Sim, scarf: int, face: int, hat: int, bare := false) -> void:
    sim.done["yard_snow"] = base_record(scarf, face, hat, bare)


func stack_look(sim: Sim, scarf: int, face: int, hat: int, bare := false) -> bool:
    # 玩家真实堆完一局：两球 + 叠球 + 提交。
    var w := Wishes.new()
    w.begin(sim, false, false)
    if not (w.roll(0.9) and w.roll(0.7) and w.stack()):
        return false
    return bool(w.commit(sim, scarf, face, 0 if bare else hat, bare).ok)


func graduate(sim: Sim) -> void:
    # 通关后钱包合法，匹配心愿可推进轮次并解锁帽子。
    sim.days.tale.key = "end"
    sim.days.purse.unlocked = true
    sim.days.purse.coins = 60


func snow_mark(pos: Vector2i, look: Array, ink: int, size := 1, turn := 0) -> Dictionary:
    return {"motif": Craft.SNOW, "ink": ink, "size": size, "turn": turn,
            "points": [pos], "snow": look.duplicate()}


func look_of(mark: Dictionary) -> Array:
    return mark.snow


func look_line(look: Array) -> String:
    return Wishes.diary_line(look)


func diary_line_for(sim: Sim, key: int, look: Array, detail := "", who: Array = [0, 1, 2, 3, 4]) -> Dictionary:
    var line := {"time": 600, "kind": "玩雪", "who": who.duplicate(),
            "detail": look_line(look) if detail == "" else detail}
    if not sim.days.diary.pages.has(key):
        sim.days.diary.pages[key] = {"lines": [], "photos": [], "cover": "", "sticker": 0}
    sim.days.diary.pages[key].lines.append(line)
    return line


func motif_mark(motif: int, pos: Vector2i, ink: int, size := 1, turn := 0) -> Dictionary:
    return {"motif": motif, "ink": ink, "size": size, "turn": turn, "points": [pos]}


func design_with(marks: Array, kind := 0, paper := 0, frame := 0) -> Dictionary:
    var d := Craft.blank()
    d.kind = kind
    d.paper = paper
    d.frame = frame
    d.marks = marks
    return d


func hex_of(img: Image) -> String:
    return img.get_data().hex_encode()


func sample(img: Image, at: Vector2) -> Color:
    return img.get_pixel(clampi(int(at.x), 0, img.get_width() - 1),
            clampi(int(at.y), 0, img.get_height() - 1))


func row_extent(img: Image, y: int) -> int:
    var paper := Color(Craft.PAPERS[0])
    var lo := -1
    var hi := -1
    for x in range(12, img.get_width() - 12):
        if not img.get_pixel(x, y).is_equal_approx(paper):
            if lo < 0:
                lo = x
            hi = x
    return hi - lo + 1


## 未堆 / 取消 / 坏档时雪人章不可用，坏值不被覆盖。
func check_gate(sim: Sim) -> void:
    var book := Craft.new()
    check(Wishes.current(sim).is_empty(), "空档无雪人造型")
    check(not book.stamp_snow(sim, Vector2i(240, 160), 0) and book.draft.marks.is_empty(),
            "未堆雪人不能落雪人章")
    check(book.error.contains("雪人"), "未堆提示引导去前院")
    var w := Wishes.new()
    w.begin(sim, false, false)
    w.roll(0.9)
    w.roll(0.8)
    w.stack()
    w.cancel()
    check(Wishes.current(sim).is_empty() and not sim.done.has("yard_snow"), "取消局不留记录")
    check(not book.stamp_snow(sim, Vector2i(240, 160), 0), "取消后仍不可落章")
    var bads: Array = [
        {"junk": 1},
        {},
        {"v": 2, "scarf": 0, "face": 0, "hat": 0, "memory": -1, "rounds": 0},
        {"v": 1, "scarf": 4, "face": 0, "hat": 0, "memory": -1, "rounds": 0},
        {"v": 1, "scarf": -1, "face": 0, "hat": 0, "memory": -1, "rounds": 0},
        {"v": 1, "scarf": "0", "face": 0, "hat": 0, "memory": -1, "rounds": 0},
        {"v": 1, "scarf": 0, "face": 3, "hat": 0, "memory": -1, "rounds": 0},
        {"v": 1, "scarf": 0, "face": 0, "hat": 4, "memory": -1, "rounds": 6},
        {"v": 1, "scarf": 0, "face": 0, "hat": 2, "memory": -1, "rounds": 0},
        {"v": 1, "scarf": 0, "face": 0, "hat": 3, "memory": -1, "rounds": 4},
        {"v": 1, "scarf": 0, "face": 0, "hat": 1, "memory": 4, "rounds": 0},
        {"v": 1, "scarf": 0, "face": 0, "hat": 1, "memory": -2, "rounds": 0},
        {"v": 1, "scarf": 0, "face": 0, "hat": 1, "memory": -1, "rounds": -1},
        {"v": 1, "scarf": 0, "face": 0, "hat": 1, "memory": -1, "rounds": "6"},
        {"v": 1, "scarf": 0, "face": 0, "hat": 2, "memory": -1, "rounds": 6, "bare": true},
        {"v": 1, "scarf": 0, "face": 0, "hat": 1, "memory": -1, "rounds": 6, "bare": "yes"},
        {"v": 1, "scarf": 0, "face": 0, "hat": 0, "memory": -1, "rounds": 6, "keepsake": [0, 1]},
        {"v": 1, "scarf": 0, "face": 0, "hat": 0, "memory": 0, "rounds": 6, "keepsake": ["a", 1]},
        {"v": 1, "scarf": 0, "face": 0, "hat": 0, "memory": 0, "rounds": 6, "keepsake": [0, 4]},
    ]
    for bad: Dictionary in bads:
        sim.done["yard_snow"] = bad.duplicate()
        check(Wishes.current(sim).is_empty(), "坏档不可用 " + str(bad.keys()))
        check(not book.stamp_snow(sim, Vector2i(200, 150), 2), "坏档不能落章 " + str(bad.keys()))
        check(sim.done["yard_snow"].hash() == bad.hash(), "坏档值未被覆盖 " + str(bad.keys()))
    sim.done["yard_snow"] = 5
    check(Wishes.current(sim).is_empty() and not book.stamp_snow(sim, Vector2i(200, 150), 2),
            "非字典记录不可用")
    sim.done.erase("yard_snow")


## 真实堆完 + 解锁 + 4 色 3 脸 5 帽 + 同纸双造型 + 换墨只换边 + 转动/尺寸/移动/贴边/撤销重做。
func check_stamp_play(sim: Sim) -> void:
    var book := Craft.new()
    graduate(sim)
    for expect_rounds in 5:
        var target: Dictionary = Wishes.wish(sim)
        check(int(target.who) == expect_rounds % 5, "心愿轮值 %d" % expect_rounds)
        check(stack_look(sim, maxi(0, int(target.scarf)), maxi(0, int(target.face)),
                maxi(0, int(target.hat))), "真实堆完第 %d 局" % (expect_rounds + 1))
        check(int(Wishes.rounds(sim)) == expect_rounds + 1, "匹配后轮次推进 %d" % (expect_rounds + 1))
    check(Wishes.hats(sim) == 4 and Wishes.BUCKET_HAT == 3, "五轮后四顶帽子可选")
    check(int(sim.days.purse.coins) > 60, "匹配重堆发币")
    # 同一张纸两枚不同造型：换装后再盖，各自留样。
    check(stack_look(sim, 1, 1, 1), "换装红围巾眯眼鹿角")
    var look_a: Array = Wishes.current(sim)
    check(look_a == [1, 1, 1], "取样 A")
    check(book.stamp_snow(sim, Vector2i(150, 120), 1), "落第一枚雪人章")
    check(stack_look(sim, 3, 2, 3), "换装紫围巾笑脸小桶")
    var look_b: Array = Wishes.current(sim)
    check(look_b == [3, 2, 3] and int(Wishes.rounds(sim)) == 5, "取样 B 不再推进轮次")
    check(book.stamp_snow(sim, Vector2i(330, 190), 4), "落第二枚雪人章")
    var marks: Array = book.draft.marks
    check(marks.size() == 2, "同纸两枚落账")
    check(look_of(marks[0]) == look_a and look_of(marks[1]) == look_b, "两枚各自记住当天造型")
    check(marks[0].snow != marks[1].snow, "两枚造型不同")
    check(marks[0].ink == 1 and marks[1].ink == 4, "两枚墨色各自独立")
    var dual_data := hex_of(Art.render(book.draft, null))
    check(stack_look(sim, 0, 0, 0), "前院再换装第三种造型")
    check(look_of(book.draft.marks[0]) == look_a and look_of(book.draft.marks[1]) == look_b,
            "换装不改已落的两枚章")
    check(hex_of(Art.render(book.draft, null)) == dual_data, "换装不改成品画面")
    check(book.finish(sim) >= 0, "双章明信片完成")
    var work_id := book.entries.size() - 1
    check(hex_of(Art.render(book.entry(work_id).design, null)) == dual_data, "成品画面与落笔一致")
    # 4 色 3 脸 5 帽矩阵。
    var looks: Array = []
    for scarf in 4:
        for face in 3:
            looks.append([scarf, face, 1])
    for hat in [-1, 0, 1, 2, 3]:
        looks.append([1, 0, hat])
    var seen := {}
    for look: Array in looks:
        set_look(sim, look[0], look[1], look[2], look[2] < 0)
        check(Wishes.current(sim) == look, "造型在册 %s" % str(look))
        check(book.stamp_snow(sim, Vector2i(240, 160), 0), "落章 %s" % str(look))
        var single := design_with([snow_mark(Vector2i(240, 160), look, 0)])
        var restored := Craft.new()
        check(restored.restore(book.save()), "含章存读 %s" % str(look))
        check(restored.draft.marks.back().snow == look, "章上造型读回 %s" % str(look))
        seen[hex_of(Art.render(single))] = true
        book.remove_mark(book.draft.marks.size() - 1)
    check(seen.size() == 16, "16 种造型画面互不相同（色脸帽并集）")
    set_look(sim, 2, 1, 1)
    # 换墨色只换边：身体像素恒定，描边随墨色。
    var body := Vector2(240, 160) + BODY_AT * Art.STAMP_RADIUS[1]
    var edge := Vector2(240, 160) + EDGE_AT * Art.STAMP_RADIUS[1]
    var bodies := {}
    var edges := {}
    for ink in [0, 1, 5]:
        var img := Art.render(design_with([snow_mark(Vector2i(240, 160), [1, 0, 1], ink)]))
        bodies[sample(img, body).to_html()] = true
        edges[sample(img, edge).to_html()] = true
        check(sample(img, body).is_equal_approx(Color("fffdf7")), "雪人身体不受墨色影响 ink=%d" % ink)
        if ink == 5:
            check(sample(img, edge).is_equal_approx(Color("9bbcc9")), "雪白墨走固定描边")
        else:
            check(sample(img, edge).is_equal_approx(Color(Craft.INKS[ink])), "描边随墨色 ink=%d" % ink)
    check(bodies.size() == 1 and edges.size() == 3, "三墨色同体不同边")
    # 转动 45°。
    var turns := {}
    for turn in 4:
        turns[hex_of(Art.render(design_with([snow_mark(Vector2i(240, 160), [1, 0, 1], 0, 1, turn)])))] = true
    check(turns.size() == 4, "四个朝向画面互不相同")
    check(hex_of(Art.render(design_with([snow_mark(Vector2i(240, 160), [1, 0, 1], 0, 1, 0)])))
            == turns.keys()[0], "同参数绘制稳定")
    # 尺寸三档。
    var extents: Array = []
    for size in 3:
        extents.append(row_extent(Art.render(design_with([snow_mark(Vector2i(240, 160), [1, 0, 1], 0, size)])), 160))
    check(extents[0] < extents[1] and extents[1] < extents[2], "尺寸逐级增大 %s" % str(extents))
    # 移动。
    var moved := Craft.new()
    check(moved.stamp_snow(sim, Vector2i(120, 120), 0), "移动前落章")
    var before := Art.render(moved.draft)
    check(moved.edit_mark(0, "position", Vector2i(300, 220)), "移动落账")
    check(moved.draft.marks[0].points[0] == Vector2i(300, 220), "移动改落点")
    var after := Art.render(moved.draft)
    check(hex_of(after) != hex_of(before), "移动改画面")
    var new_center := Vector2(300, 220) + BODY_AT * Art.STAMP_RADIUS[1]
    var old_center := Vector2(120, 120) + BODY_AT * Art.STAMP_RADIUS[1]
    check(sample(before, new_center).is_equal_approx(Color(Craft.PAPERS[0]))
            and sample(after, new_center).is_equal_approx(Color("fffdf7")), "新位置出现雪人")
    check(sample(before, old_center).is_equal_approx(Color("fffdf7"))
            and sample(after, old_center).is_equal_approx(Color(Craft.PAPERS[0])), "原位置还原纸色")
    # 贴边。
    var pre_corners: Dictionary = book.save()
    check(book.stamp_snow(sim, Vector2i(1, 1), 0), "左上角贴边落章")
    check(book.draft.marks.back().points[0] == Vector2i(1, 1), "贴边坐标在纸上")
    var after_first: Dictionary = book.save()
    check(book.stamp_snow(sim, Vector2i(478, 318), 2), "右下角贴边落章")
    check(hex_of(Art.render(book.draft, null)) != "", "贴边绘制不炸")
    # 撤销重做。
    var stamp_count: int = book.draft.marks.size()
    var before_undo: Dictionary = book.save()
    check(book.undo() and book.draft.marks.size() == stamp_count - 1
            and book.save() == after_first, "撤回第二枚贴边章")
    check(book.undo() and book.save() == pre_corners, "再撤回到落章前存样")
    check(book.redo() and book.save() == after_first, "重做恢复第一枚")
    check(book.redo() and book.draft.marks.size() == stamp_count
            and book.save() == before_undo, "重做恢复贴边章存样")
    check(book.can_undo() and not book.can_redo(), "重做到底")
    # 编辑接口的范围拒绝不污染草稿。
    var keep: Dictionary = book.save()
    check(not book.edit_mark(0, "turn", 8), "转向 8 被拒")
    check(not book.edit_mark(0, "size", 3), "尺寸档 3 被拒")
    check(not book.edit_mark(book.draft.marks.size(), "ink", 0), "越界笔被拒")
    check(book.save() == keep, "拒绝编辑不改草稿")
    # 48 笔上限。
    var crowded := Craft.new()
    var ok_stamps := 0
    for i in Craft.MAX_MARKS + 1:
        if crowded.stamp_snow(sim, Vector2i(20 + i * 9, 40 + (i % 6) * 40), i % 6):
            ok_stamps += 1
    check(ok_stamps == Craft.MAX_MARKS, "纸面收满 %d 枚" % Craft.MAX_MARKS)
    check(crowded.error.contains("画满"), "超员提示")
    check(crowded.finish(sim) >= 0, "满纸仍可成册")


## 陈列 / 赠送 / 寄售 / 售出流水，以及坏 snow 档原子拒绝保留旧账。
func check_lifecycle(sim: Sim) -> void:
    set_look(sim, 2, 2, 2)
    var book := Craft.new()
    book.set_option("title", "院子 trio")
    check(book.stamp_snow(sim, Vector2i(140, 130), 0), "陈列用章 A")
    set_look(sim, 0, 1, -1, true)
    check(book.stamp_snow(sim, Vector2i(300, 200), 3), "陈列用章 B 不戴帽")
    var id := book.finish(sim)
    check(id == 0 and book.entry(0).design.marks.size() == 2, "雪人双章成品")
    check(book.entry(0).design.marks[1].snow == [0, 1, -1], "不戴帽记 -1")
    check(book.display(sim, 0, 0) and book.displayed(0) == 0, "展架第 1 格")
    check(not book.display(sim, 0, 1) and book.take_back(sim, 0), "陈列中不可再挂，收回")
    check(book.gift(sim, 0, 1) and book.entry(0).owner == 1, "送给醒着的伙伴")
    check(not book.consign(sim, 0), "送出后原人不能寄售")
    sim.selected = 1
    check(book.consign(sim, 0) and book.market_items().size() == 1, "Bobo 寄售")
    check(book.sell(0, 1) and book.entry(0).state == Craft.SOLD and book.entry(0).owner == -1,
            "售出流水")
    var good: Dictionary = book.save()
    var reread := Craft.new()
    check(reread.restore(bytes_to_var(var_to_bytes(good))) and reread.save() == good, "售出档往返")
    var corrupts: Array = []
    var variants: Array = [
        [[4, 0, 1], "色越界"], [[0, 3, 1], "脸越界"], [[1, 2, 4], "帽越界"],
        [[1, 2, -2], "帽下越界"], [[1, 2, "1"], "帽类型"], [[1, 2], "造型缺位"],
        [[1, 2, 1, 0], "造型多位"], ["wreck", "非数组"],
    ]
    for v: Array in variants:
        var bad: Dictionary = good.duplicate(true)
        bad.entries[0].design.marks[0].snow = v[0]
        corrupts.append([bad, v[1]])
    var extra: Dictionary = good.duplicate(true)
    extra.entries[0].design.marks[0]["junk"] = 0
    corrupts.append([extra, "多余字段"])
    var lost_snow: Dictionary = good.duplicate(true)
    lost_snow.entries[0].design.marks[0].erase("snow")
    corrupts.append([lost_snow, "缺 snow 字段"])
    var swapped: Dictionary = good.duplicate(true)
    swapped.entries[0].design.marks[0].motif = 0
    corrupts.append([swapped, "普通章多 snow"])
    var two_points: Dictionary = good.duplicate(true)
    two_points.entries[0].design.marks[0].points = [Vector2i(1, 1), Vector2i(2, 2)]
    corrupts.append([two_points, "双落点"])
    var empty_points: Dictionary = good.duplicate(true)
    empty_points.entries[0].design.marks[0].points = []
    corrupts.append([empty_points, "空落点"])
    var float_hat: Dictionary = good.duplicate(true)
    float_hat.entries[0].design.marks[0].snow[2] = 1.5
    corrupts.append([float_hat, "浮点帽"])
    var draft_bad: Dictionary = good.duplicate(true)
    draft_bad.draft.marks.append(snow_mark(Vector2i(10, 10), [9, 0, 0], 0))
    corrupts.append([draft_bad, "草稿坏章"])
    var index := 0
    for item: Array in corrupts:
        index += 1
        check(not book.restore(item[0]), "坏档拒绝 #%d %s" % [index, item[1]])
        check(book.save() == good, "拒绝后旧账原样 #%d" % index)
    var edge_ok := Craft.new()
    var border := good.duplicate(true)
    border.draft = Craft.blank()
    border.draft.marks = [snow_mark(Vector2i(479, 319), [3, 2, Wishes.BUCKET_HAT], 5)]
    check(edge_ok.restore(border) and edge_ok.draft.marks[0].snow == [3, 2, 3], "边界造型读回")


## 菜单层：工具可见性、纸面交互、调笔迹与双档切换。
func check_panel() -> void:
    var game := Game.new()
    var rooms := Node3D.new()
    rooms.name = "Rooms"
    game.add_child(rooms)
    var upper := Node3D.new()
    upper.name = "Upper"
    rooms.add_child(upper)
    var art := Art.new()
    art.install(game)
    art.install(game)
    check(upper.get_child_count() == 1 and art.cards.size() == 3, "展架只安装一次")
    var ui := TestPanel.new(game)
    var book: Craft = game.sim.days.craft
    ui.show_page("手工台")
    check(ui.page == "手工台" and ui.menu._tab == 0 and ui.menu._selected == -1,
            "真实 show_page 进入手工台")
    check(not ui.press("雪人"), "未堆时无雪人章按钮")
    var tool_words: Array = ["画笔"]
    for m: String in Craft.MOTIFS:
        tool_words.append(m)
    var icons: Array = ui.content.find_children("*", "Button", true, false).filter(
            func(b: Button): return b.text in tool_words)
    check(icons.size() == 7, "原图章六枚不变 %d" % icons.size())
    for b: Button in icons:
        if b.get_child_count() == 0 or b.get_child(0).get("tool") == null:
            check(false, "工具行矢量图标 %s" % b.text)
            continue
        var symbol = b.get_child(0)
        check(symbol.tool == tool_words.find(b.text) - 1 and symbol.swatch == "",
                "工具行矢量图标 %s" % b.text)
    ui.menu._tool = Craft.SNOW
    ui.rebuild()
    check(ui.menu._tool == -1, "未堆时选中态被复位")
    graduate(game.sim)
    check(stack_look(game.sim, 1, 1, 1), "面板用局真实堆完")
    ui.rebuild()
    icons = ui.content.find_children("*", "Button", true, false).filter(
            func(b: Button): return b.text in (tool_words + ["雪人"]))
    check(icons.size() == 8, "雪人入列后八枚图标")
    var snow_symbol = null
    for b: Button in icons:
        if b.text == "雪人" and b.get_child_count() > 0:
            snow_symbol = b.get_child(0)
    check(snow_symbol != null and snow_symbol.snow == Wishes.current(game.sim),
            "章盒图标取样当前造型")
    check(ui.press("雪人"), "堆完可选雪人章")
    check(ui.menu._tool == Craft.SNOW, "选中雪人工具")
    var paper := ui.paper()
    check(paper.pen == false and paper.motif == Craft.SNOW
            and paper.snow == Wishes.current(game.sim), "纸面预览带当前造型")
    check(not ui.press("上一笔"), "未进调笔迹时无上一笔")
    paper._down(Vector2(150, 120))
    paper._drag(Vector2(330, 210))
    check(paper.points.size() == 1 and paper.points[0] == Vector2i(330, 210), "按住拖动图章跟随")
    paper._up(Vector2(330, 210))
    check(book.draft.marks.size() == 1 and book.draft.marks[0].motif == Craft.SNOW
            and book.draft.marks[0].points[0] == Vector2i(330, 210), "纸内松手落雪人章")
    check(ui.press("红莓"), "换红莓墨")
    paper = ui.paper()
    paper._down(Vector2(80, 80))
    paper._up(Vector2(80, 80))
    check(book.draft.marks[0].ink == 0 and book.draft.marks[1].ink == 1, "换墨不改旧章")
    check(ui.press("转 45°"), "转 45° 按钮")
    paper = ui.paper()
    paper._down(Vector2(200, 240))
    paper._up(Vector2(200, 240))
    check(book.draft.marks[1].turn == 0 and book.draft.marks[2].turn == 1, "旋转只进新章")
    var count: int = book.draft.marks.size()
    paper = ui.paper()
    paper._down(Vector2(120, 200))
    paper._drag(Vector2(560, 400))
    paper._up(Vector2(560, 400))
    check(book.draft.marks.size() == count, "拖出纸面取消")
    paper = ui.paper()
    paper._down(Vector2(120, 200))
    paper._drag(Vector2(560, 400))
    paper._drag(Vector2(420, 260))
    paper._up(Vector2(420, 260))
    check(book.draft.marks.size() == count + 1
            and book.draft.marks.back().points[0] == Vector2i(420, 260), "拖出又拖回按落点放章")
    paper = ui.paper()
    paper._down(Vector2(1, 1))
    paper._up(Vector2(1, 1))
    check(book.draft.marks.back().points[0].x <= 2 and book.draft.marks.back().points[0].y <= 2,
            "贴边点章钳到纸内")
    check(ui.press("调笔迹"), "进调笔迹")
    paper = ui.paper()
    check(paper.mouse_filter == Control.MOUSE_FILTER_IGNORE and not paper.editing.is_empty()
            and paper.editing.has("snow"), "调笔迹载入末枚雪人章")
    check(hint_has(ui, "雪人"), "提示标注雪人笔")
    var edited: Dictionary = paper.editing
    check(ui.press("上一笔"), "上一枚")
    paper = ui.paper()
    check(paper.editing.has("snow") and paper.editing != edited, "切到另一枚雪人章")
    check(ui.press("转 45°"), "编辑态转 45°")
    paper = ui.paper()
    check(paper.editing.turn == (int(edited.turn) + 1) % 8, "编辑只转当前章")
    check(book.draft.marks[4].turn == int(edited.turn), "未选中章不被旋转")
    check(ui.press("雪白"), "编辑态换雪白")
    paper = ui.paper()
    check(paper.editing.ink == 5, "编辑只染当前章")
    check(book.draft.marks[4].ink == int(edited.ink), "未选中章不被染色")
    check(ui.press("移动"), "进入移动")
    paper = ui.paper()
    check(paper.mouse_filter == Control.MOUSE_FILTER_STOP and paper.pen == false, "移动态收拖放")
    paper._down(Vector2(60, 60))
    paper._drag(Vector2(110, 90))
    paper._up(Vector2(110, 90))
    paper = ui.paper()
    check(paper.editing.points[0] == Vector2i(110, 90), "松手放到新位置")
    check(ui.press("调好了"), "退出调笔迹")
    ui.paper()
    check(ui.press("调笔迹") and ui.press("删除"), "删除当前章")
    check(ui.press("撤回"), "删除被撤回")
    check(book.draft.marks.size() == count + 2, "撤回恢复笔数")
    check(ui.press("预览"), "进预览")
    var title: LineEdit = ui.content.find_children("*", "LineEdit", true, false).front()
    title.text_changed.emit("院里的伙伴")
    check(book.save().draft.title == "院里的伙伴", "标题随输入进草稿")
    check(ui.press("完成作品"), "雪人双章成品完成")
    check(ui.menu._tab == 2 and ui.menu._selected == 0, "成品后进入作品册")
    var shelf_press: Callable = ui.menu._transfer_press(Craft.SHELF)
    ui.page = ""
    shelf_press.call()
    check(book.entry(0).state == Craft.HOME, "页面不符不转移")
    ui.page = "手工台"
    ui.menu._transfer(Craft.new(), 0, 0, Craft.SHELF, 0)
    check(book.entry(0).state == Craft.HOME, "来源不符不转移")
    ui.menu._transfer(book, book.revision + 1, 0, Craft.SHELF, 0)
    check(book.entry(0).state == Craft.HOME, "版本不符不转移")
    check(ui.press("第 1 格"), "挂上展架")
    art.update(game)
    check(art.cards[0].visible and art.cards[0].material_override.albedo_texture != null, "展架实物")
    check(not hint_has(ui, "送给 Bobo"), "尚未赠送不写送出流水")
    check(ui.press("从展架收回") and ui.press("送给 Bobo"), "收回并赠送入口")
    check(hint_has(ui, "送给 Bobo"), "流水出现送给 Bobo")
    check(book.entry(0).owner == 1, "归属转移")
    var book_a := book.save()
    var game2 := Game.new()
    game2.sim.done["yard_snow"] = base_record(3, 0, 0)
    var ui2 := TestPanel.new(game2)
    ui.menu._selected = 0
    ui.menu._tool = Craft.SNOW
    ui.menu._mark = 0
    ui.menu.page(ui2)
    check(ui.menu._selected == -1 and ui.menu._tool == -1 and ui.menu._mark == -1,
            "换书重置菜单状态")
    ui.menu.page(ui)
    check(book.save() == book_a, "切档不写旧书")
    game.sim.done.erase("yard_snow")
    ui.menu._tool = Craft.SNOW
    ui.rebuild()
    check(ui.menu._tool == -1 and not ui.press("雪人"), "记录消失后工具退场")
    check(stack_look(game.sim, 2, 0, 1), "触屏段再堆一局")
    ui.rebuild()
    ui.press("雪人")
    var pad := ui.paper()
    var touch_down := InputEventScreenTouch.new()
    touch_down.index = 3
    touch_down.pressed = true
    touch_down.position = Vector2(240, 160)
    pad._gui_input(touch_down)
    var drag := InputEventScreenDrag.new()
    drag.index = 3
    drag.position = Vector2(300, 200)
    pad._gui_input(drag)
    check(pad.hover == Vector2(300, 200) and pad.points[0] == Vector2i(300, 200),
            "触屏按住拖动跟随")
    var touch_up := InputEventScreenTouch.new()
    touch_up.index = 3
    touch_up.pressed = false
    touch_up.position = Vector2(300, 200)
    pad._gui_input(touch_up)
    check(book.draft.marks.back().points[0] == Vector2i(300, 200), "触屏松手落章")
    ui.phone = true
    ui.rebuild()
    check(ui.press("雪人"), "窄屏也有雪人章")
    ui2.scroll.free()
    ui2.badge.free()
    ui.scroll.free()
    ui.badge.free()
    game.free()
    game2.free()


func hint_has(ui: TestPanel, word: String) -> bool:
    for l: Label in ui.labels():
        if l.text.contains(word):
            return true
    return false


## 日记「玩雪」原文与 snowman 解析门控（无 UI）。
func check_diary_entry(sim: Sim) -> void:
    var day := Diary.day(sim)
    set_look(sim, 1, 1, 1)
    var line1 := diary_line_for(sim, day, [1, 1, 1])
    check(sim.days.diary.snowman(sim, day, line1) == [1, 1, 1], "日记原文取回当日造型")
    set_look(sim, 2, 2, 2)
    check(sim.days.diary.snowman(sim, day, line1) == [1, 1, 1], "换装不改旧页造型")
    var line2 := diary_line_for(sim, day, [3, 2, 3])
    check(sim.days.diary.snowman(sim, day, line2) == [3, 2, 3], "同日两枚不同造型")
    # 帽子门控随轮次开放：0..1 轮两顶，2..4 轮三顶，5 轮起四顶。
    var bare := diary_line_for(sim, day, [2, 2, -1])
    var hat2 := diary_line_for(sim, day, [0, 0, 2])
    var hat3 := diary_line_for(sim, day, [3, 1, 3])
    sim.done["yard_snow"] = base_record(1, 0, 0, false, 0)
    check(sim.days.diary.snowman(sim, day, hat2).is_empty(), "两轮前拒小鹿角")
    check(sim.days.diary.snowman(sim, day, hat3).is_empty(), "五轮前拒小黄桶")
    check(sim.days.diary.snowman(sim, day, bare) == [2, 2, -1], "不戴帽子恒可用")
    sim.done["yard_snow"] = base_record(1, 0, 0, false, 2)
    check(sim.days.diary.snowman(sim, day, hat2) == [0, 0, 2], "两轮后小鹿角可用")
    check(sim.days.diary.snowman(sim, day, hat3).is_empty(), "两轮小黄桶仍拒")
    sim.done["yard_snow"] = base_record(1, 0, 0, false, 5)
    check(sim.days.diary.snowman(sim, day, hat3) == [3, 1, 3], "五轮后小黄桶可用")
    # 记录完整性：缺员、原文改动、页外幽灵行都不认。
    var less := diary_line_for(sim, day, [1, 1, 1], "", [0, 1, 2, 3])
    check(sim.days.diary.snowman(sim, day, less).is_empty(), "缺一人不认")
    var edited := diary_line_for(sim, day, [1, 1, 1], look_line([1, 1, 1]) + "！")
    check(sim.days.diary.snowman(sim, day, edited).is_empty(), "原文改动不认")
    var ghost: Dictionary = line1.duplicate(true)
    ghost.time = 901
    check(sim.days.diary.snowman(sim, day, ghost).is_empty(), "页外幽灵行不认")
    check(sim.days.diary.snowman(sim, day, line1) == [1, 1, 1], "原文行仍可用")
    # 跨年：昨天可取，未来不认；日期类型错在 stamp_look 处拒绝。
    var past := diary_line_for(sim, 20261231, [1, 1, 1])
    var future := diary_line_for(sim, 20270103, [1, 1, 1])
    sim.year = 2027
    sim.month = 1
    sim.date = 2
    check(sim.days.diary.snowman(sim, 20261231, past) == [1, 1, 1], "跨年旧页仍可用")
    check(sim.days.diary.snowman(sim, 20270103, future).is_empty(), "未来页不认")
    var bad_source := {"date": "20261226", "line": past}
    check(Craft.stamp_look(sim, bad_source).is_empty(), "日期类型错不认")
    var bad_book := Craft.new()
    check(not bad_book.stamp_snow(sim, Vector2i(50, 50), 0, 1, 0, bad_source), "坏来源不落章")
    check(bad_book.error == "找不到那天的雪人了。这一笔没有盖下。", "坏来源文案不变")
    var saved: Dictionary = sim.days.diary.save()
    var diary2 := Diary.new()
    check(diary2.restore(bytes_to_var(var_to_bytes(saved))), "日记档字节往返")
    check(diary2.snowman(sim, 20261231, past) == [1, 1, 1], "读档后旧页仍可用")
    # 成品档里 mark.snow 原样读回。
    var book := Craft.new()
    check(book.stamp_snow(sim, Vector2i(120, 130), 2), "跨年当下造型可落章")
    var past_source := {"date": 20261231, "line": past}
    check(book.stamp_snow(sim, Vector2i(300, 180), 4, 1, 0, past_source), "传 20261231 源落旧造型")
    check(book.draft.marks[0].snow == [1, 0, 0] and book.draft.marks[1].snow == [1, 1, 1],
            "同纸并存两种造型")
    check(book.finish(sim) == 0, "成品编号")
    var reread := Craft.new()
    check(reread.restore(bytes_to_var(var_to_bytes(book.save()))), "成品档字节往返")
    check(reread.entry(0).design.marks[0].snow == [1, 0, 0]
            and reread.entry(0).design.marks[1].snow == [1, 1, 1], "跨年读回两种造型")
    sim.year = 2026
    sim.month = 12
    sim.date = 26


## 日记入口按钮、from_entry 守卫、草稿保留与复点雪人（无头面板）。
func check_diary_menu() -> void:
    var game := Game.new()
    game.sim.done["yard_snow"] = base_record(1, 0, 1)
    graduate(game.sim)
    var key := Diary.day(game.sim)
    var line1 := diary_line_for(game.sim, key, [1, 1, 1])
    var plain := diary_line_for(game.sim, key, [3, 2, 3], "随手堆的雪，没记完整样子。")
    var ui := TestPanel.new(game)
    var pages := Pages.new()
    ui.family_pages = pages
    pages.key = key
    var menu: Menu = ui.craft_menu
    menu.from_entry(ui, key, line1)
    check(menu._snow_from.is_empty(), "非日记页不进入")
    ui.page = "家庭日记"
    pages.key = key + 1
    menu.from_entry(ui, key, line1)
    check(menu._snow_from.is_empty(), "页码不符不进入")
    pages.key = key
    var ghost: Dictionary = line1.duplicate(true)
    ghost.time = 901
    menu.from_entry(ui, key, ghost)
    check(menu._snow_from.is_empty(), "幽灵行不进入")
    game.sim.days.tale.active_lock = true
    menu.from_entry(ui, key, line1)
    check(menu._snow_from.is_empty(), "主线中不进入")
    game.sim.days.tale.active_lock = false
    game.sim.days.purse.unlocked = false
    menu.from_entry(ui, key, line1)
    check(menu._snow_from.is_empty(), "未通关不进入")
    game.sim.days.purse.unlocked = true
    menu.from_entry(ui, key, plain)
    check(menu._snow_from.is_empty(), "解析不出造型不进入")
    # 真实入口行：印章与按钮。
    pages._entry(ui, line1)
    var rows: Array = ui.content.find_children("*", "Button", true, false).filter(
            func(b: Button): return b.text == "玩雪 · 盖章")
    check(rows.size() == 1, "日记行有盖章入口")
    var seal: Dictionary = {}
    if rows.size() == 1:
        for child in rows[0].get_children():
            var mark: Variant = child.get("mark")
            if mark is Dictionary and not (mark as Dictionary).is_empty():
                seal = mark
    check(seal.get("snow", []) == [1, 1, 1], "印章记录旧造型")
    check(rows[0].tooltip_text == "把这天的雪人带去手工台", "入口提示原文")
    # 草稿与标题保留。
    var book: Craft = game.sim.days.craft
    book.set_option("title", "旧草稿标题")
    check(book.stroke([Vector2i(60, 80), Vector2i(90, 96)], 0, 1), "草稿起笔")
    check(ui.press("玩雪 · 盖章"), "真实入口进入手工台")
    check(menu._snow_from.get("date", 0) == key and menu._tool == Craft.SNOW
            and menu._tab == 0, "入口状态就绪")
    check(ui.page == "手工台", "入口换页")
    var words := ""
    for l: Label in ui.labels():
        words += l.text
    check(words.contains(Diary.calendar(key)) and words.contains("的雪人。再点「雪人」换回前院。"),
            "提示带日历原文")
    check(book.draft.title == "旧草稿标题" and book.draft.marks.size() == 1, "草稿与标题保留")
    var pad := ui.paper()
    pad._down(Vector2(200, 140))
    pad._up(Vector2(200, 140))
    check(book.draft.marks.back().snow == [1, 1, 1], "纸面落旧造型")
    check(ui.press("雪人"), "复点雪人换回前院")
    check(menu._snow_from.is_empty() and menu._tool == Craft.SNOW, "来源清空工具仍在")
    pad = ui.paper()
    check(pad.snow == [1, 0, 1], "预览改当前造型")
    pad._down(Vector2(300, 180))
    pad._up(Vector2(300, 180))
    check(book.draft.marks.back().snow == [1, 0, 1], "再落为当前造型")
    # page() 自愈：来源失效时清空工具。
    menu._snow_from = {"date": 20000101, "line": {}}
    menu.page(ui)
    check(menu._snow_from.is_empty() and menu._tool == -1, "失效来源被复位")
    var id := book.finish(game.sim)
    check(id == 0, "成品入册")
    var reread := Craft.new()
    check(reread.restore(bytes_to_var(var_to_bytes(book.save())))
            and reread.entry(0).design.marks[2].snow == [1, 0, 1], "成品档往返保 snow")
    ui.scroll.free()
    ui.badge.free()
    game.free()


## 无头保存 Art.render() 成品图供审图。
func check_shots() -> void:
    var dir := ProjectSettings.globalize_path("res://builds/verify/glm-yard-stamp/shots")
    check(DirAccess.make_dir_recursive_absolute(dir) == OK, "审图目录")
    var saved := 0
    var showcase: Array = [
        snow_mark(Vector2i(150, 120), [1, 1, 1], 1, 1, 0),
        snow_mark(Vector2i(330, 190), [3, 2, 3], 4, 2, 0),
        motif_mark(2, Vector2i(250, 60), 2),
        motif_mark(0, Vector2i(70, 260), 3),
    ]
    var img := Art.render(design_with(showcase), null)
    var colors := {}
    for y in range(0, img.get_height(), 8):
        for x in range(0, img.get_width(), 8):
            colors[sample(img, Vector2(x, y)).to_html()] = true
    check(colors.size() > 10, "成品多色 %d" % colors.size())
    saved += 1 if img.save_png(dir + "/stamp_showcase.png") == OK else 0
    var looks: Array = [[0, 0, 1], [1, 1, 2], [2, 2, 3], [3, 0, -1]]
    for look: Array in looks:
        var single := design_with([snow_mark(Vector2i(240, 160), look, 0)])
        var name := "stamp_look_s%d_f%d_h%s.png" % [look[0], look[1], str(look[2])]
        saved += 1 if Art.render(single).save_png(dir + "/" + name) == OK else 0
    for ink in [0, 1, 5]:
        var edge := design_with([snow_mark(Vector2i(240, 160), [2, 1, 0], ink)])
        saved += 1 if Art.render(edge).save_png(dir + "/stamp_edge_ink%d.png" % ink) == OK else 0
    check(saved == 8, "审图落盘 8 张 实际 %d" % saved)
    for file in ["stamp_showcase.png", "stamp_look_s0_f0_h1.png", "stamp_look_s3_f0_h-1.png",
            "stamp_edge_ink0.png", "stamp_edge_ink5.png"]:
        check(FileAccess.file_exists(dir + "/" + file), "审图在册 " + file)


## 隔离桌面替身宿主：真实 family_pages 行 + 手工台整页，仅 --batch 批次使用。
class GpuPanel extends Control:
    var game: Game
    var sim
    var craft_menu := Menu.new()
    var family_pages
    var phone := false
    var regular := FontFile.new()
    var bold := FontFile.new()
    var badge := Label.new()
    var scroll := ScrollContainer.new()
    var content := VBoxContainer.new()
    var page := ""
    var diary_rows: Array = []

    func _init(source: Game) -> void:
        game = source
        sim = source.sim
        scroll.add_child(content)

    func dress_page(_tint: String) -> void:
        pass

    func style(color: String, pad := 10) -> StyleBoxFlat:
        var box := StyleBoxFlat.new()
        box.bg_color = Color(color)
        box.set_corner_radius_all(3)
        box.content_margin_left = pad
        box.content_margin_right = pad
        box.content_margin_top = 7
        box.content_margin_bottom = 7
        box.border_color = Color("946d4929")
        box.border_width_bottom = 1
        return box

    func bar(parent: Node) -> HBoxContainer:
        var line := HBoxContainer.new()
        parent.add_child(line)
        return line

    func label(parent: Node, text: String, _size: int, _color: String) -> Label:
        var line := Label.new()
        line.text = text
        line.add_theme_font_override("font", regular)
        line.add_theme_font_size_override("font_size", _size)
        line.add_theme_color_override("font_color", Color(_color))
        parent.add_child(line)
        return line

    func button(parent: Node, text: String, fn: Callable, _active: bool, _size: int) -> Button:
        var b := Button.new()
        b.text = text
        b.focus_mode = Control.FOCUS_NONE
        b.add_theme_font_override("font", regular)
        b.add_theme_font_size_override("font_size", _size)
        b.add_theme_color_override("font_color", Color("f7f3e8") if _active else Color("3e2f2a"))
        b.add_theme_color_override("font_hover_color", Color("79292e"))
        b.add_theme_stylebox_override("normal", style("244941ed" if _active else "ebdcc385"))
        b.add_theme_stylebox_override("hover", style("e7cda8"))
        b.add_theme_stylebox_override("pressed", style("6b4f6b"))
        b.pressed.connect(fn)
        parent.add_child(b)
        return b

    func show_page(name: String) -> void:
        page = name
        rebuild()

    func rebuild() -> void:
        for child: Node in content.get_children():
            content.remove_child(child)
            child.queue_free()
        if page == "手工台":
            craft_menu.page(self)
        elif page == "家庭日记":
            for line: Dictionary in diary_rows:
                family_pages._entry(self, line)

    func press(text: String) -> bool:
        for b: Button in content.find_children("*", "Button", true, false):
            if b.text == text and not b.disabled:
                b.pressed.emit()
                return true
        return false

    func labels() -> Array:
        return content.find_children("*", "Label", true, false)

    func paper() -> Menu.Pad:
        var pad := content.find_child("CraftPaper", true, false) as Menu.Pad
        pad.size = Vector2(480, 320)
        return pad


var view_batch := ""


func frames(n: int) -> void:
    for i in n:
        await process_frame


func view_check(ok: bool, item: String) -> bool:
    if not ok:
        view_fails += 1
        printerr("VIEW_FAIL ", item)
    return ok


func shot(name: String) -> void:
    for i in 3:
        await RenderingServer.frame_post_draw
    var pic: Image = root.get_texture().get_image()
    if pic == null or pic.is_empty():
        view_check(false, "画面为空 " + name)
        return
    var dir := shot_dir.replace("\\", "/")
    if pic.save_png(dir + "/" + name + ".png") != OK:
        view_check(false, "写图失败 " + name)
        return
    photos += 1
    print("VIEW_SHOT ", name, " ", pic.get_size())


func click_center(btn: Button) -> void:
    var at: Vector2 = btn.get_global_rect().get_center()
    var down := InputEventMouseButton.new()
    down.button_index = MOUSE_BUTTON_LEFT
    down.pressed = true
    down.position = at
    down.global_position = at
    root.push_input(down, true)
    await frames(2)
    var up := down.duplicate() as InputEventMouseButton
    up.pressed = false
    root.push_input(up, true)
    await frames(2)
    mouse_count += 1


func view_btn(host: GpuPanel, word: String) -> bool:
    for b: Button in host.content.find_children("*", "Button", true, false):
        if b.text == word and not b.disabled:
            if view_batch == "touch":
                var at: Vector2 = b.get_global_rect().get_center()
                var down := InputEventScreenTouch.new()
                down.index = 1
                down.pressed = true
                down.position = at
                root.push_input(down, true)
                await frames(2)
                var up := InputEventScreenTouch.new()
                up.index = 1
                up.pressed = false
                up.position = at
                root.push_input(up, true)
                await frames(2)
                touch_count += 1
            else:
                await click_center(b)
            return true
    view_check(false, "找不到按钮 " + word)
    return false


func touch_stamp(paper: Menu.Pad, uv: Vector2) -> void:
    var at: Vector2 = paper.get_global_rect().position + uv
    var down := InputEventScreenTouch.new()
    down.index = 1
    down.pressed = true
    down.position = at
    root.push_input(down, true)
    await frames(2)
    var drag := InputEventScreenDrag.new()
    drag.index = 1
    drag.position = at
    root.push_input(drag, true)
    await frames(2)
    var up := InputEventScreenTouch.new()
    up.index = 1
    up.pressed = false
    up.position = at
    root.push_input(up, true)
    await frames(2)
    touch_count += 1


func stamp_at(paper: Menu.Pad, uv: Vector2) -> void:
    if view_batch == "touch":
        await touch_stamp(paper, uv)
        return
    var at: Vector2 = paper.get_global_rect().position + uv
    var down := InputEventMouseButton.new()
    down.button_index = MOUSE_BUTTON_LEFT
    down.pressed = true
    down.position = at
    down.global_position = at
    root.push_input(down, true)
    await frames(2)
    var up := down.duplicate() as InputEventMouseButton
    up.pressed = false
    root.push_input(up, true)
    await frames(2)
    mouse_count += 1


func seal_of(b: Button) -> Dictionary:
    for child in b.get_children():
        var mark: Variant = child.get("mark")
        if mark is Dictionary and not (mark as Dictionary).is_empty():
            return mark
    return {}


func _view_summary() -> void:
    print("SNOW_YARD_STAMP_VIEW ", view_batch, " photos=", photos, " failures=", view_fails,
            " mouse=", mouse_count, " touch=", touch_count)


## 隔离桌面实拍：真实入口行、旧造型落章、换墨贴边、复点雪人、陈列与日记印章。
func _view(batch: String, dir: String) -> void:
    view_batch = batch
    shot_dir = dir
    var touch := batch == "touch"
    var game := Game.new()
    game.sim.done["yard_snow"] = base_record(0, 0, 0)
    graduate(game.sim)
    var key := Diary.day(game.sim)
    var look1: Array = [1, 1, 1]
    var look2: Array = [3, 2, 3]
    var line1 := diary_line_for(game.sim, key, look1)
    diary_line_for(game.sim, key, look2)
    var host := GpuPanel.new(game)
    var pages := Pages.new()
    host.family_pages = pages
    pages.key = key
    host.phone = touch
    host.diary_rows = [line1]
    root.add_child(game)
    root.add_child(host)
    var rooms := Node3D.new()
    rooms.name = "Rooms"
    var upper := Node3D.new()
    upper.name = "Upper"
    rooms.add_child(upper)
    game.add_child(rooms)
    var ground := MeshInstance3D.new()
    var ground_mesh := BoxMesh.new()
    ground_mesh.size = Vector3(30, .4, 18)
    ground.mesh = ground_mesh
    ground.position = Vector3(0, -.2, 0)
    var ground_mat := StandardMaterial3D.new()
    ground_mat.albedo_color = Color("e9f2f6")
    ground.material_override = ground_mat
    game.add_child(ground)
    for spec: Array in [[Vector3(-3.2, .55, -.6), Color("9db8c4")],
            [Vector3(3.4, .8, -2.2), Color("b9a48b")]]:
        var prop := MeshInstance3D.new()
        var box := BoxMesh.new()
        box.size = Vector3(1.1, 1.1, 1.1)
        prop.mesh = box
        prop.position = spec[0]
        var mat := StandardMaterial3D.new()
        mat.albedo_color = spec[1]
        prop.material_override = mat
        game.add_child(prop)
    var snow_head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = .5
    head_mesh.height = 1.
    snow_head.mesh = head_mesh
    snow_head.position = Vector3(0, .5, 0)
    var snow_mat := StandardMaterial3D.new()
    snow_mat.albedo_color = Color("ffffff")
    snow_head.material_override = snow_mat
    game.add_child(snow_head)
    var env := WorldEnvironment.new()
    var setting := Environment.new()
    setting.background_mode = Environment.BG_COLOR
    setting.background_color = Color("bcd6e8")
    setting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    setting.ambient_light_color = Color("d8e4ee")
    setting.ambient_light_energy = 1.1
    env.environment = setting
    game.add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-38, -18, 0)
    game.add_child(sun)
    var cam := Camera3D.new()
    cam.position = Vector3(0, 1.7, 5.4)
    game.add_child(cam)
    cam.look_at(Vector3(0, 1, 0))
    cam.current = true
    var art := Art.new()
    art.install(game)
    if not view_check(art.cards.size() == 3, "展架挂点"):
        _view_summary()
        quit(1)
        return
    host.set_anchors_preset(Control.PRESET_FULL_RECT)
    var backdrop := ColorRect.new()
    backdrop.color = Color("dfe9ef")
    backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
    host.add_child(backdrop)
    backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
    var sheet := ColorRect.new()
    sheet.color = Color(0.96, 0.975, 0.94)
    host.add_child(sheet)
    sheet.position = Vector2(20, 16) if touch else Vector2(24, 24)
    sheet.size = Vector2(1240, 660) if touch else Vector2(566, 750)
    host.add_child(host.badge)
    host.badge.position = sheet.position + Vector2(12, 8)
    host.badge.size = Vector2(sheet.size.x - 24, 30)
    host.badge.add_theme_font_size_override("font_size", 20)
    host.badge.add_theme_font_override("font", host.regular)
    host.badge.add_theme_color_override("font_color", Color("304e46"))
    host.add_child(host.scroll)
    host.scroll.position = sheet.position + Vector2(10, 44)
    host.scroll.size = sheet.size - Vector2(20, 58)
    await frames(3)
    # 01 日记入口行
    host.show_page("家庭日记")
    host.badge.text = "家庭日记   ·   " + Diary.calendar(key)
    await frames(4)
    var rows: Array = host.content.find_children("*", "Button", true, false).filter(
            func(b: Button): return b.text == "玩雪 · 盖章")
    if not view_check(rows.size() == 1, "盖章入口 %d" % rows.size()):
        await shot("01_open_diary_entry")
        _view_summary()
        quit(1)
        return
    view_check(seal_of(rows[0]).get("snow", []) == look1, "印章记录旧造型")
    await shot("01_open_diary_entry")
    # 02 两枚旧造型章
    if not await view_btn(host, "玩雪 · 盖章"):
        _view_summary()
        quit(1)
        return
    await frames(2)
    view_check(host.craft_menu._snow_from.get("date", 0) == key, "入口记住当天")
    view_check(host.craft_menu._tool == Craft.SNOW, "入口选中雪人章")
    var words := ""
    for l: Label in host.labels():
        words += l.text
    view_check(words.contains(Diary.calendar(key)) and words.contains("换回前院"),
            "提示带日历原文")
    var pad := host.paper()
    await stamp_at(pad, Vector2(240, 150))
    var book: Craft = game.sim.days.craft
    view_check(book.draft.marks.size() == 1 and book.draft.marks[0].snow == look1, "旧造型落章")
    host.page = "家庭日记"
    host.craft_menu.from_entry(host, key, diary_line_for(game.sim, key, look2))
    await frames(3)
    view_check(host.craft_menu._snow_from.get("date", 0) == key, "第二枚入口")
    pad = host.paper()
    await stamp_at(pad, Vector2(330, 210))
    view_check(book.draft.marks.size() == 2 and book.draft.marks[1].snow == look2, "两枚不同旧造型")
    await shot("02_two_old_stamps")
    # 03 红莓描边贴边第三枚
    await view_btn(host, "红莓")
    pad = host.paper()
    await stamp_at(pad, Vector2(452, 284))
    view_check(book.draft.marks.size() == 3 and book.draft.marks[2].ink == 1, "红莓第三枚")
    await shot("03_ink_edge")
    # 04 复点雪人换回当前前院
    await view_btn(host, "雪人")
    await frames(2)
    view_check(host.craft_menu._snow_from.is_empty(), "复点雪人清来源")
    pad = host.paper()
    view_check(pad.snow == [0, 0, 0], "预览改当前造型")
    await shot("04_back_to_yard")
    # 05 预览并挂上展架
    await view_btn(host, "预览")
    await view_btn(host, "完成作品")
    await frames(2)
    view_check(book.entries.size() >= 1, "成品入册")
    await view_btn(host, "第 1 格")
    await frames(2)
    view_check(book.displayed(0) == 0, "展架第 1 格")
    art.update(game)
    await shot("05_display_before_gift")
    # 06 3D 展架实物
    host.visible = false
    art.update(game)
    await frames(2)
    await shot("06_shelf_old_stamp")
    host.visible = true
    # 07 日记印章入口原图
    host.show_page("家庭日记")
    await frames(4)
    var seal_rows: Array = host.content.find_children("*", "Button", true, false).filter(
            func(b: Button): return b.text == "玩雪 · 盖章")
    view_check(seal_rows.size() == 1, "盖章入口仍在")
    if seal_rows.size() == 1:
        view_check(seal_of(seal_rows[0]).get("snow", []) == look1, "原印章指向旧造型")
    await shot("07_diary_seal")
    _view_summary()
    quit(1 if view_fails > 0 else 0)


func _initialize() -> void:
    var flags := OS.get_cmdline_user_args()
    var batch := ""
    var want_dir := ""
    var idx := flags.find("--batch")
    if idx >= 0 and idx + 1 < flags.size():
        batch = flags[idx + 1]
    idx = flags.find("--shot-dir")
    if idx >= 0 and idx + 1 < flags.size():
        want_dir = flags[idx + 1]
    var headless := DisplayServer.get_name() == "headless"
    var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path().to_lower()
    if AudioServer.get_driver_name() != "Dummy" or not data.contains("/builds/verify/"):
        printerr("仅允许隔离的后台静音运行")
        quit(2)
        return
    print("ENV ", Engine.get_version_info().string, " ", DisplayServer.get_name(), " ", AudioServer.get_driver_name())
    if batch != "":
        if headless:
            printerr("带画面批次必须由 verify_render.ps1 隔离桌面运行。")
            quit(2)
            return
        var want := want_dir.replace("\\", "/").simplify_path().to_lower()
        if want == "" or not data.contains(want):
            printerr("shot-dir 必须是本次隔离输出目录。")
            quit(2)
            return
        _view.call_deferred(batch, want_dir)
        return
    if not headless:
        printerr("不带批次时只允许 headless 运行。")
        quit(2)
        return
    var sim := Sim.new()
    check_gate(sim)
    check_stamp_play(sim)
    check_lifecycle(sim)
    check_panel()
    check_shots()
    check_diary_entry(sim)
    check_diary_menu()
    print("SNOW_STAMP checks=", checks, " failures=", errors)
    print("NOTE 未测：desktop/touch 实拍批次在隔离桌面执行，照片与统计见 verify_render.ps1 输出目录。")
    quit(1 if errors else 0)
