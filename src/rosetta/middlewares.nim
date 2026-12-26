## Contains builtin middlewares and converters

import std/[times, sugar, strtabs]
import ./[common, converters]

const
  iso8601* = "yyyy-MM-dd'T'HH:mm:sszzz" ## ISO-8601 format string for `std/times`

proc withFormat*(format: static[string]): Converter[DateTime] =
  ## Will make a date get read/written using a certain format
  proc convertFrom(inp: DateTime): IR =
    %& inp.format(format)

  proc convertTo(inp: IR): DateTime =
    case inp
    of String(val):
      val.parse(format)
    else:
      raise (ref ValueError)(msg: "Expected string")

  return Converter[DateTime](
    convertFrom: convertFrom,
    convertTo: convertTo
  )

proc dropIf*[T](filter: proc (inp: T): bool): Middleware =
  ## Middleware that drops a field if `filter` returns true
  proc toIR(inp: IR): IR =
    if filter(inp.to(T)):
      IR.Void()
    else:
      inp

  Middleware(
    toIR: toIR,
    fromIR: nil
  )

proc rename*(inMapper: string -> string, outMapper: string -> string): Middleware =
  ## Renames fields according to the mappers.
  ## - `inMapper` runs before converting the object to a Nim type
  ## - `outMapper` runs after converting Nim type to [IR]
  proc toIR(inp: IR): IR =
    case inp
    of Struct(vals):
      var output = initTable[string, IR]()
      for key, value in vals:
        output[outMapper(key)] = value
      IR.Struct(output)
    else:
      raise (ref ValueError)(msg: "Expected a struct")

  proc fromIR(inp: IR): IR =
    case inp
    of Struct(vals):
      var output = initTable[string, IR]()
      for key, value in vals:
        output[inMapper(key)] = value
      IR.Struct(output)
    else:
      raise (ref ValueError)(msg: "Expected a struct")

  Middleware(
    toIR: toIR,
    fromIR: fromIR
  )

proc rename*(mapping: openArray[(string, string)]): Middleware =
  ## Renames fields accordng to a `nim <-> IR` mapping
  let mapping = @mapping
  proc inMapper(inp: string): string =
    for (newKey, expected) in mapping:
      if inp == expected:
        return newKey
    inp

  proc outMapper(inp: string): string =
    for (expected, newKey) in mapping:
      if inp == expected:
        return newKey
    inp

  rename(inMapper, outMapper)

proc useType*(): Middleware =
  ## Returns a middleware that allows maps any field named `kind` to `type`
  rename({"kind": "type"})
