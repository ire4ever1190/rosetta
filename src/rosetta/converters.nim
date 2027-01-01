## This module contains all the built in converters.
## These are used to convert native Nim types to/from [IR]

import pkg/casserole
import std/[tables, json, macros, options, strformat, jsonutils {.all.}]
import ./common


# All container types are predeclared
proc toIR*(inp: JsonNode): IR {.gcsafe.}
proc toIR*[K, V](inp: SomeTable[K, V]): IR {.gcsafe.}
proc toIR*[V](inp: SomeTable[string, V]): IR {.gcsafe.}
proc toIR*[T](inp: seq[T]): IR {.gcsafe.}
proc toIR*(inp: object): IR {.gcsafe.}
proc toIR*[T](inp: Option[T]): IR {.gcsafe.}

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
    # First converter, using any custom converter applied
    var val = when value.hasCustomPragma(convert):
        {.gcsafe.}: # Happens at compile time
          const conv = value.getCustomPragmaVal(convert).conv.convertFrom
          conv(value)
      else:
        value.toIR()
    # Now run any middlewares attached
    when value.hasCustomPragma(apply):
      let middlewares: seq[Middleware] = value.getCustomPragmaVal(apply)
      for middleware in middlewares:
        if middleware.toIR != nil:
          {.gcsafe.}:
            val = middleware.toIR(val)

    # Throw out voids early
    if Void ?== val:
      discard
    else:
      res[field] = val

  result =  IR.Struct(res)

  # Now run any middlewares that apply to the whole struct
  when inp.hasCustomPragma(apply):
    let middlewares: seq[Middleware] = inp.getCustomPragmaVal(apply)
    for middleware in middlewares:
      if middleware.toIR != nil:
        {.gcsafe.}:
          result = middleware.toIR(result)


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

proc toIR*[T](inp: Option[T]): IR =
  if Some(val) ?== inp:
    return val.toIR()
  else:
    IR.Void()

proc `%&`*(inp: auto): IR =
  toIR(inp)

# Now all the functions to convert from IR

# Container types need to be predeclared so they can contain each other
proc fromIR*(inp: IR, res: out JsonNode) {.gcsafe.}
proc fromIR*[K, V](inp: IR, res: out SomeTable[K, V]) {.gcsafe.}
proc fromIR*[V](inp: IR, res: out SomeTable[string, V]) {.gcsafe.}
proc fromIR*[T](inp: IR, res: out seq[T]) {.gcsafe.}
proc fromIR*(inp: IR, res: out object) {.gcsafe.}
proc fromIR*[T](inp: IR, res: out Option[T]) {.gcsafe.}

proc fromIR*(inp: IR, str: out string) =
  case inp
  of String(val):
    str = val
  else:
    raise (ref ValueError)(msg: fmt"Expected string, got {inp.currentBranch()}")

proc fromIR*(inp: IR, res: out float) =
  case inp
  of Float(val):
    res = val
  else:
    raise (ref ValueError)(msg: "Expected float")

proc fromIR*(inp: IR, res: out bool) =
  case inp
  of Bool(val):
    res = val
  else:
    raise (ref ValueError)(msg: "Expected bool")

proc fromIR*(inp: IR, res: out int) =
  case inp
  of Int(val):
    res = val
  else:
    raise (ref ValueError)(msg: "Expected int")

proc fromIR*[T](inp: IR, res: out Option[T]) =
  case inp
  of Nil():
    res = none(T)
  of Void():
    res = none(T)
  else:
    var val: T
    inp.fromIR(val)
    res = some val

proc fromIR*[T](inp: IR, res: out seq[T]) =
  case inp
  of Seq(seqValues):
    res = newSeq[T](seqValues.len)
    for i, item in seqValues:
      item.fromIR(res[i])
  else:
    raise (ref ValueError)(msg: "Expected sequence")

proc fromIR*[K, V](inp: IR, res: out SomeTable[K, V]) =
  case inp.kind
  of Table:
    res = default(typeof(res))
    for key, value in inp.table[0]:
      var convertedKey: K
      var convertedValue: V
      key.fromIR(convertedKey)
      value.fromIR(convertedValue)
      res[convertedKey] = convertedValue
  else:
    raise (ref ValueError)(msg: "Expected table")

proc fromIR*[V](inp: IR, res: out SomeTable[string, V]) =
  case inp
  of Struct(structFields):
    res = default(typeof(res))
    for key, value in structFields:
      var convertedValue: V
      value.fromIR(convertedValue)
      res[key] = convertedValue
  else:
    raise (ref ValueError)(msg: "Expected struct")

