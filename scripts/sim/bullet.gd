class_name Bullet
extends RefCounted
## 機砲彈。射出後速度向量不再改變。

var owner: Fighter       ## 防空陣地發射的為 null
var team := 0
var pos := Vector3.ZERO
var prev_pos := Vector3.ZERO
var vel := Vector3.ZERO
var life := 1.1
var damage := 1.0
