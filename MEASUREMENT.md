# Measurement: six events, decided before any result is seen

The rule for this file is the one in the plan: the questions and the thresholds are written down
now, before a single number exists, so a later reading cannot be talked into whatever the data
happens to say.

## What is recorded

Six events and nothing else. The list is closed in code (`EVENTS` in `index.html`): an event that
is not named there is dropped, and only the fields named for it are kept. A habit name, a journal
sentence or a person's name cannot ride along, because there is no field for it.

| Event | Fields | Why |
| --- | --- | --- |
| `onboarding_step` | `step` (0 = start screen shown, 1 = a choice made), `choice` (`template` / `empty`) | Where the first screen loses people |
| `habit_created` | `source` (`form` / `template`), `count` (habits after the action), `has_cue` | Whether new habits carry a cue, and whether the list is too big or too small |
| `first_log` | `kind` (`habit` / `prayer`), `seconds` (since the app opened) | The one number that says the first screen worked |
| `tab_opened` | `tab` (`today` / `progress` / `journal` / `habits`) | Whether four tabs earn their place |
| `account_created` | `method` (`password` / `google`) | Whether the account ask lands |
| `journal_saved` | `chars` bucket (`0` / `1-140` / `141-500` / `500+`), `has_audio`, `mood` | Whether the journal is used at all |

The opening tab is not recorded: it is the default, not a choice. A tab counts when it is picked.

## Where it lives

On the device, in `localStorage`, under `akpLifeTrackerDataV2:events`, newest 500 kept. Nothing is
sent to Firestore: there is no `events` collection, and the security rules would reject one. Signing
out clears the device cache, and the log goes with it, so the next person on a shared browser cannot
read it. The settings sheet shows the count and a button that copies the whole log as JSON.

Making this server-side needs an additive rules change plus a new collection. That is a separate
decision, because a wrong rules deploy takes the live app down.

## Decision rules

Read the log after a week of real use, or after the first ten accounts, whichever comes first.

1. **First log.** Fewer than 40% of new accounts reaching `first_log` inside the same session
   (`seconds` under 60) means the screen after sign-up is wrong. Fix it before any new feature.
2. **Start screen.** `onboarding_step` step 0 to step 1 below 70% means the start screen asks too
   much. Cut a field, do not add a sentence.
3. **Cues.** `habit_created.has_cue` true in under 25% of creations means the cue is not visible
   enough. Move it into the create form, not a settings screen.
4. **Habit count.** A median `count` under 3 after the first week means the template is not landing.
   Over 12 means it is overwhelming. Both are reasons to change the template, not the user.
5. **Tabs.** `progress` and `journal` below 10% of `tab_opened` over two weeks means they do not earn
   their place. Fold them into Today rather than adding a fifth tab.
6. **Journal.** `journal_saved` in under 5% of sessions means the journal is not a habit yet. Stop
   investing in it until Today and the cues are working.
7. **Account.** If step 1 is reached far more often than `account_created`, the account ask is too
   early. The plan says it comes after the first value; check the order before changing the copy.

Nothing here judges the person. Every rule points at a screen to change.
