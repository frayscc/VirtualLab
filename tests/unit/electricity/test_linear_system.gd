extends GutTest

func test_pivot_swap_and_known_solution() -> void:
	var matrix: Array[PackedFloat64Array] = [PackedFloat64Array([0.0, 1.0]), PackedFloat64Array([1.0, 1.0])]
	var result: Dictionary = DenseLinearSystem.solve(matrix, PackedFloat64Array([2.0, 3.0]))
	assert_eq(result["status"], "unique")
	assert_almost_eq(result["solution"][0], 1.0, 1e-12)
	assert_almost_eq(result["solution"][1], 2.0, 1e-12)
	assert_almost_eq(matrix[0][0], 0.0, 1e-12, "input matrix must not be mutated")

func test_rank_deficiency_preserves_determined_linear_combination() -> void:
	var matrix: Array[PackedFloat64Array] = [PackedFloat64Array([1.0, 1.0]), PackedFloat64Array([2.0, 2.0])]
	var result: Dictionary = DenseLinearSystem.solve(matrix, PackedFloat64Array([3.0, 6.0]))
	assert_eq(result["status"], "non_unique")
	assert_null(DenseLinearSystem.evaluate({0: 1.0}, result))
	assert_null(DenseLinearSystem.evaluate({1: 1.0}, result))
	assert_almost_eq(DenseLinearSystem.evaluate({0: 1.0, 1: 1.0}, result), 3.0, 1e-12)
	assert_null(DenseLinearSystem.evaluate({0: 1e-12}, result), "small unknown is still unknown")

func test_inconsistent_equations() -> void:
	var matrix: Array[PackedFloat64Array] = [PackedFloat64Array([1.0, 1.0]), PackedFloat64Array([2.0, 2.0])]
	assert_eq(DenseLinearSystem.solve(matrix, PackedFloat64Array([3.0, 7.0]))["status"], "inconsistent")

func test_scaling_and_small_conductance() -> void:
	var matrix: Array[PackedFloat64Array] = [PackedFloat64Array([1e-12, 0.0]), PackedFloat64Array([0.0, 1e9])]
	var result: Dictionary = DenseLinearSystem.solve(matrix, PackedFloat64Array([6e-12, 2e9]))
	assert_eq(result["status"], "unique")
	assert_almost_eq(result["solution"][0], 6.0, 1e-12)
	assert_almost_eq(result["solution"][1], 2.0, 1e-12)

func test_invalid_dimensions_and_nonfinite_data() -> void:
	var malformed: Array[PackedFloat64Array] = [PackedFloat64Array([1.0, 2.0])]
	assert_eq(DenseLinearSystem.solve(malformed, PackedFloat64Array([3.0]))["status"], "numerical_failure")
	var nonfinite: Array[PackedFloat64Array] = [PackedFloat64Array([NAN])]
	assert_eq(DenseLinearSystem.solve(nonfinite, PackedFloat64Array([3.0]))["status"], "numerical_failure")
	var matrix: Array[PackedFloat64Array] = [PackedFloat64Array([1.0])]
	assert_eq(DenseLinearSystem.solve(matrix, PackedFloat64Array([INF]))["status"], "numerical_failure")
