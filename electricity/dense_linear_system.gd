class_name DenseLinearSystem
extends RefCounted
## Scaled partial-pivot RREF. Nullspace retained so undetermined currents aren't invented.

const PIVOT_TOLERANCE: float = 1e-12

static func solve(matrix: Array[PackedFloat64Array], rhs: PackedFloat64Array) -> Dictionary:
	var count: int = rhs.size()
	if matrix.size() != count or count > 512:
		return {"status": "numerical_failure"}
	for i: int in range(count):
		if matrix[i].size() != count or not is_finite(rhs[i]):
			return {"status": "numerical_failure"}
		for number: float in matrix[i]:
			if not is_finite(number):
				return {"status": "numerical_failure"}
	var rows: Array[PackedFloat64Array] = []
	for i: int in range(count):
		var row: PackedFloat64Array = matrix[i].duplicate()
		var scale: float = 0.0
		for entry: float in row:
			scale = maxf(scale, absf(entry))
		row.append(rhs[i])
		if scale > 0.0:
			for j: int in range(count + 1):
				row[j] /= scale
		rows.append(row)
	var pivots: Array[int] = []
	var pivot_row: int = 0
	for column: int in range(count):
		var best: int = pivot_row
		var magnitude: float = 0.0
		for i: int in range(pivot_row, count):
			if absf(rows[i][column]) > magnitude:
				best = i
				magnitude = absf(rows[i][column])
		if magnitude <= PIVOT_TOLERANCE:
			continue
		var swap: PackedFloat64Array = rows[pivot_row]
		rows[pivot_row] = rows[best]
		rows[best] = swap
		var divisor: float = rows[pivot_row][column]
		for j: int in range(count + 1):
			rows[pivot_row][j] /= divisor
		for i: int in range(count):
			if i == pivot_row:
				continue
			var factor: float = rows[i][column]
			for j: int in range(count + 1):
				rows[i][j] -= factor * rows[pivot_row][j]
		pivots.append(column)
		pivot_row += 1
	for row: PackedFloat64Array in rows:
		for number: float in row:
			if not is_finite(number):
				return {"status": "numerical_failure"}
	for i: int in range(pivot_row, count):
		if absf(rows[i][count]) > 1e-9:
			return {"status": "inconsistent"}
	var solution: PackedFloat64Array = PackedFloat64Array()
	solution.resize(count)
	for i: int in range(pivots.size()):
		solution[pivots[i]] = rows[i][count]
	var basis: Array[PackedFloat64Array] = []
	for column: int in range(count):
		if pivots.has(column):
			continue
		var vector: PackedFloat64Array = PackedFloat64Array()
		vector.resize(count)
		vector[column] = 1.0
		for i: int in range(pivots.size()):
			vector[pivots[i]] = -rows[i][column]
		basis.append(vector)
	# Validate against the original equations, not just the reduced matrix.
	var residual: float = 0.0
	for i: int in range(count):
		var actual: float = 0.0
		var scale: float = absf(rhs[i])
		for j: int in range(count):
			var term: float = matrix[i][j] * solution[j]
			actual += term
			scale += absf(term)
		var error: float = absf(actual - rhs[i])
		if not is_finite(error) or error > 1e-8 * maxf(1.0, scale):
			return {"status": "numerical_failure"}
		residual = maxf(residual, error)
	return {"status": "unique" if basis.is_empty() else "non_unique", "solution": solution, "basis": basis, "residual": residual}

static func evaluate(coefficients: Dictionary, solved: Dictionary) -> Variant:
	var solution: PackedFloat64Array = solved["solution"]
	for vector: PackedFloat64Array in solved["basis"]:
		var dot: float = 0.0
		var norm: float = 0.0
		for index: int in coefficients:
			dot += float(coefficients[index]) * vector[index]
			norm += absf(float(coefficients[index]) * vector[index])
		if norm > 0.0 and absf(dot) > 1e-10 * norm:
			return null
	var value: float = 0.0
	for index: int in coefficients:
		value += float(coefficients[index]) * solution[index]
	if not is_finite(value):
		return null
	return value
