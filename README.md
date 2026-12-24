# performer

Use this package when you have notes and an instrument from instrument and want them played: the notes turned into what hands do, moment by moment, on the instrument's strings.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/performer", branch: "main")`
- `.product(name: "Performer", package: "performer")`
- `.product(name: "Performer Stage", package: "performer")`, which needs `traits: ["Stage"]` on the `.package` line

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
- `Performer.Violinist` (typealias)
- `Performer.Wander` (struct)

### Performer_Stage

- `Performer.Cue` (struct)
- `Performer.Part` (struct)
- `Performer.Player` (enum)
- `Performer.Program` (struct)
- `Performer.Program.Error` (enum)
