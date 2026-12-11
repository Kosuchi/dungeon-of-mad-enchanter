class_name MessageLog
extends PanelContainer
## Scrolling text panel for narration, dice rolls and system messages.
##
## Text goes in with add_line(). Every line is added as plain text with a colour,
## so brackets in narration ("[17 vs AC 15]") can never be read as markup.

enum Kind { INFO, SYSTEM, WARN }

const COLORS := {
	Kind.INFO: Color("#e8e2d4"),
	Kind.SYSTEM: Color("#c9a227"),
	Kind.WARN: Color("#d2554a"),
}

## Oldest lines are dropped past this count.
@export var max_lines: int = 200
## How many whole lines the box shows at once.
const LOG_LINES := 4
## The margins round the text: the same as the MarginContainer in the scene.
const LOG_MARGIN := 12.0

@onready var _text: RichTextLabel = %Text

var _lines: Array[String] = []
var _kinds: Array[int] = []


func add_line(message: String, kind: Kind = Kind.INFO) -> void:
	_lines.append(message)
	_kinds.append(kind)
	while _lines.size() > max_lines:
		_lines.remove_at(0)
		_kinds.remove_at(0)
	_redraw()


## The stored lines, oldest first, as plain text. Used by tests and save files.
func get_lines() -> Array[String]:
	return _lines.duplicate()


func _ready() -> void:
	# A view can speak before this panel is ready. Keep its line and draw it now.
	_redraw()
	# The box is four whole lines tall, so a half line is never cut at the top.
	var line := _text.get_theme_font("normal_font").get_height(
		_text.get_theme_font_size("normal_font_size")
	)
	custom_minimum_size.y = line * float(LOG_LINES) + LOG_MARGIN


func _redraw() -> void:
	if _text == null:
		return
	_text.clear()
	for i in _lines.size():
		if i > 0:
			_text.add_text("\n")
		_text.push_color(COLORS[_kinds[i]])
		_text.add_text(_lines[i])
		_text.pop()
