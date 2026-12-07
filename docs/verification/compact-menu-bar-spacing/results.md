# Compact spacing for menu bar icons: proof

MacBook Pro 14-inch with a notch, macOS 26.6.2, one external display. Build under test: Debug-Direct of the feature commit (0811074), signed locally, copied to `/Applications/Hidden Bar.app` and opened the normal way. It was not run as a test host, because the preference writer refuses to write while tests run. Three translated titles (Italian, Arabic, Turkish) were reworded after the live run. No code changed, and the test suite was run again afterwards.

The switch was pressed through Accessibility (`AXPress` on the switch, state read from its `AXValue`). The system values were read back with `defaults -currentHost read -globalDomain`. In the tables, `8/6` means `NSStatusItemSpacing` 8 and `NSStatusItemSelectionPadding` 6, and `–` means the key is absent.

## The setting

| Off (default), dark | On, dark | On, light | On, German | App Store build |
|---|---|---|---|---|
| ![off dark](advanced-off-dark.png) | ![on dark](advanced-on-dark.png) | ![on light](advanced-on-light.png) | ![on German](advanced-on-german.png) | ![App Store](advanced-app-store.png) |

The English windows were on the external display, which has no notch, so they have no notch row. The German window was on the built-in display. The App Store build has no row: its sandbox cannot write the global preferences domain.

## Five scenarios on the real app

| | Scenario | Start | After turning on | In between | After turning off |
|---|---|---|---|---|---|
| A | Neither value was ever set | off, `–/–` | ON, `8/6` | | off, `–/–` |
| B | `12/10` set by hand before | off, `12/10` | ON, `8/6` | | off, `12/10` |
| C | A value changed by hand while on | off, `–/–` | ON, `8/6` | `defaults … NSStatusItemSpacing -int 4`: ON, `4/6` | off, `4/–` |
| D | On, quit Hidden Bar, open it again | off, `–/–` | ON, `8/6` | reopened: ON, `8/6` | off, `–/–` |
| E | `12/10` by hand, on, quit, open again | off, `12/10` | ON, `8/6` | reopened: ON, `8/6` | off, `12/10` |

After the run both keys were absent again, as before it, and Hidden Bar's own per-host preferences domain no longer existed (`Domain com.dwarvesv.minimalbar does not exist`), so the snapshot leaves nothing behind.

## What it does to an icon

A throwaway app that creates three status items and prints the width of their windows was started after each step. An app reads the two values when it starts, so each start shows what a newly opened app gets.

| | Image-only item | Square item | Item with fixed length 50 |
|---|---|---|---|
| Before | 33 pt | 38 pt | 66 pt |
| Switch on | 25 pt | 30 pt | 58 pt |
| Switch off again | 33 pt | 38 pt | 66 pt |

Every item is 8 pt narrower, so twenty icons free 160 pt, the width of about five icons at the default spacing.

## Hidden Bar itself with compact spacing

Hidden Bar was quit and opened again in each state, so that its own two items used the spacing under test, then driven with `scripts/hb-cmd collapse` and `scripts/hb-cmd expand`.

| | Arrow | Separator, expanded | Separator, collapsed | `collapse` | `expand` |
|---|---|---|---|---|---|
| Default spacing | 34 pt | 22 pt | 3842 pt | collapsed | expanded |
| Compact spacing | 26 pt | 22 pt | 3842 pt | collapsed | expanded |

Hiding and showing work the same. Only the arrow's own padding changes.

## Tests, and what each one catches

`scripts/test.sh` on 0811074: Hidden Bar 856 passed, 0 failed; Hidden Bar App Store 546 passed, 0 failed (850 and 540 on `develop`, plus the six new tests in each scheme).

The six tests are in `CompactSpacingTests`. To show they can fail, the model was broken in six ways in a separate worktree and the class was run against each. The first row is the code as committed.

| Variant | Passed | Failed |
|---|---|---|
| As committed | 6 | none |
| Off removes both keys instead of restoring what was there | 2 | `valuesSetByHand_startOffAndComeBack`, `laterEditsSurvive_untouchedKeysRevert`, `failedSaveOrRestore_keepsWhatRecoveryNeeds`, `partialWrite_isRolledBack` |
| Off restores without checking that the value is still the one Hidden Bar wrote | 5 | `laterEditsSurvive_untouchedKeysRevert` |
| No rollback when the write fails half way | 5 | `partialWrite_isRolledBack` |
| Any macOS version can turn it on | 5 | `onlyDirectBuildOn26TurnsOn_anUpgradeCanStillUndo` |
| The system is changed first and the snapshot saved afterwards | 0 | all six |
| The switch shows the system values instead of "Hidden Bar applied it" | 5 | `valuesSetByHand_startOffAndComeBack` |

Test names are shortened: each starts with `test_compactSpacing_`.

## Why there is a snapshot

A simpler version was built first and run through the same scenarios: the switch mirrored the system values, and turning it off deleted both keys. It needs no stored state, but it loses what the user had:

| | Simpler version | This version |
|---|---|---|
| C: value changed by hand while on, then off | `–/–`: the user's 4 is deleted | `4/–`: the user's 4 stays |
| E: `12/10` set by hand before | the switch already shows on, 8/6 cannot be applied, and off leaves `–/–` | starts off, on gives `8/6`, off gives `12/10` back |
| A and D | same as this version | |

In scenario B the checker did not find the simpler version's row in time, so there is no result for it. Scenario E covers the same ground.

## Not covered

- Logging out and back in was not done in this run. The per-app effect was measured with a newly started process.
- macOS 13 to 15 and macOS 27: the switch cannot be turned on there. The path "turned on under 26, then upgraded, can still turn it off" has a unit test only.
- The alert shown when the preferences cannot be written was not triggered on the real app. The model's failure paths have unit tests; the alert itself has none.
- Translations: the wording follows the terms each locale file already uses for "menu bar", "icons" and "log out", but only the English and German rows were looked at on screen.
