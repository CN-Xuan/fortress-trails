extends Node

signal snapshot_received(snapshot: Dictionary)
signal disconnected
signal rejected
signal deferred_input
signal connection_changed(status: String)

const SNAPSHOT_GRACE_MS := 2100

var origin := "http://127.0.0.1:8766"
var state := {}
var waiting := false
var online := false
var connection_status := "waiting_bridge"
var _state_request := HTTPRequest.new()
var _input_request := HTTPRequest.new()
var _last_request := 0
var _last_snapshot := 0
var _sent_at := 0
var _sent_ack := 0
var _sent_session := ""
var _input_responded := false

func _ready() -> void:
	for request in [_state_request, _input_request]:
		request.timeout = 0.9
		add_child(request)
	_state_request.request_completed.connect(_read_state)
	_input_request.request_completed.connect(_read_input)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_request >= 110 and _state_request.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_last_request = now
		if _state_request.request(origin + "/state") != OK:
			_lost_connection("waiting_bridge")
	if waiting and now - _sent_at > 2400:
		_input_request.cancel_request()
		waiting = false
		rejected.emit()

func send(path: String) -> bool:
	if waiting or not online or state.get("inventory_busy", false) or state.get("world_action_busy", false):
		return false
	_sent_ack = int(state.get("ack", 0))
	_sent_session = str(state.get("session", ""))
	_sent_at = Time.get_ticks_msec()
	_input_responded = false
	waiting = true
	if _input_request.request(origin + path, PackedStringArray(["Origin: " + origin]), HTTPClient.METHOD_POST) != OK:
		waiting = false
		rejected.emit()
	return waiting

func _read_state(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_lost_connection("waiting_bridge")
		return
	var data: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if data is not Dictionary:
		_lost_connection("waiting_bridge")
		return
	if data.get("stale", false):
		_lost_connection("stale")
		return
	if not data.has("session"):
		_lost_connection(str(data.get("bridge_status", "waiting_script")))
		return
	_last_snapshot = Time.get_ticks_msec()
	online = true
	state = data
	if waiting and str(data.get("session")) != _sent_session:
		_input_request.cancel_request()
		waiting = false
	_check_ack()
	_set_connection("connected")
	snapshot_received.emit(state)

func _read_input(result: int, code: int, _headers: PackedStringArray, _bytes: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 204:
		waiting = false
		if code == 409:
			deferred_input.emit()
		else:
			rejected.emit()
		return
	_input_responded = true
	_check_ack()

func _check_ack() -> void:
	if waiting and _input_responded and int(state.get("ack", 0)) > _sent_ack:
		waiting = false

func _lost_connection(status: String) -> void:
	if online:
		if Time.get_ticks_msec() - _last_snapshot < SNAPSHOT_GRACE_MS:
			return
		online = false
		_input_request.cancel_request()
		waiting = false
		state = {}
		disconnected.emit()
	_set_connection(status)

func _set_connection(status: String) -> void:
	if status != connection_status:
		connection_status = status
		connection_changed.emit(status)
