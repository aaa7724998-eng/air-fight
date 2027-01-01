class_name Missile
extends RefCounted

var id := 0
var owner: Fighter       ## 防空陣地發射的為 null
var team := 0
var seen_vel := Vector3.ZERO   ## 導引頭認為的目標速度
var ground: Ground       ## 對地飛彈的目標
var target: Fighter      ## null 代表已失去目標
var pos := Vector3.ZERO
var prev_pos := Vector3.ZERO
var dir := Vector3.FORWARD
var speed := 600.0
var life := 13.0
var mine := false       ## 後座玩家發射的
var swarm := false      ## 蜂群小飛彈
var hull := 7           ## 被尾砲打中幾發會爆
var lased := 0.0        ## 後座雷射導引累積的秒數
var blind := 0.0        ## 和目標之間被地形擋住多久
var flown := 0.0        ## 已飛行秒數
var dead := false
## 王牌的特殊飛彈：長程主動雷達、多目標、高機動、空爆
enum Kind { IR, LANCE, MULTI, AGILE, BURST }
const KIND_NAMES := ["", "長程飛彈", "多目標飛彈", "高機動飛彈", "空爆飛彈"]
var kind := Kind.IR
var salvo := false        ## 空中支援的齊射
var checked := false      ## 對地飛彈是否已判定過被防空攔截
