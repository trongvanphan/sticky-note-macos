# Vocabulary

The words for talking about structure. Use them exactly, so that every suggestion means the same thing.

- **Module**: anything with an interface and an implementation, whatever its size: a function, a type, a file, a target.
  Not "component" or "service".
- **Interface**: everything a caller has to know to use a module correctly. The types, and also the order of calls, what
  can fail, what must be set up, and how fast it is. Not only a Swift `protocol` or the public methods.
- **Implementation**: what is inside a module.
- **Depth**: how much behaviour a caller or a test gets for each piece of interface they have to learn. **Deep**: a lot of
  behaviour behind a small interface. **Shallow**: an interface nearly as complex as the implementation. It is not a ratio
  of lines, which would reward padding.
- **Seam**: a place where behaviour can be changed without editing there; where the interface of a module lives.
- **Adapter**: a concrete thing that fills a seam, named for its role.
- **Leverage**: what callers get from depth. One implementation pays back at every call and in every test.
- **Locality**: what maintainers get from depth. A change, a bug and its test are in one place.

## Principles

- **The deletion test.** Imagine the module gone. If the complexity goes with it, it only passed things through. If
  it comes back in every caller, the module earned its place.
- **The interface is the test surface.** Callers and tests use the same seam. A test that has to reach past it says that the
  module has the wrong shape.
- **One adapter is a guess, two are a seam.** No `protocol` for a single type. The second adapter is often the
  pretend one in a test.
- **Accept dependencies, return results.** A function that takes the date, the calendar or the folder, and returns what
  should happen, needs no window and no waiting to be tested.
- A deep module may have seams inside, for its own tests. They do not show in its interface.

## Dependencies

What a module depends on decides how the deeper one is tested.

| Category | Here | How |
|---|---|---|
| **In-process** | Markdown, dates, geometry, search | Merge and test through the new interface. No adapter |
| **Local stand-in** | the notes folder | Tests use a temporary folder. The seam stays inside |
| **System** | notifications, microphone, pasteboard, displays | A small seam, with a pretend adapter in the tests |

**Replace, do not layer.** When tests at the interface of the deeper module exist, delete those of the shallow
modules it swallowed. A test that changes when only the implementation changes was testing past the interface.

## Design it twice

The first idea is seldom the best. For a candidate whose interface could take very different shapes:

1. Write down the constraints, the dependencies with their category, and a small sketch that makes them concrete.
2. Start three agents at once that only read and write no code. Give each the same facts and this vocabulary, and a different goal:
   *the smallest interface, one to three entry points*; *the most common caller, for whom the default is trivial*; *the
   most room for what the glossary and `features.md` § Not built may bring*.
3. Each returns the interface with its rules and failures, an example of a caller, what is hidden, and where it is weak.
4. Compare depth, locality and the place of the seam. Recommend one, or a mix, and say why.
