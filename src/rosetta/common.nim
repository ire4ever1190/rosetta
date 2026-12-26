import pkg/casserole
import std/[tables]

export casserole, tables

type
  IR* {.cased.} = object
    case
    of String:
      val: string
    of Bool:
      val: bool
    of Int:
      val: int
    of Float:
      val: float
    of Struct:
      fields: Table[string, IR]
    of Table: ## Object that can have any type as the key
      fields: Table[IR, IR]
    of Seq:
     items: seq[IR]
    of Nil: discard
    of Void: discard

  Middleware* = object
    fromIR*: proc (inp: IR): IR ## Function to apply when converting from IR
    toIR*: proc (inp: IR): IR ## Middleware to apply when converting to IR

  Converter*[T] = object
    convertFrom*: proc (inp: T): IR
    convertTo*: proc (inp: IR): T

  SomeTable*[K, V] = Table[K, V] | OrderedTable[K, V]


template apply*(middlewares: seq[Middleware]) {.pragma.}
  ## Applys a function to restructure the IR. Can be used
  ## to rename fields, drop fields, perform validation

template convert*[T](conv: Converter[T]) {.pragma.}
  ## Used to override how a value gets converted into [IR].
  ## Otherwise it just uses the [toIR] and [fromIR] functions
