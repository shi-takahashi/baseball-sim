extends RefCounted

var differences: Array[String] = []


func compare(path: String, expected, actual) -> void:
	if expected is Dictionary and actual is Dictionary:
		for key in expected:
			var child := str(key) if path.is_empty() else path + "." + str(key)
			if actual.has(key):
				compare(child, expected[key], actual[key])
			else:
				_diff(child, expected[key], "<missing>")
		for key in actual:
			if not expected.has(key):
				_diff(path + "." + str(key), "<missing>", actual[key])
	elif expected is Array and actual is Array:
		if expected.size() != actual.size():
			_diff(path + ".size", expected.size(), actual.size())
		for i in mini(expected.size(), actual.size()):
			compare("%s[%d]" % [path, i], expected[i], actual[i])
	elif (expected is float or expected is int) and (actual is float or actual is int):
		if absf(expected - actual) > 0.000001:
			_diff(path, expected, actual)
	elif typeof(expected) != typeof(actual) or expected != actual:
		_diff(path, expected, actual)


func _diff(path: String, expected, actual) -> void:
	differences.append("%s expected=%s actual=%s" % [path, expected, actual])
