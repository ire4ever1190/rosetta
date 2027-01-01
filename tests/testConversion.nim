# This is just an example to get you started. You may wish to put all of your
# tests into a single file, or separate them into multiple `test1`, `test2`
# etc. files (better names are recommended, just make sure the name starts with
# the letter 't').
#
# To run these tests, simply execute `nimble test`.

import std/[unittest, json, times, options, sugar]

import rosetta

template roundTrip[T](inp: T, expected: JsonNode) =
  ## Tests that a type gets converted correctly and can round trip
  ## back into itself
  check %&inp == %&expected
  check to(%& inp, T) == inp

suite "Primitives":
  test "Can convert basic object":
    type
      Person = object
        name: string
    roundTrip Person(name: "hello"), %* {
      "name": "hello"
    }

  test "Options allow for missing fields":
    type
      Data = object
        val: Option[string]
    # When missing, its dropped
    roundTrip(
      Data(val: none(string)),
      %* {}
    )
    # When exists, is kept
    roundTrip(
      Data(val: some "hello"),
      %* {"val": "hello"}
    )

  test "Can handle case objects":
    type
      Foo = object
        case hasValue: bool
        of true:
          val: int
        of false: discard
    proc `==`(a, b: Foo): bool =
      (a.hasValue and b.hasValue and a.val == b.val) or not (a.hasValue or b.hasValue)
    roundTrip(Foo(hasValue: true, val: 1), %* {"hasValue": true, "val": 1})
    roundTrip(Foo(hasValue: false), %* {"hasValue": false})

suite "Converters":
  test "Can apply custom converter to a field":
    proc fromStringBool(inp: bool): IR =
      %& (if inp: "yes" else: "no")
    proc toStringBool(inp: IR): bool =
      case inp
      of String(val):
        val == "yes"
      else:
        raise (ref ValueError)(msg: "Expected string")

    const conv = Converter[bool](convertFrom: fromStringBool, convertTo: toStringBool)

    type
      Form = object
        ticked {.convert(conv).}: bool

    roundTrip Form(ticked: true), %* {"ticked": "yes"}

  test "Date converter":
    type
      Data = object
        lastUpdated {.convert(withFormat(iso8601)).}: DateTime

    let data = Data(lastUpdated: dateTime(2017, mMar, 30, zone = utc()))
    roundTrip data, %* {"lastUpdated": "2017-03-30T00:00:00Z"}

suite "Middleware":
  test "Applied at field level":
    type
      Foo = object
        opt {.apply(@[dropIf[string](f => f != "test")]).}: string
    check %&Foo(opt: "hello") == %& %* {}
    roundTrip Foo(opt: "test"), %* {"opt": "test"}

  test "Applied at proc level":
    type
      Foo {.apply(@[useType()]).}= object
        kind: string

    roundTrip Foo(kind: "push"), %* {"type": "push"}
