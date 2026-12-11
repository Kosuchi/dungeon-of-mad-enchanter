class_name Purse
extends RefCounted
## The party's coin (PLAN.md, M4). Pure: no nodes, no files.
##
## The unit is the copper piece, so every price is a whole number and no float
## drift creeps in: 1 gp = 100 cp and 1 sp = 10 cp.

var copper: int = 0


func _init(start: int = 0) -> void:
	copper = maxi(start, 0)


## True when the purse holds at least `cost`.
func can_pay(cost: int) -> bool:
	return cost <= copper


## Pays `cost`. False, with no coin moved, when the purse is too light.
func spend(cost: int) -> bool:
	if not can_pay(cost):
		return false
	copper -= cost
	return true


## Puts coin in. A negative amount is ignored, so a purse never goes down here.
func add(amount: int) -> void:
	copper += maxi(amount, 0)


## "3 gp 2 sp 5 cp", with the parts that are zero left out. "no coin" for nothing.
func text() -> String:
	if copper <= 0:
		return "no coin"
	var parts: Array[String] = []
	var gold := floori(float(copper) / 100.0)
	var silver := floori(float(copper % 100) / 10.0)
	var rest := copper % 10
	if gold > 0:
		parts.append("%d gp" % gold)
	if silver > 0:
		parts.append("%d sp" % silver)
	if rest > 0:
		parts.append("%d cp" % rest)
	return " ".join(parts)
