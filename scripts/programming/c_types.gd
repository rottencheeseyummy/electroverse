class_name CT
extends RefCounted
## Static types of the Arduino C++ subset, encoded in one int: the base type in
## the low 8 bits, the element type or library class index above it.

enum { VOID, BOOL, CHAR, U8, I16, U16, I32, U32, F32, STR, CSTR, OBJ, ARR, FUNC, DYN }

const NAMES := ["void", "bool", "char", "byte", "int", "unsigned int", "long", "unsigned long", "float", "String", "const char*", "object", "array", "function", "dynamic"]


static func base(t: int) -> int:
	return t & 0xFF


static func sub(t: int) -> int:
	return t >> 8


static func arr(elem: int) -> int:
	return ARR | (elem << 8)


static func obj(cls_index: int) -> int:
	return OBJ | (cls_index << 8)


static func is_int(t: int) -> bool:
	return t >= BOOL and t <= U32


static func is_num(t: int) -> bool:
	return t >= BOOL and t <= F32


static func size_of(t: int) -> int:
	match base(t):
		BOOL, CHAR, U8: return 1
		I16, U16: return 2
		I32, U32, F32: return 4
		STR: return 6
		CSTR: return 2
		OBJ: return 16
	return 0


static func label(t: int) -> String:
	if base(t) == ARR:
		return label(sub(t)) + "[]"
	if base(t) == OBJ:
		return ArduinoLib.CLASS_NAMES[sub(t)] if sub(t) < ArduinoLib.CLASS_NAMES.size() else "object"
	return NAMES[base(t)]


## Converts a value to the storage type, including two's complement wrap.
static func wrap(v: Variant, t: int) -> Variant:
	match t:
		F32:
			return float(v)
		BOOL:
			return 1 if v else 0
	var iv := int(v)
	match t:
		CHAR: return ((iv + 128) & 0xFF) - 128
		U8: return iv & 0xFF
		I16: return ((iv + 0x8000) & 0xFFFF) - 0x8000
		U16: return iv & 0xFFFF
		I32: return ((iv + 0x80000000) & 0xFFFFFFFF) - 0x80000000
		U32: return iv & 0xFFFFFFFF
	return v
