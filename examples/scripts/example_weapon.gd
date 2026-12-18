class_name ExampleWeapon
extends Resource
## An example weapon upgrade: every stat has one value per level.

@export var display_name := "Weapon"
@export var max_level := 8
@export var damage: Array[float] = [10.0]
@export var cooldown: Array[float] = [1.0]
@export var count: Array[int] = [1]
@export var area: Array[float] = [1.0]
@export var pierce := 0
@export var unlocked := true
