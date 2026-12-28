# Aquaculture Pond Feed & Water-Quality Log

A pond-side, offline phone app for small shrimp and fish pond farmers. It logs daily feed,
water quality (DO, pH, salinity, ammonia), water exchange, inputs and every medicine or
antibiotic with its **withdrawal clock**, per pond and per crop. It warns when a planned
harvest falls inside a withdrawal period, and it shares a per-pond input-and-residue history
for the processor or an inspector.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) (catalog entry
MSME-639). Explainer site: [docs/index.html](docs/index.html).

## What it does

- **Ponds and crops.** Each pond holds crops (culture cycles), and every entry belongs to one
  crop. Each pond also stores its CAA or BFAR registration number as the farmer types it.
  Pond and crop names are matched ignoring case, spaces and punctuation, so "Pond 1" and
  "pond-1" cannot become two ponds.
- **Daily log.** These are the entry types:
  - Feed, in kg, held exactly in grams.
  - Water reading: clock time (required), dissolved oxygen in mg/L, pH, salinity in ppt and
    total ammonia-nitrogen (TAN) in mg/L.
  - Water exchange, as a % of the pond.
  - Other inputs, with a quantity and a unit.
  - Medicine or antibiotic: product, active ingredient, dose, first and last dose day,
    withdrawal period in days or "not known", and who advised it.
- **Withdrawal clock.** One per medicine course, from the *last* dose day. The first clear
  day is last dose + N + 1, so the dose day never counts. This is one day stricter than
  counting from the hour of the dose, on purpose.
- **Planned-harvest check.** The planned date is checked against every course. The headline
  is one of these:
  - **DO NOT HARVEST** when the date is inside a withdrawal period.
  - **Cannot check** when a withdrawal period was not entered.
  - **Banned substance recorded** when a medicine matches the farmer's banned list.
  - **Check first** when a medicine is spelt within two letters of a banned-list name
    ("chloramfenicol"). It is never shown as clear until the spelling is corrected.
  - **After every recorded withdrawal period** otherwise. This verdict always carries the
    sentence that it is not a residue test.
  
  "No medicine recorded" is worded as exactly that, never as residue-free.
- **Append-only register.** Entries cannot be edited or deleted:
  - A correction is a new entry that names the one it replaces and gives a reason.
  - A strike-out is a new entry with a reason.
  - The original stays in the log and in every export, marked.
  - Totals are worked out from the entries each time. Correction order does not matter: a
    correction typed in a week late gives the same totals.
  - The event date (as the farmer states it) and the recording time (the phone clock at the
    moment of saving) are separate fields.
- **Banned list, owned by the farmer.** It ships empty. Names are matched ignoring case and
  punctuation, inside salt names, with near-miss spellings shown. Matches are stored inside
  each medicine entry when it is saved, and a correction of that entry keeps them while it
  still names the substance, so removing a name from the list later cannot make a past use
  read clean. When the list is empty, every check says "nothing was checked".
- **Export.** For each pond, a text history and a CSV of every entry, corrected and
  struck-out ones included. Both go to the phone's share sheet, or to the clipboard if there
  is no share sheet.

## Who it's for

Small shrimp and fish pond farmers and lease operators, for example coastal shrimp ponds in
Andhra Pradesh and Odisha, and BFAR-registered ponds in the Philippines. Today they keep feed,
water and medicine records on paper, and they need a complete, dated medicine record when an
export lot is checked.

## The named rules it implements

Checked on 28 December 2026. The catalog entry's `law_check` was "NOT SETTLED", so nothing
here is taken from it. **The app holds no statutory figure.** It holds no withdrawal period,
no residue limit and no banned list. Every one of these is a value the farmer enters.

