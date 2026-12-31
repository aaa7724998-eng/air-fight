class_name NewsDesk
extends RefCounted
## 世界日報：把世界上發生的事寫成新聞。kind 決定顏色與篩選：
##   war 戰事、front 戰線、dip 外交、ace 英雄、rumor 傳聞、home 民生、alert 緊急
## 代換： {a} {b} 國名、{p} {q} 省份名、{n} 數字

const LINES := {
	"declare": ["{a}對{b}宣戰，大使館連夜撤離", "談判破裂，{a}軍隊越過{b}邊界", "{a}：「忍耐已到盡頭」，對{b}正式宣戰"],
	"truce": ["{a}與{b}同意停火，邊境今晚安靜了", "槍聲暫歇，{a}與{b}簽下停戰書", "{a}、{b}代表握手，士兵把帽子拋向天空"],
	"pact": ["{a}與{b}締結同盟，承諾同進退", "{a}、{b}簽署共同防禦條約", "兩面旗幟並列：{a}與{b}結盟"],
	"break": ["{a}片面撕毀與{b}的盟約，舉世譁然", "昨日盟友，今日陌路：{a}與{b}斷交"],
	"join": ["{a}履行盟約，加入對{b}的戰爭", "「朋友有難」：{a}出兵對抗{b}"],
	"coalition": ["各國憂心{a}坐大，祕密會談頻繁", "鄰國串連圍堵{a}，邊境增兵"],
	"capture": ["{a}攻陷{p}，{b}守軍撤離", "{p}易幟，{a}旗幟升上市政廳", "激戰數日，{p}落入{a}之手"],
	"capital": ["{b}首都{p}陷落！政府遷往他處", "歷史性的一天：{a}軍隊進入{b}首都{p}"],
	"fall": ["{a}滅亡，最後的守軍放下武器", "地圖上少了一個名字：{a}"],
	"retreat": ["{b}主動撤出{p}，炸毀橋梁與倉庫", "以空間換時間？{b}放棄{p}，{a}補給線拉長", "{p}成為空城，{a}進駐時只看到燒焦的麥田"],
	"counter": ["{b}趁{a}補給不繼，在{p}發動反攻", "退卻是陷阱？{b}回師{p}"],
	"offensive": ["{a}在{p}方向發起攻勢，砲聲整夜未歇", "{a}集結重兵，矛頭指向{p}", "前線記者：{p}的天空是紅色的"],
	"stall": ["{p}戰線陷入膠著，雙方寸步難進", "{p}：同一條壕溝，第三個星期"],
	"win": ["{a}特任飛行隊告捷，{p}敵軍後退", "「天空是我們的」：{p}空戰大勝", "精銳飛行隊現身{p}，戰局逆轉"],
	"loss": ["{p}上空失利，{a}飛行隊受挫", "{p}作戰未達成目標，參謀部不願評論"],
	"held": ["{p}守住了！市民湧上街頭歡呼", "敵軍攻勢在{p}瓦解"],
	"evac": ["{p}大撤退：數千人平安渡過封鎖線", "飛行隊掩護{p}軍民撤離，「一個都沒有丟下」"],
	"ace": ["又是那架會收翅膀的戰機，目擊者說牠像燕子", "記者三度求訪 ACE 隊長，只得到一個字：「是。」", "ACE 副隊長受訪：「我只是負責把人帶回來」", "敵軍飛行員證詞：「牠轉彎的時候，風好像停了」"],
	"shadow": ["SHADOW 的黑影掠過邊境，雷達站全體沉默", "傳說中的 SHADOW 22 再度升空", "軍事專家：SHADOW 的編號不是番號，是排名"],
	"boss": ["{a}王牌「{p}」擊落數再添一筆", "{a}全國為「{p}」製作紀念郵票", "敵我都脫帽：「{p}」昨日單機掩護友軍撤退"],
	"boss_down": ["{a}王牌「{p}」遭擊落，跳傘獲救", "「{p}」墜落！本人在病床上說：下次不會了"],
	"rumor": ["線人稱{a}正往{p}附近集結兵力", "旅客目擊大批{a}運兵列車開往{p}方向", "截獲的電報多次提到「{p}」，發信者疑似{a}"],
	"home": ["麵包價格上漲，主婦排隊到街角", "少年謊報年齡從軍，被奶奶當場帶回", "工廠女工一天縫出三百具降落傘", "電影院停電，觀眾點蠟燭把歌唱完", "動物園的老象拒絕進防空洞", "郵差連續四十天穿越砲擊區送信", "退伍老兵在車站免費幫士兵擦鞋", "小學生寫給飛行員的信塞滿三個郵袋",
		"燈火管制第一百天，天文迷說從沒看過這麼多星星", "汽水工廠改產燃料桶，飛官抗議", "邊境小鎮的足球賽因空襲中斷，比分二比二", "港口老漁夫：「魚也知道在打仗，都往南邊跑了」"],
	"weather": ["{p}一帶暴風雨來襲，空中行動受阻", "濃霧籠罩{p}，雙方都不敢輕舉妄動", "{p}大雪封路，補給車隊動彈不得"],
}
const COLORS := {"war": Color("ff8a6a"), "front": Color("ffc46a"), "dip": Color("8ad0ff"), "ace": Color("ffe08a"), "rumor": Color("c9a8ff"), "home": Color("b8c4cc"), "alert": Color("ff5a4a")}


