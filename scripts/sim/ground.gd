class_name Ground
extends RefCounted
## 機場上的地面目標。key 的全毀就算任務達成；SAM 和 AAA 會還擊。

var kind := ""            ## RUNWAY / HANGAR / TOWER / FUEL / SAM / AAA
var name := ""
var key := false
var pos := Vector3.ZERO
var hp := 100.0
var cd := 0.0
var burst := 0


func alive() -> bool:
	return hp > 0.0