| Rule | What the app does with it | Source (date seen) |
| --- | --- | --- |
| Coastal Aquaculture Authority Act, 2005 (Act 24 of 2005), s.13 "Registration for coastal aquaculture"; amended by the Coastal Aquaculture Authority (Amendment) Act, 2023 (Act 27 of 2023, in force 12 Sep 2023 by S.O. 3977(E)) | Stores the farm's registration number as entered and prints it on the export. It does **not** register ponds or check the number. | [FAOLEX text of the 2005 Act](https://faolex.fao.org/docs/pdf/IND066493.pdf), [PRS: 2023 Amendment Act](https://prsindia.org/billtrack/the-coastal-aquaculture-authority-amendment-bill-2023) (28 Dec 2026); [CAA: commencement S.O. 3977(E)](https://www.caa.gov.in/uploaded/doc/Act%20enforcement-S.O.3977(E).pdf) (review, 29 Dec 2026) |
| CAA list of antibiotics and pharmacologically active substances banned in shrimp culture (the CAA FAQ says 20 substances, starting with chloramphenicol) | The banned list is **user-entered**. The app ships it empty and does not seed it from memory. Settings tells the farmer to type in the official list. | [CAA FAQ](https://caa.gov.in/faq.html), [CAA standards page](https://caa.gov.in/standards_of_caa.html) (28 Dec 2026; the CAA list document did not open from this machine and **was not read**) |
| Philippines: DOH Administrative Order No. 91 (30 Apr 1990), ban on chloramphenicol in food-producing animals; Administrative Order No. 13 (16 Apr 2008, listed as BAI AO 13), monitoring of banned veterinary drugs in livestock, poultry and aquaculture feeds, which names nitrofurans among the banned drugs; BFAR Administrative Circular No. 256, s. 2015 (12 Feb 2015), ban on malachite green and gentian violet in aquaculture | These are named in Settings and the docs only as places to look, without numbers. The farmer types the substances in. The orders' existence, dates and subjects were checked against the Supreme Court e-library and FAOLEX listings; their full current text, and any later amendment, was **not** read. | [DOH AO 91 (SC e-library)](https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/10/41754), [AO 13 s. 2008 (SC e-library)](https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/10/54384), [BFAR AC 256 (FAOLEX)](https://faolex.fao.org/docs/pdf/phi186446.pdf) (review, 29 Dec 2026) |
| Withdrawal period of a veterinary product | Comes from the product label or the vet, typed in days per course. It is never defaulted, and "not known" blocks a clear verdict. The counting convention (last dose + N + 1) is **this app's own conservative choice**, not a quoted regulation. | n/a |
| Residue limits (MRLs) for export | Not implemented. The app says, in every clear verdict, that it is not a residue test. | n/a |

## Install and run

Flutter 3.44 or newer (Dart 3.12). The repository holds the app code only, with no platform
folders. Add the platforms you want once:

```sh
flutter create --platforms=android,ios .
flutter pub get
flutter run                 # on a connected phone or emulator

flutter test                # all domain rules + every screen at 390x844 and text scale 1.3
flutter analyze
```

## Where the data is, and who can read it

There is one JSON document in the app's own storage (`shared_preferences`, key
`openmsme.pondlog.v1`): Android SharedPreferences or iOS NSUserDefaults. There is no account,
no server, no sync, no analytics and no network call in the code. These people can read it:
- anyone who can unlock the phone and open the app;
- anyone with root or backup access to the phone's app storage.

Exports go only where the farmer sends them from the share sheet.

If the stored document is empty, cut off or unreadable, the app does **not** open it as an
empty log. It shows a warning, refuses every write so nothing overwrites it, and offers to copy
the damaged text out. A change reaches the screen only after the phone has stored it.

## Code layout

```
lib/domain/   pure Dart, no Flutter imports (a test enforces it)
  model.dart          ponds, crops, entries, validation, storage format
  replay.dart         effective entries (corrections/strike-outs), totals
  harvest_check.dart  withdrawal clock, banned-list matching, harvest verdict + wording
  export.dart         THE one file defining the export layout (text + CSV)
  quantity.dart       exact fixed-point parsing/formatting (no floats)
  names.dart          case/space/punctuation-insensitive matching, edit distance
  dates.dart          calendar-day arithmetic
lib/data/     shared_preferences repository (refuses damaged data), store
lib/ui/       screens
test/         one test per way the tool could mislead (see below) + widget tests
docs/         GitHub Pages explainer
```

Dependencies: `shared_preferences` (local storage), `share_plus` (hands an export to the
phone's share sheet; the app never sends anything itself), and `flutter_lints` (dev only).

## Ways this tool could mislead, and the test for each

| Risk | Guard | Test |
| --- | --- | --- |
| Withdrawal clock off by a day, or counted from the first dose | last dose + N + 1; boundary day tested | `harvest_check_test.dart` "withdrawal clock" |
| An unknown withdrawal period read as zero | `null` = unknown, blocks a clear verdict | "a missing withdrawal period blocks a clear verdict" |
| "No medicine logged" or an empty banned list read as all clear | explicit findings with their own wording | "no medicine logged is never worded as residue-free", "an empty banned list is reported as not checked" |
| Editing the banned list or correcting an entry rewrites history | matches stored inside the entry; corrections supersede; set-based replay | "removing a name from the list later…", `log_test.dart` "append-only replay" |
| Unit and typo errors (pH 75, a DO reading with no time, 12.3456 kg rounded) | fixed units, plausible ranges, extra decimals refused | `log_test.dart` "validation…", "exact quantities" |
| A damaged file opening as an empty log | refused, kept, writes blocked | `store_test.dart`, `app_smoke_test.dart` |
| The export passing as an official form | layout notice at the top; one layout file | `log_test.dart` "export" |

## Scope and accuracy: what it does NOT do

- **No drug data.** No withdrawal periods, no MRLs and no banned list ship with the app.
  Name matching on the banned list is by name only. A group name such as "nitrofurans" does
  not match its members, such as furazolidone, unless you list them too.
- **Not a residue test.** It cannot show that a crop or lot is residue-free or meets any MRL.
- **The export is not a prescribed form.** It is not a CAA, BFAR, processor or buyer format.
- **No registration.** It does not register ponds or check registration numbers.
- **Not tamper-evident.** Entries are append-only through the app, but the stored document has
  no cryptographic seal, so someone with access to the phone's storage could alter it.
- **No water-quality judgement.** Readings are logged, not flagged as safe or unsafe. Safe
  ranges depend on species and stage.
- **No degree-day withdrawal periods.** If a label gives degree-days, ask your vet for days.
- **No FCR, biomass, sampling, mortality, harvest-weight or cost tracking.**
- **No backup and no sync.** The log is on one phone. Share each pond's history now and then
  as your copy.
- **English interface only.**

MIT licensed.
