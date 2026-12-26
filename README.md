# performer

Use this package when you have notes and an instrument from instrument and want them played: the notes turned into what hands do, moment by moment, on the instrument's strings.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/performer", branch: "main")`
- `.product(name: "Performer", package: "performer")`
- `.product(name: "Performer Stage", package: "performer")`, which needs `traits: ["Stage"]` on the `.package` line

Module `Async` here has the same name as the one of vapor/core; to use both, write:

`.product(name: "Async", package: "core", moduleAliases: ["Async": "VaporAsync"])`

Module `Either` here has the same name as the one of pointfreeco/swift-prelude; to use both, write:

`.product(name: "Either", package: "swift-prelude", moduleAliases: ["Either": "PointFreeEither"])`

Module `Lazy` here has the same name as the one of guillermomuntaner/Burritos; to use both, write:

`.product(name: "Burritos", package: "Burritos", moduleAliases: ["Lazy": "BurritosLazy"])`

Module `Path` here has the same name as the one of mxcl/path.swift; to use both, write:

`.product(name: "Path", package: "path.swift", moduleAliases: ["Path": "MXPath"])`

Module `Path` here has the same name as the one of mxcl/swift-sh, and no alias is known to build both into one app.

Module `Storage` here has the same name as the one of supabase/supabase-swift; to use both, write:

`.product(name: "Storage", package: "supabase-swift", moduleAliases: ["Storage": "SupabaseStorage"])`

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

Module `XML` here has the same name as the one of apple/swift-mmio, and no alias is known to build both into one app.

## Products

- `Performer` (library)
- `Performer Stage` (library)

## Traits

- `Stage`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Performer

- `Performer` (enum)
- `Performer.Bassist` (struct)
- `Performer.Builder` (enum)
- `Performer.Cellist` (typealias)
- `Performer.Drift` (struct)
- `Performer.Each` (struct)
- `Performer.Fiddler` (struct)
- `Performer.Hands` (struct)
- `Performer.Lutenist` (struct)
- `Performer.Note` (struct)
- `Performer.Note.Bowing` (enum)
- `Performer.Phrase` (struct)
- `Performer.Playing` (protocol)
- `Performer.Pluck` (struct)
- `Performer.Rules` (struct)
- `Performer.Score` (protocol)
- `Performer.Sheet` (struct)
- `Performer.Stop` (struct)
- `Performer.Stop.Kind` (enum)
- `Performer.Stroke` (struct)
- `Performer.Stroke.Ending` (enum)
- `Performer.Stroke.Swell` (struct)
- `Performer.Timpanist` (struct)
- `Performer.Trumpeter` (struct)
- `Performer.Trumpeter.Breath` (struct)
- `Performer.Trumpeter.Tongue` (enum)
- `Performer.Violinist` (typealias)
- `Performer.Wander` (struct)

### Performer_Stage

- `Performer.Cue` (struct)
- `Performer.Part` (struct)
- `Performer.Player` (enum)
- `Performer.Program` (struct)
- `Performer.Program.Error` (enum)
