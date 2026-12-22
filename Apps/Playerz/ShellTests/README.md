# PlayerzShellTests

UI tests of the shell (#56): every tab on the bar and switching between them,
a launch on each tab (`PLAYERZ_TAB`), the round «Създай» button's sheet, the
bell's «Известия», and «Настройки» behind the gear on «Профил».

They run against a **local** server, signed in as a demo player, so they are
in their own scheme, `PlayerzShellTests`, and never in `Playerz`, the scheme
CI and TestFlight build (the comment above `schemes:` in `project.yml` says
why). Without `PLAYERZ_UITEST_SERVER` every test is skipped.

## Running them

1. Start the local server (projectZ, port 3400, password sign-in, demo data):

       /Users/user/git/playerz.bg/.claude/tmp/ios-demo/start-web.sh
       curl -s localhost:3400/api/health

2. Generate the project and run the scheme. The variables reach the tests
   through xcodebuild's `TEST_RUNNER_` prefix, which it strips:

       cd Apps/Playerz && xcodegen generate
       TEST_RUNNER_PLAYERZ_UITEST_SERVER=http://localhost:3400 \
       TEST_RUNNER_PLAYERZ_UITEST_PASSWORD='<DEV_PASSWORD>' \
       xcodebuild test -project Playerz.xcodeproj -scheme PlayerzShellTests \
         -destination 'platform=iOS Simulator,name=<your simulator>' \
         -skipPackagePluginValidation -skipMacroValidation \
         CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=

| Variable | |
|---|---|
| `PLAYERZ_UITEST_SERVER` | the server's root, without `/api/v1`; unset → skipped |
| `PLAYERZ_UITEST_EMAIL` | default `player@playerz.bg`, a demo player |
| `PLAYERZ_UITEST_PASSWORD` | the seed's dev password, `DEV_PASSWORD` in projectZ's `scripts/seed.ts`; unset → skipped |

## Things to know

- **Sign the build ad hoc** (`CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual`,
  no team). With `CODE_SIGNING_ALLOWED=NO` the Keychain write fails and the
  app cannot keep a session.
- **One sign-in per run.** The server allows 10 password sign-ins per address
  in 15 minutes; only the run's first launch signs in, and the others open on
  the session it left in the Keychain. Several runs in a row can still hit the
  limit: wait, or restart the server.
- **Read-only.** The tests open screens and look at them; nothing is booked,
  sent or saved. Keep it that way: the demo database is shared.
- Controls are found by accessibility identifier (`tab.play`, `tab.games`,
  `tab.bookings`, `tab.profile`, `tab.create`, `header.notifications`,
  `header.messages`, `header.settings`, `notifications.filter.all`), screens
  by their Bulgarian titles. Every launch sets `PLAYERZ_LANGUAGE=bg`
  (`DebugLaunch.swift`), which puts the app in Bulgarian over an English
  choice left on the simulator, and keeps Bulgarian as its choice there. The
  `-AppleLanguages (bg)` launch argument alone does not: the app's texts
  follow only its own saved choice.
