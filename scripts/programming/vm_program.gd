class_name VmProgram
extends RefCounted
## Compiled program: a flat stack-machine instruction list.

enum Op {
	NOP, CONST, LOADL, STOREL, LOADG, STOREG, POP, DUP, DUP2,
	ADD, SUB, MUL, DIVI, DIVF, MODI, LT, GT, LE, GE, EQ, NE,
	BAND, BOR, BXOR, SHL, SHR, NEG, NOT, BNOT, WRAP,
	JMP, JZ, JNZ, INCL, INCG, CALL, RET, RETV, NATIVE, METHOD, PROP,
	AIDX, ASTORE, NEWARR, STR2ARR, MKLIST, TOSTR, CHR, BUF2STR, NEWOBJ,
	LOOPEND, HALT,
	# dynamic (MicroPython) operations
	DBIN, DUN, DCMP, DIN, DCALL, DATTR, DINDEX, DSETINDEX, DMAP, DITER, DNEXT,
	TRY, ENDTRY, RAISE, JZP, JNZP, SWAP,
}

var ops := PackedInt32Array()
var a := PackedInt32Array()
var b := PackedInt32Array()
var lines := PackedInt32Array()
var consts: Array = []
var natives: PackedStringArray = []
var functions: Array[Dictionary] = []    ## {name, entry, params, locals, ret}
var globals: PackedStringArray = []
var global_types := PackedInt32Array()
var language := "arduino"
var file := ""
var ram_bytes := 0
var flash_bytes := 0
var entry := 0


func emit(op: int, pa := 0, pb := 0, line := 0) -> int:
	ops.append(op)
	a.append(pa)
	b.append(pb)
	lines.append(line)
	return ops.size() - 1


func here() -> int:
	return ops.size()


func patch(at: int, target := -1) -> void:
	a[at] = target if target >= 0 else ops.size()


func const_index(v: Variant) -> int:
	for k in consts.size():
		if typeof(consts[k]) == typeof(v) and consts[k] == v:
			return k
	consts.append(v)
	return consts.size() - 1


func native_index(nm: String) -> int:
	var k := natives.find(nm)
	if k < 0:
		natives.append(nm)
		k = natives.size() - 1
	return k


func disassemble() -> String:
	var out := PackedStringArray()
	for k in ops.size():
		out.append("%4d  L%-4d %-8s %d %d" % [k, lines[k], Op.keys()[ops[k]], a[k], b[k]])
	return "\n".join(out)
