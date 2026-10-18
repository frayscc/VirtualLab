class_name ExperimentHistory
extends RefCounted
## Snapshots at completed gestures/edits. Bounded history; no visual Node references.
const LIMIT: int = 60
var entries: Array[Dictionary] = []
var cursor: int = -1

func record(document: Dictionary) -> void:
	if cursor >= 0 and ExperimentDocument.fingerprint(entries[cursor]) == ExperimentDocument.fingerprint(document):
		return
	entries.resize(cursor + 1)
	entries.append(document.duplicate(true))
	if entries.size() > LIMIT:
		entries.pop_front()
	cursor = entries.size() - 1

func step(direction: int) -> Dictionary:
	var next: int = cursor + direction
	if next < 0 or next >= entries.size():
		return {}
	cursor = next
	return entries[cursor].duplicate(true)
