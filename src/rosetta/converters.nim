## This module contains all the built in converters.
## These are used to convert native Nim types to/from [IR]

import pkg/casserole
import std/[tables, json, macros]
import ./common


# All container types are predeclared
proc toIR*(inp: JsonNode): IR {.gcsafe.}
proc toIR*[K, V](inp: SomeTable[K, V]): IR {.gcsafe.}
proc toIR*[V](inp: SomeTable[string, V]): IR {.gcsafe.}
proc toIR*[T](inp: seq[T]): IR {.gcsafe.}
proc toIR*(inp: object): IR {.gcsafe.}

proc toIR*(inp: string): IR =
  IR.String(inp)

proc toIR*(inp: float): IR =
  IR.Float(inp)

proc toIR*(inp: bool): IR =
  IR.Bool(inp)

proc toIR*(inp: int): IR =
  IR.Int(inp)

proc toIR*[T](inp: seq[T]): IR =
  var res = newSeqOfCap[IR](inp.len)
  for v in inp:
    res &= v.toIR()
  IR.Seq(res)

proc toIR*[K, V](inp: SomeTable[K, V]): IR =
  var res = initTable[IR, IR](inp.len)
  for (key, value) in inp:
    res[key.toIR()] = value.toIR()
  IR.Table(res)

proc toIR*[V](inp: SomeTable[string, V]): IR =
  var res = initTable[string, IR](inp.len)
  for key, value in inp:
    res[key] = value.toIR()
  IR.Struct(res)

proc toIR*(inp: object): IR =
  var res = initTable[string, IR]()
  for field, value in inp.fieldPairs():
    when value.hasCustomPragma(convert):
      {.gcsafe.}: # Happens at compile time
        const conv = value.getCustomPragmaVal(convert).conv.convertFrom
        res[field] = conv(value)
    else:
      res[field] = value.toIR()
  IR.Struct(res)

proc toIR*(inp: JsonNode): IR =
  case inp
  of JString(val):
    val.toIR()
  of JNull():
    IR.Nil()
  of JArray(val):
    val.toIR()
  of JBool(val):
    val.toIR()
  of JInt(val):
    val.toIR()
  of JFloat(val):
    val.toIR()
  of JObject(val):
    val.toIR()

proc fromIR*(inp: IR, str: out string) =
  case inp
  of String(val):
    str = val
  else:
    raise (ref ValueError)(msg: "Expectd string")

proc `%&`*(inp: auto): IR =
  toIR(inp)
