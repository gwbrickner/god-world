extends RefCounted
## Borrowing between households (#349, decision 0046). Someone whose work needs a tool when the
## stores have none can get one from a person who doesn't work with theirs, and a home without
## food can get some from another, by how they get along. They pay it back: food in kind, or a
## day of the lender's work while the lender has the day off. Only adults, a few days a season,
## and never while they're hungry or ill. The numbers are `debts` in the config.

const Items := preload("res://items.gd")
const Jobs := preload("res://jobs.gd")
const Light := preload("res://light.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")

const TOOL := "tool"
const FOOD := "food"

## An hour after homes got their food for the evening (belongings.gd).
const LATE := 21 * 60

## A loan of food, and what a home keeps for itself.
const BASKETS := 2
const KEEPS := 4

## Nobody works off a debt with less than this much of the hunger need left.
const HUNGRY := 40.0

const MOST_LINES := 5

var is_on := true

## {debtor, lender, what, days, since}: `days` of work that are left, `since` which day.
var loans: Array[Dictionary] = []

var _days_worked: Dictionary = {}  # villager id -> days this season
var _season := 0
var _off: Dictionary = {}  # who has the day off -> which day

var _rules: Dictionary


## Takes the parsed content/config/world.json.
func _init(config: Dictionary) -> void:
	_rules = config["debts"]
	is_on = _rules["on"]


func step(world: RefCounted) -> void:
	if not is_on or world.routine == null:
		return
	var minute: int = world.calendar.minute_of_day(world.tick)
	if minute == LATE:
		_lend_food(world)
	elif minute == 0:
		_settle_old_ones(world)


## Before the day's jobs are handed out: who still needs a tool, and who works for someone else
## today.
func start_day(workers: Array, world: RefCounted) -> void:
	if not is_on:
		return
	var season: int = world.calendar.seasons_elapsed(world.tick)
	if season != _season:
		_season = season
		_days_worked.clear()
	_lend_tools(workers, world)
	var busy := {}
	for loan: Dictionary in loans.duplicate():
		if loan["debtor"] in busy or loan["lender"] in busy:
			continue
		if _work_off(loan, workers, world):
			busy[loan["debtor"]] = true
			busy[loan["lender"]] = true


func has_day_off(villager: Villager, world: RefCounted) -> bool:
	return not _off.is_empty() and _off.get(villager.id, -1) == _today(world)


static func _today(world: RefCounted) -> int:
	return world.calendar.days_elapsed(world.tick)


## A tool goes from someone who doesn't work with it to someone who needs one.
func _lend_tools(workers: Array, world: RefCounted) -> void:
	if world.stores.totals(world).get(TOOL, 0) > 0:
		return
	var lenders: Array = []
	var is_listed := false
	for villager: Villager in workers:
		if villager.tool_uses > 0.0 or not _needs_a_tool(villager) or _owes(villager, TOOL):
			continue
		if not is_listed:
			# Once for all of them: only workers borrow, and only others lend. A tool that
			# is lent leaves the list, so nobody is asked twice.
			is_listed = true
			lenders = world.entities_of("villager").filter(
				func(other: Villager) -> bool:
					return other.tool_uses > 0.0 and not world.routine.work.is_worker(other)
			)
		if lenders.is_empty():
			return
		var lender := _who_lends(villager, lenders, world)
		if lender == null:
			continue
		lenders.erase(lender)
		villager.tool_uses = lender.tool_uses
		lender.tool_uses = 0.0
		world.belongings.hand_over(lender, villager)
		_add(villager, lender, TOOL, int(_rules["tool_days"]), world)


static func _needs_a_tool(villager: Villager) -> bool:
	return Jobs.kind_of(villager.trade) in [Jobs.GATHER, Jobs.BUILD, Jobs.FARM]


func _owes(villager: Villager, what: String) -> bool:
	return loans.any(
		func(loan: Dictionary) -> bool:
			return loan["debtor"] == villager.id and loan["what"] == what
	)


## Whoever they get along with best, if anyone well enough.
func _who_lends(villager: Villager, others: Array, world: RefCounted) -> Villager:
	var best: Villager = null
	var most: float = _rules["lends_from"]
	for other: Villager in others:
		if other.house == villager.house or world.feuds.are_feuding(villager, other):
			continue
		var score: float = world.relationships.score(villager, other)
		if score >= most:
			best = other
			most = score
	return best


func _add(debtor: Villager, lender: Villager, what: String, days: int, world: RefCounted) -> void:
	var loan := {"debtor": debtor.id, "lender": lender.id, "what": what, "days": days}
	loan["since"] = _today(world)
	loans.append(loan)
	var words := {TOOL: "a tool", FOOD: "some food"}
	var names := [_first(debtor), words[what], _first(lender)]
	var who := [debtor.id, lender.id]
	world.happenings.tell("borrowed", "%s borrowed %s from %s" % names, who, world)


static func _first(villager: Villager) -> String:
	return villager.name.get_slice(" ", 0)


## Late in the evening, for homes with nothing to eat when the village has little.
func _lend_food(world: RefCounted) -> void:
	_give_food_back(world)
	if world.belongings.has_plenty(world):
		return
	var homes: Array = Light.homes(world)
	for house: Place in homes:
		if house.is_store or house.stock.get(FOOD, 0) > 0:
			continue
		var asker := _head_of(house, world)
		if asker == null or _owes(asker, FOOD):
			continue
		var lenders := []
		for other: Place in homes:
			if other != house and other.stock.get(FOOD, 0) >= BASKETS + KEEPS:
				var head := _head_of(other, world)
				if head != null:
					lenders.append(head)
		var lender := _who_lends(asker, lenders, world)
		if lender != null:
			world.stores.bring(house, world.entities[lender.house], FOOD, BASKETS, world)
			_add(asker, lender, FOOD, int(_rules["food_days"]), world)


