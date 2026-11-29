extends Node
## Object Pool tối ưu hiệu năng iOS: tái sử dụng hiệu ứng hạt (VFX), số sát thương nổi và đạn kỹ năng để tránh cấp phát/hủy node liên tục gây giật khung hình.

var _pools: Dictionary = {} # pool_key -> Array[Node]
var _active: Array[Node] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _exit_tree() -> void:
	_active.clear()
	_pools.clear()

func prewarm(pool_key: String, factory: Callable, count: int) -> void:
	if not _pools.has(pool_key):
		_pools[pool_key] = []
	var bucket: Array = _pools[pool_key]
	while bucket.size() < count:
		var inst: Node = factory.call()
		if inst:
			inst.set_meta("pool_key", pool_key)
			_deactivate_node(inst)
			add_child(inst)
			bucket.append(inst)

func acquire(pool_key: String, factory: Callable, parent_node: Node) -> Node:
	if not _pools.has(pool_key):
		_pools[pool_key] = []
	var bucket: Array = _pools[pool_key]
	var inst: Node = null
	while bucket.size() > 0 and inst == null:
		var candidate = bucket.pop_back()
		if is_instance_valid(candidate):
			inst = candidate

	if inst == null:
		inst = factory.call()
		inst.set_meta("pool_key", pool_key)
		add_child(inst)

	if inst.get_parent() != parent_node and is_instance_valid(parent_node):
		inst.reparent(parent_node, false)

	_activate_node(inst)
	if not _active.has(inst):
		_active.append(inst)
	return inst

func release(inst: Node) -> void:
	if not is_instance_valid(inst):
		return
	_active.erase(inst)
	var key := String(inst.get_meta("pool_key", ""))
	if key == "":
		inst.queue_free()
		return
	_deactivate_node(inst)
	if inst.get_parent() != self:
		inst.reparent(self, false)
	if not _pools.has(key):
		_pools[key] = []
	if not _pools[key].has(inst):
		_pools[key].append(inst)

func reclaim_all_active() -> void:
	var copy := _active.duplicate()
	for node in copy:
		if is_instance_valid(node):
			release(node)
	_active.clear()

func get_pool_stats() -> Dictionary:
	var idle_total := 0
	for k in _pools.keys():
		idle_total += (_pools[k] as Array).size()
	return {
		"active_count": _active.size(),
		"idle_count": idle_total,
		"pool_types": _pools.size(),
	}

func _activate_node(n: Node) -> void:
	n.process_mode = Node.PROCESS_MODE_INHERIT
	if n is Node3D:
		(n as Node3D).visible = true
	elif n is CanvasItem:
		(n as CanvasItem).visible = true

func _deactivate_node(n: Node) -> void:
	n.process_mode = Node.PROCESS_MODE_DISABLED
	if n is Node3D:
		(n as Node3D).visible = false
	elif n is CanvasItem:
		(n as CanvasItem).visible = false
