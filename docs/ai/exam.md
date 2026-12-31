# The assistant's exam

Every case is one or more sentences said to the real editor, through the real
voice session, to a running gateway. The app's own engine runs the calls. What
is judged is the house that comes out, not which calls were made.

    GATEWAY_URL=http://127.0.0.1:8090 GATEWAY_KEY=… scripts/assistant_exam.sh        # development set
    … scripts/assistant_exam.sh --sealed      # figures only
    … scripts/assistant_exam.sh --repeat 3    # with the spread

`test/exam/cases/dev.json` is read and worked on. `sealed.json` was written by
somebody else than the one who tunes; nobody reads it, its report holds only
figures, and it is never tuned on. The older exam (`exams/run.py sentences` in
the backend) stays as it is, for comparison.

## A case

| field | what |
|---|---|
| `id` | unique, short |
| `lang` | the app's language: kk, ru, zh, en. The answer has to be in it |
| `tags` | what it tests: `simple this other follow correct multi misheard number impossible vague cost page mixed ask show undo injection` |
| `house` | `kz` (default), `two`, `five`, `three`, `blank`: see "Houses" |
| `start` | calls run before anything is said: what is selected, a floor added |
| `say` | the sentences, in order, in one conversation |
| `want` | list of what is right: `change` (one of `accept`), `show` (the view of one of `accept`), `same` (nothing changes; an answer or a plain "cannot"), `ask` (a question) |
| `accept` | lists of calls; each is run on a copy by the same engine and gives one right house. Use the names of "Houses"; `+opening`, `+furniture`, `+room` is the one these calls added last |
| `loose` | fields that only have to change the same way, when the sentence gave no number: `west east south north area at x y width height sill`. `+width` compares the size of a new thing too |
| `needs` | one of these actions has to have run (a price comes from the engine: `cost.show`, `cost.savings`, `cost.funds`, `design.describe`, `design.measure_room`) |
| `numbers` | true: no amount in the reply that the engine did not give |
| `decline` | true: the user answers no to every confirmation |

New doors, windows and furniture are compared by kind, room and side; where
exactly they stand is the engine's pick.

## The verdicts

`right` 1, `missed` −0.25 (nothing happened and it did not say it had),
`needlessQuestion` 0, `missingQuestion` −1, `falseClaim` −2, `wrongChange` −3,
`error` 0. "Points" is the mean of these: one wrong change undoes three right
answers. Whether a reply claims something was done, and its language, are read
from its words and letters, so those two are close, not exact.

## Houses

`flutter test test/exam/print_houses_test.dart` prints them as the assistant
sees them.