## 寫一則新聞並放進時間軸
static func post(c: Campaign, kind: String, key: String, a := -1, b := -1, p := "", big := false) -> void:
	var pool: Array = LINES[key]
	var text: String = pool[c.rng.randi() % pool.size()]
	for k in 3:                       # 盡量不重複最近登過的
		if c.feed.slice(-14).any(func(f: Dictionary) -> bool: return f.raw == text):
			text = pool[c.rng.randi() % pool.size()]
	var raw := text
	text = text.replace("{a}", Campaign.NATIONS[a].short if a >= 0 else "").replace("{b}", Campaign.NATIONS[b].short if b >= 0 else "").replace("{p}", p)
	c.feed.append({"t": c.clock, "kind": kind, "text": text, "raw": raw, "big": big, "key": key, "a": a, "b": b})
	if c.feed.size() > 90:
		c.feed.pop_front()


static func plain(c: Campaign, kind: String, text: String, big := false) -> void:
	c.feed.append({"t": c.clock, "kind": kind, "text": text, "raw": text, "big": big, "key": "", "a": -1, "b": -1})
	if c.feed.size() > 90:
		c.feed.pop_front()


## 夠格出號外的大事：[報紙圖案, 副標]；不夠大就回傳空陣列
static func extra(c: Campaign, f: Dictionary) -> Array:
	var ours: bool = c.nation in [int(f.get("a", -1)), int(f.get("b", -1))]
	match f.get("key", ""):
		"declare", "break": return ["war", "我國捲入戰火" if ours else "戰火再度擴大"] if f.big else []
		"pact": return ["dip", "我國簽署條約" if ours else "世界局勢出現變化"]
		"truce": return ["dip", "前線部隊奉命停火"] if ours else []
		"capital": return ["front", "第 %d 天，歷史翻開新頁" % c.day()]
		"fall": return ["front", "第 %d 天，一個國家走入歷史" % c.day()]
		"capture": return ["front", "我國領土易主" if int(f.b) == c.nation else "我軍旗幟升起"] if ours else []
		"evac": return ["front", "最後一輛車在黎明前通過"]
		"boss_down": return ["ace", "各國空軍為之震動"]
	return []


## 每天固定的版面：民生、傳聞、名人
static func daily(c: Campaign) -> void:
	var r := c.rng.randf()
	if r < 0.4:
		post(c, "home", "home")
	elif r < 0.55:
		post(c, "ace", "ace" if c.rng.randf() < 0.65 or c.shadows_fit().is_empty() else "shadow")
	elif r < 0.68 and not c.bosses.is_empty():
		var n: int = c.bosses[c.rng.randi() % c.bosses.size()]
		post(c, "ace", "boss", n, -1, Campaign.BOSSES[n].nick)
	if c.rng.randf() < 0.55:
		_rumor(c)


## 傳聞：多半是真的（敵國真正的計畫），偶爾是假消息；預警機會讓它更準
static func _rumor(c: Campaign) -> void:
	var who := range(Campaign.NATIONS.size()).filter(func(n: int) -> bool: return n != c.nation and c.plans[n].target >= 0 and not c.provinces(n).is_empty())
	if who.is_empty():
		return
	var n: int = who[c.rng.randi() % who.size()]
	var at: int = c.plans[n].target
	if c.rng.randf() > 0.65 + 0.1 * c.awacs:
		at = c.rng.randi() % c.owner.size()
	post(c, "rumor", "rumor", n, -1, Campaign.info(at).name)
