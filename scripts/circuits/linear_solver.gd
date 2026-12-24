class_name LinearSolver
extends RefCounted
## Dense Gaussian elimination with partial (row) pivoting on an augmented matrix.
## Rows are PackedFloat64Array so that row swaps are O(1).

const PIVOT_EPS := 1e-18


## Solves the n x (n+1) augmented system in place.
## Returns the solution, or an empty array when the matrix is singular.
static func solve(m: Array, n: int) -> PackedFloat64Array:
	for col in n:
		var piv := col
		var best := absf(m[col][col])
		for rr in range(col + 1, n):
			var cand := absf(m[rr][col])
			if cand > best:
				best = cand
				piv = rr
		if best < PIVOT_EPS or is_nan(best):
			return PackedFloat64Array()
		if piv != col:
			var tmp = m[col]
			m[col] = m[piv]
			m[piv] = tmp
		var prow: PackedFloat64Array = m[col]
		var inv := 1.0 / prow[col]
		for rr in range(col + 1, n):
			var row: PackedFloat64Array = m[rr]
			var f := row[col]
			if f == 0.0:
				continue
			f *= inv
			for k in range(col + 1, n + 1):
				var pk := prow[k]
				if pk != 0.0:
					row[k] -= f * pk
			row[col] = 0.0
			m[rr] = row
	var out := PackedFloat64Array()
	out.resize(n)
	for ri in range(n - 1, -1, -1):
		var row: PackedFloat64Array = m[ri]
		var s := row[n]
		for k in range(ri + 1, n):
			s -= row[k] * out[k]
		out[ri] = s / row[ri]
		if is_nan(out[ri]) or is_inf(out[ri]):
			return PackedFloat64Array()
	return out


static func zeros(n: int) -> Array:
	var m := []
	m.resize(n)
	for k in n:
		var row := PackedFloat64Array()
		row.resize(n + 1)
		m[k] = row
	return m


static func copy(m: Array) -> Array:
	var out := []
	out.resize(m.size())
	for k in m.size():
		out[k] = (m[k] as PackedFloat64Array).duplicate()
	return out