func _give_food_back(world: RefCounted) -> void:
	for loan: Dictionary in loans.duplicate():
		var debtor := world.entities.get(loan["debtor"]) as Villager
		var lender := world.entities.get(loan["lender"]) as Villager
		if loan["what"] != FOOD or debtor == null or lender == null:
			continue
		var from := world.entities.get(debtor.house) as Place
		var to := world.entities.get(lender.house) as Place
		if from == null or to == null or from == to:
			loans.erase(loan)
		elif from.stock.get(FOOD, 0) >= BASKETS + KEEPS:
			world.stores.bring(to, from, FOOD, BASKETS, world)
			_paid(loan, debtor, lender, world)


## The oldest adult who lives there.
static func _head_of(house: Place, world: RefCounted) -> Villager:
	var best: Villager = null
	for villager: Villager in world.entities_of("villager"):
		if villager.house == house.id and world.routine.work.is_worker(villager):
			if best == null or villager.age > best.age:
				best = villager
	return best


## One day of it: the debtor does the lender's work, and the lender is free. For a lender who
## doesn't work any more, the debtor's day brings food to their home instead.
func _work_off(loan: Dictionary, workers: Array, world: RefCounted) -> bool:
	var debtor := world.entities.get(loan["debtor"]) as Villager
	var lender := world.entities.get(loan["lender"]) as Villager
	if debtor == null or lender == null or not _can_work(debtor, workers, world):
		return false
	var today := _today(world)
	if today == loan["since"]:
		return false
	if lender in workers:
		if not _can_work(lender, workers, world):
			return false
		debtor.job = lender.trade
		debtor.job_day = today
		lender.job = ""
		lender.job_day = today
		_off[lender.id] = today
	else:
		var house := world.entities.get(lender.house) as Place
		if house == null or not world.belongings.has_plenty(world):
			return false
		var store := Light.nearest_with(house, FOOD, BASKETS, world)
		if store != null and not house.is_store:
			world.stores.bring(house, store, FOOD, BASKETS, world)
	_days_worked[debtor.id] = _days_worked.get(debtor.id, 0) + 1
	loan["days"] -= 1
	if loan["days"] <= 0:
		_paid(loan, debtor, lender, world)
	return true


func _can_work(villager: Villager, workers: Array, world: RefCounted) -> bool:
	return (
		villager in workers
		and not villager.trade.is_empty()
		and not villager.has_fixed_job
		and villager.order.is_empty()
		and not world.ageing.stays_home(villager)
		and villager.needs.get("hunger", 100.0) >= HUNGRY
		and _days_worked.get(villager.id, 0) < _rules["most_days_a_season"]
	)


func _paid(loan: Dictionary, debtor: Villager, lender: Villager, world: RefCounted) -> void:
	loans.erase(loan)
	world.relationships.nudge(debtor, lender, "warm", 0.5)
	var line := "%s paid %s back" % [_first(debtor), _first(lender)]
	world.happenings.tell("paid_back", line, [debtor.id, lender.id], world)


## Debts end with either of the two. After two seasons, what's left is forgiven, or turns sour.
func _settle_old_ones(world: RefCounted) -> void:
	for loan: Dictionary in loans.duplicate():
		var debtor := world.entities.get(loan["debtor"]) as Villager
		var lender := world.entities.get(loan["lender"]) as Villager
		if debtor == null or lender == null:
			loans.erase(loan)
			continue
		if _today(world) - loan["since"] < _rules["forgiven_after_days"]:
			continue
		loans.erase(loan)
		var names := [_first(lender), _first(debtor)]
		var who := [debtor.id, lender.id]
		if world.relationships.score(debtor, lender) >= _rules["forgiven_from"]:
			var line := "%s let %s off the rest of a debt" % names
			world.happenings.tell("forgiven", line, who, world)
		else:
			world.feuds.add(lender, debtor, _rules["grudge"], world)
			var line := "%s never got back what %s owed" % names
			world.happenings.tell("debt_soured", line, who, world)


## For the inspector, like "owes Ana 2 days of work for a tool".
func texts(villager: Villager, world: RefCounted) -> Array:
	var found := []
	var words := {TOOL: "a tool", FOOD: "some food"}
	for loan in loans:
		var days := "%d day%s of work" % [loan["days"], "" if loan["days"] == 1 else "s"]
		if loan["debtor"] == villager.id and loan["lender"] in world.entities:
			var lender: Villager = world.entities[loan["lender"]]
			found.append("owes %s %s for %s" % [_first(lender), days, words[loan["what"]]])
		elif loan["lender"] == villager.id and loan["debtor"] in world.entities:
			var debtor: Villager = world.entities[loan["debtor"]]
			found.append("%s owes them %s for %s" % [_first(debtor), days, words[loan["what"]]])
	return found.slice(0, MOST_LINES)


func save_state() -> Dictionary:
	return {
		"loans": loans.duplicate(true),
		"worked": _days_worked.duplicate(),
		"season": _season,
		"off": _off.duplicate(),
	}


func load_state(saved: Dictionary) -> void:
	loans.clear()
	for loan: Dictionary in saved.get("loans", []):
		var whole := {"days": int(loan["days"]), "since": int(loan["since"])}
		loans.append(loan.merged(whole, true))
	_days_worked = _whole(saved.get("worked", {}))
	_season = int(saved.get("season", 0))
	_off = _whole(saved.get("off", {}))


static func _whole(numbers: Dictionary) -> Dictionary:
	var whole := {}
	for key: String in numbers:
		whole[key] = int(numbers[key])
	return whole
