extends Translation
## Keep simulation identifiers, messages and save bytes in their source language.
## Godot translates Controls automatically. World labels and the map use tr().
const CATALOG = "res://i18n/en.json"
const LIMIT := 1024
var _exact := {}
var _patterns := {}
var _cache := {}
var _terms := RegEx.new()

func _init() -> void:
	locale = "en"
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if not catalog is Dictionary:
		push_error("Missing or invalid English catalogue")
		return
	var slots := RegEx.create_from_string("%(?:[0-9.]*[dfs]|%)")
	var terms: Array[String] = []
	for source: String in catalog:
		var target: String = catalog[source]
		_exact[source] = target
		if slots.search(source):
			_add_pattern(source, target, slots)
		elif source == source.strip_edges() and not "\n" in source and source.length() >= 2:
			terms.append(source)
	# Composed item lists, names and short labels can share the same terms.
	# Longest first prevents splitting e.g. 'Holzrahmen' into shorter words.
	terms.sort_custom(func(a,b): return a.length()>b.length())
	for i in terms.size(): terms[i] = _escape(terms[i])
	_terms.compile("(?<!\\p{L})(?:" + "|".join(terms) + ")(?!\\p{L})")

func _escape(value: String) -> String:
	return "\\Q" + value + "\\E"

func _add_pattern(source: String, target: String, slots: RegEx) -> void:
	# Dynamic messages arrive after formatting. Preserve the digits as printed
	# (including leading zeros and decimal separators) and translate arguments.
	var expr := "^"
	var pos := 0
	var count := 0
	for slot in slots.search_all(source):
		expr += _escape(source.substr(pos, slot.get_start()-pos))
		var code: String = slot.get_string()
		if code == "%%":
			expr += "%"
		else:
			expr += "(.+?)" if code == "%s" else "(-?[0-9]+(?:[.,][0-9]+)?)"
			count += 1
		pos = slot.get_end()
	expr += _escape(source.substr(pos)) + "$"
	if count == 0: return
	var first := source.left(1)
	if first == "%": first = "*"
	if not _patterns.has(first): _patterns[first] = []
	var fmt := slots.sub(target.replace("%%","@percent@"),"%s",true).replace("@percent@","%%")
	_patterns[first].append([RegEx.create_from_string(expr),fmt])

func _compose(raw: String, depth: int) -> String:
	if _exact.has(raw): return _exact[raw]
	if raw.is_empty() or depth > 3 or raw.is_valid_float(): return raw
	for group in [raw.left(1),"*"]:
		for pair in _patterns.get(group,[]):
			var found: RegExMatch = pair[0].search(raw)
			if not found: continue
			var args := []
			for i in range(1,found.get_group_count()+1):
				args.append(_compose(found.get_string(i),depth+1))
			return pair[1] % args
	var result := ""
	var start := 0
	for part in _terms.search_all(raw):
		result += raw.substr(start,part.get_start()-start) + _exact[part.get_string()]
		start = part.get_end()
	return result + raw.substr(start)

func _get_message(src_message: StringName, _context: StringName) -> StringName:
	var raw := String(src_message)
	if _exact.has(raw): return StringName(_exact[raw])
	if not _cache.has(raw):
		if _cache.size() >= LIMIT: _cache.clear()
		_cache[raw] = StringName(_compose(raw,0))
	return _cache[raw]
