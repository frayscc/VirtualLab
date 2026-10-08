class_name EquipmentDefinition
extends Resource
## Immutable catalog data. Units are metres; +Y is up; origin rests on the table.
@export var kind: StringName
@export var variant: StringName = &""
@export var display_name: String
@export var footprint: Vector2 = Vector2(0.16, 0.12)
@export var height: float = 0.08
@export var color: Color = Color.WHITE
