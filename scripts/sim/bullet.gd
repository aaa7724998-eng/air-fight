class_name Bullet
extends RefCounted
## 機砲彈。射出後速度向量不再改變。

var owner: Fighter       ## 防空陣地發射的為 null
var team := 0
var pos := Vector3.ZERO
var prev_pos := Vector3.ZERO
var vel := Vector3.ZERO
var mine := false        ## 後座尾砲打的
var life := 1.1
var damage := 1.0
var near: Array[Fighter] = []   ## 射出時就挑好的可能目標，飛行途中只檢查他們
var low: Array[Ground] = []
