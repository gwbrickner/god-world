extends RefCounted
## Relays Graeson's commands between the clients and the brain, and tells every
## client where each one stands (the command sections of both contracts). Only
## confirmed orders and powers change the world, through orders.gd and typed_powers.gd.

## One is over: "carried_out", "failed" or "cancelled". `re` is as in command_given.
signal finished(re: String, status: String)

const BrainLink := preload("res://brain_link.gd")
const ClientServer := preload("res://client_server.gd")
const OrderReport := preload("res://order_report.gd")
const Orders := preload("res://orders.gd")
const Thoughts := preload("res://thoughts.gd")
const TypedPowers := preload("res://typed_powers.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const NO_BRAIN := "the brain isn't connected"
const LOST_BRAIN := "the brain disconnected"


class Command:
	extends RefCounted
	var re := ""  # the id of the client's message
	# Or "planned", then "confirmed" while waiting for the orders, then "deciding"
	# while villagers think about them.
	var status := "thinking"
	var summary := ""
	var report := OrderReport.new()
	var told := {}  # the last command_status sent about it


var _clients: ClientServer
var _brain: BrainLink
var _orders := Orders.new()
var _open: Dictionary[String, Command] = {}
var _commands_given := 0

## Keeps ids from being used again after a restart.
var _id_prefix := "cmd-%d" % int(Time.get_unix_time_from_system())


## Without `thoughts` villagers never think about an order first.
func _init(clients: ClientServer, brain: BrainLink, thoughts: Thoughts = null) -> void:
	_orders.thoughts = thoughts
	_clients = clients
	_brain = brain
	clients.command_given.connect(_on_command)
	clients.command_confirmed.connect(_on_confirm)
	clients.client_joined.connect(_on_client_joined)
	brain.received.connect(_on_brain_message)
	brain.lost.connect(_on_brain_lost)


## Call once after loading the world.
func resume(world: World) -> void:
	_orders.resume(world)


func _on_command(world: World, re: String, text: String, scope: Dictionary) -> void:
	_commands_given += 1
	var id := "%s-%d" % [_id_prefix, _commands_given]
	_open[id] = Command.new()
	_open[id].re = re
	if not _brain.is_open():
		_finish(id, "failed", NO_BRAIN)
		return
	_tell(id, "thinking")
	var body := {
		"command_id": id,
		"text": text,
		"source": "pc",
		"scope": scope,
		"villagers": _villagers(world),
		"menu": _orders.menu(world),
		"powers": TypedPowers.menu(world),
	}
	_brain.send("god_command", body)


func _on_confirm(id: String, confirmed: bool) -> void:
	if not _is_waiting_as(id, "planned", "command_confirm"):
		return
	_brain.send("command_confirm", {"command_id": id, "confirmed": confirmed})
	if confirmed:
		_open[id].status = "confirmed"
	else:
		_finish(id, "cancelled")


## Anyone can answer a plan, also when they connected after it was made.
func _on_client_joined(client: ClientServer.Client) -> void:
	for id in _open:
		if _open[id].status != "confirmed":
			_clients.send(client, "command_status", _open[id].told)


func _on_brain_message(world: World, type: String, body: Dictionary) -> void:
	if type == "god_orders":
		_on_orders(world, body)
	if type != "command_plan":
		return
	# The brain can give up at any time, such as when a plan was confirmed too late.
	var is_empty: bool = body["orders"].is_empty() and body.get("powers", []).is_empty()
	if is_empty and body["re"] in _open:
		if _open[body["re"]].status == "deciding":
			return
		_finish(body["re"], "failed", body["summary"])
		return
	if not _is_waiting_as(body["re"], "thinking", type):
		return
	_open[body["re"]].status = "planned"
	_open[body["re"]].summary = body["summary"]
	var said := {"summary": body["summary"]}
	var confirm := TypedPowers.confirm_text(body.get("powers", []), world)
	if not confirm.is_empty():
		said["confirm"] = confirm
	_tell(body["re"], "planned", said)


func _on_orders(world: World, body: Dictionary) -> void:
	var id: String = body["command_id"]
	if not _is_waiting_as(id, "confirmed", "god_orders"):
		return
	var report := _open[id].report
	for order: Dictionary in body["orders"]:
		var problem := _orders.hand_out(order, world, report)
		if not problem.is_empty():
			print("command: dropped an order of %s: %s" % [id, problem])
			report.problems.append(problem)
	var powers: Array = body.get("powers", [])
	for wish: Dictionary in powers:
		var why_not := TypedPowers.use(wish, world)
		if not why_not.is_empty():
			report.problems.append(why_not)
	if report.problems.size() >= body["orders"].size() + powers.size():
		_finish(id, "failed", report.detail(world))
	elif report.thinking == 0:
		_carried_out(id, world)
	else:
		_open[id].status = "deciding"
		_tell(id, "thinking")
		report.decided.connect(_on_decided.bind(id, world))


func _on_decided(id: String, world: World) -> void:
	if id in _open and _open[id].report.thinking == 0:
		_carried_out(id, world)


## With the plan again if there's something to say about it, since by now it may
## be a while ago.
func _carried_out(id: String, world: World) -> void:
	var detail := _open[id].report.detail(world)
	var summary := _open[id].summary
	_finish(id, "carried_out", detail, {} if detail.is_empty() else {"summary": summary})


## The brain forgets its commands when the link drops, so nobody will answer.
## Orders that were handed out go on: whoever was thinking about one just obeys.
func _on_brain_lost() -> void:
	for id: String in _open.keys():
		if id in _open and _open[id].status != "deciding":
			_finish(id, "failed", LOST_BRAIN)


func _is_waiting_as(id: String, status: String, message_type: String) -> bool:
	if id in _open and _open[id].status == status:
		return true
	print("command: ignored a %s for %s, which isn't waiting for one" % [message_type, id])
	return false


func _finish(id: String, status: String, detail := "", more := {}) -> void:
	_tell(id, status, more if detail.is_empty() else more.merged({"detail": detail}))
	var re := _open[id].re
	_open.erase(id)
	finished.emit(re, status)


func _tell(id: String, status: String, more := {}) -> void:
	var body := {"re": _open[id].re, "command_id": id, "status": status}
	_open[id].told = body.merged(more)
	_clients.broadcast("command_status", _open[id].told)


func _villagers(world: World) -> Array:
	var everyone := []
	for villager: Villager in world.entities_of("villager"):
		everyone.append({"id": villager.id, "name": villager.name, "family": villager.family})
	return everyone
