class_name Sound
extends RefCounted
## The music and the sound effects of the game.
##
## One player carries the music and follows the screen: the tavern in town, the
## deep below, the battle in a fight. Four players carry the effects, so two can
## ring at the same time. All of them run through the master bus, which the
## options screen mutes.
##
## The players are made on first use and kept in the scene tree, so a view only
## has to name a track or a sound.

## The music of a screen. The files are long, so they play on and on.
const MUSIC := {
	"tavern": preload("res://audio/music/tavern.mp3"),
	"dungeon": preload("res://audio/music/dungeon.ogg"),
	"battle": preload("res://audio/music/battle.mp3"),
}

## The short sounds of play: a step, a door, a coin, a sword and a win.
const SOUNDS := {
	"step": preload("res://audio/sfx/step.ogg"),
	"door": preload("res://audio/sfx/door.wav"),
	"coin": preload("res://audio/sfx/coin.wav"),
	"hit": preload("res://audio/sfx/hit.ogg"),
	"won": preload("res://audio/sfx/won.ogg"),
}

## Music sits under the log; an effect rings over it.
const MUSIC_DB := -10.0
const SOUND_DB := -4.0

## The track that plays now, so the same track is never started again.
static var _track := ""
static var _music: AudioStreamPlayer
static var _pool: Array[AudioStreamPlayer] = []
static var _next := -1


## Plays the music of a screen. A track that is already playing keeps playing.
static func music(track: String) -> void:
	if not MUSIC.has(track) or track == _track:
		return
	_track = track
	var stream: AudioStream = MUSIC[track]
	stream.set("loop", true)
	var player := _music_player()
	player.stream = stream
	# The root is busy while the game sets itself up, so a player joins a frame
	# later and starts then. A player that is already in the tree starts now.
	if player.is_inside_tree():
		player.play()


## Rings one effect over the music.
static func play(effect: String) -> void:
	if not SOUNDS.has(effect):
		return
	var player := _effect_player()
	player.stream = SOUNDS[effect]
	if player.is_inside_tree():
		player.play()


static func _music_player() -> AudioStreamPlayer:
	if _music == null:
		_music = AudioStreamPlayer.new()
		_music.volume_db = MUSIC_DB
		# The first track starts as the player joins the tree.
		_music.ready.connect(_music.play, CONNECT_ONE_SHOT)
		_tree_root().add_child.call_deferred(_music)
	return _music


## The effects share four players in turn, so a sound never cuts the one before it.
static func _effect_player() -> AudioStreamPlayer:
	while _pool.size() < 4:
		var player := AudioStreamPlayer.new()
		player.volume_db = SOUND_DB
		player.ready.connect(player.play, CONNECT_ONE_SHOT)
		_tree_root().add_child.call_deferred(player)
		_pool.append(player)
	_next = (_next + 1) % _pool.size()
	return _pool[_next]


static func _tree_root() -> Node:
	var loop := Engine.get_main_loop() as SceneTree
	return loop.root