proc structFromIR(structFields: Table[string, IR], res: out object, ignore: static[seq[string]]) =
  ## Reads a struct from IR. Doesn't assign fields that are in the `ignore` list
  for field, value in res.fieldPairs():
    # Get the value. We use void to handle missing keys. Converters
    # can choose to throw or parse (e.g. optionals)
    var irVal = structFields.getOrDefault(field, IR.Void())

    # Apply the middlewares
    # Now run any middlewares attached
    when value.hasCustomPragma(apply):
      let middlewares = value.getCustomPragmaVal(apply)
      for middleware in middlewares:
        if middleware.fromIR != nil:
          {.gcsafe.}:
            irVal = middleware.fromIR(irVal)

    # Now convert the value into the type
    when value.hasCustomPragma(convert):
      {.gcsafe.}: # Happens at compile time
        const conv = value.getCustomPragmaVal(convert).conv.convertTo
        value = conv(irVal)
    else:
      # Only assignment is mutable, Nim bug
      var v = value
      irVal.fromIR(v)
      value = v

macro initCaseObjectInternal(T: typedesc, fun: untyped): untyped =
  ## does the minimum to construct a valid case object, only initializing
  ## the discriminant fields. Adapted from `std/jsonutils`
  var a = T.getTypeImpl
  doAssert a.kind == nnkBracketExpr
  let sym = a[1]
  let t = sym.getTypeImpl
  var t2: NimNode
  case t.kind
  of nnkObjectTy: t2 = t[2]
  of nnkRefTy: t2 = t[0].getTypeImpl[2]
  else: raiseAssert $t.kind # xxx `nnkPtrTy` could be handled too
  doAssert t2.kind == nnkRecList
  result = newTree(nnkObjConstr)
  result.add T
  for ti in t2:
    if ti.kind == nnkRecCase:
      let key = ti[0][0]
      let typ = ti[0][1]
      let key2 = key.strVal
      let val = quote do:
        `fun`(`key2`, `T`.`key`)
      result.add newTree(nnkExprColonExpr, key, val)

proc fromIR*(inp: IR, res: out object) =
  # Now run any middlewares that apply to the whole struct
  var inp = inp
  type T = typeof res
  when T.hasCustomPragma(apply):
    let middlewares: seq[Middleware] = T.getCustomPragmaVal(apply)
    for middleware in middlewares:
      if middleware.fromIR != nil:
        {.gcsafe.}:
          inp = middleware.fromIR(inp)

  case inp
  of Struct(structFields):
    const discFields = getDiscriminants(typeof(res))
    when discFields.len == 0:
      res = default(typeof(res))
      structFromIr(structFields, res, discFields)
    else:
      # We need to initialise the discriminats first
      template fun(key: string, field: untyped): untyped =
        let irVal = structFields[key]
        when field.hasCustomPragma(convert):
          {.gcsafe.}: # Happens at compile time
            const conv = field.getCustomPragmaVal(convert).conv.convertTo
            conv(irVal)
        else:
          # Only assignment is mutable, Nim bug
          var v: field
          irVal.fromIR(v)
          v
      res = initCaseObjectInternal(typeof(res), fun)
      structFromIR(structFields, res, discFields)

  else:
    raise (ref ValueError)(msg: "Expected struct")

proc fromIR*(inp: IR, res: out JsonNode) =
  case inp
  of String(val):
    res = newJString(val)
  of Bool(val):
    res = newJBool(val)
  of Int(val):
    res = newJInt(val)
  of Float(val):
    res = newJFloat(val)
  of Struct(structFields):
    res = newJObject()
    for key, value in structFields:
      var convertedValue: JsonNode
      value.fromIR(convertedValue)
      res[key] = convertedValue
  of Table:
    res = newJObject()
    for key, value in inp.table[0]:
      if Void() ?== value:
        continue
      var convertedKey: string
      key.fromIR(convertedKey)
      var convertedValue: JsonNode
      value.fromIR(convertedValue)
      res[convertedKey] = convertedValue
  of Seq(seqValues):
    res = newJArray()
    for item in seqValues:
      if Void() ?== item:
        continue
      var convertedValue: JsonNode
      item.fromIR(convertedValue)
      res.add(convertedValue)
  of Nil:
    res = newJNull()
  of Void:
    raise (ref ValueError)(msg: "Shouldn't have got here...")

proc to*[T](ir: IR, typ: typedesc[T]): T =
  ## Helper to convert form [IR] into `typ` (Just like `to` in `std/json`)
  ir.fromIR(result)
