class_name Missile
extends RefCounted

var id := 0
var owner: Fighter
var target: Fighter      ## null 代表已失去目標
var pos := Vector3.ZERO
var prev_pos := Vector3.ZERO
var dir := Vector3.FORWARD
var life := 7.0
var dead := false
