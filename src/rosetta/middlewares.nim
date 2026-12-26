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

template renamer*(mapping: seq[(string, string)]): Middleware =
  ## Renames fields
  Middleware()
