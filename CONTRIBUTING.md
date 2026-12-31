# contributing

thanks for helping out. this is an unofficial, experimental launcher that runs the pc version of silver palace on apple silicon macs with wine. not affiliated with happy elements, elementa games, epic games, apple or codeweavers.

questions are welcome on [discord](https://discord.gg/y9mxJv2ctT). issues can be in any language. PRs, commit messages and code comments in english are easiest for everyone to review.

## reporting a problem

easiest way is the launcher's own **Report a Problem** (menu bar icon or the freeze notice). it builds a report with your mac's details and recent logs, hides email addresses, your user name, home folder path and launch tokens, and opens a prefilled [problem report](https://github.com/SELCORE/silver-palace-launcher/issues/new?template=bug_report.yml). if the report is too long for the link, the launcher opens finder on the report file. please drag that file into the last box of the form, most of the useful stuff is in there.

before you report:
- check the faq in your language: [English](docs/FAQ.en.md) · [한국어](docs/FAQ.ko.md) · [日本語](docs/FAQ.ja.md) · [简体中文](docs/FAQ.zh-Hans.md) · [繁體中文](docs/FAQ.zh-Hant.md) · [ไทย](docs/FAQ.th.md) · [Français](docs/FAQ.fr.md) · [Deutsch](docs/FAQ.de.md) · [Español](docs/FAQ.es.md) · [Русский](docs/FAQ.ru.md) · [Português (Brasil)](docs/FAQ.pt-BR.md) · [Bahasa Indonesia](docs/FAQ.id.md)
- search [open and closed issues](https://github.com/SELCORE/silver-palace-launcher/issues?q=is%3Aissue) and the pinned [known graphics problems](https://github.com/SELCORE/silver-palace-launcher/issues/10)
- check your macOS version against the [requirements](README.md#requirements). a bunch of "no game window" reports got fixed just by updating macOS

never post your account password, login codes, or a full unedited log that shows them.

## how does it run on your mac?

only a few macs have been tested, so the [expected specs](README.md#expected-mac-specs-guesses) are guesses. a short issue with your chip, memory, macOS version, launcher version, silver wine type (standard or low-spec), graphics engine (D3DMetal or DXMT), in-game settings and the fps you see helps other players a lot. "it didn't work" counts too.

## translations

the launcher speaks the game's 12 languages: korean, english, japanese, simplified + traditional chinese, thai, french, german, spanish, brazilian portuguese, russian, indonesian. fixes for awkward or wrong wording are very welcome.

- **app text:** `app/Localization/<language>.lproj/Localizable.strings`. keys are the korean source strings, only change the text on the right. keep every placeholder (`%@`, `%1$@`, `%lld`, ...) and keep what each one means in the same order
- **user guide + faq:** `docs/README.<language>.md` and `docs/FAQ.<language>.md`. the english pages ([README.md](README.md), [docs/FAQ.en.md](docs/FAQ.en.md)) are the reference. keep links and commands as they are
- run the check before opening a PR (CI runs it too):

  ```
  python3 app/Localization/check-strings.py
  plutil -lint app/Localization/*.lproj/*.strings
  ```

## code changes

small focused PRs are easiest to review and test. for anything bigger than a bug fix (new setting, new screen, changing how the game gets started) open an issue or ask on discord first so we agree on the approach before you put time in.

checks you can run on any machine with python3 and [shellcheck](https://www.shellcheck.net), CI runs them too:

```
python3 test/lint.py
shellcheck -S warning $(git ls-files '*.sh')
git config core.hooksPath .githooks   # once, runs the lint and a commit check before every push
```

`test/lint.py` blocks things that already broke the launcher more than once. each message says what to write instead. when the same mistake happens twice, add a rule or a test for it there, not a note in a doc.

## building

you need an apple silicon mac with:
- macOS 14 sonoma+ and the xcode command line tools (`xcode-select --install`) for `swiftc`
- xcode 26+ if you want the macOS 26 app icon (`actool`). without it the build still works, just warns
- [mingw-w64](https://www.mingw-w64.org) for the two small windows helpers that run inside wine: `brew install mingw-w64`
- rosetta 2 to run wine and the game: `softwareupdate --install-rosetta --agree-to-license`

```
./build-app.sh                 # build/app.noindex/Silver Palace Launcher.app
./make-dmg.sh                  # build/SilverPalaceLauncher.dmg and .zip (optional)
```

the app keeps its data (wine, the windows environment, the game) in `~/Library/Application Support/Silver Palace Launcher` (or wherever you moved it), so a dev build shares it with an installed copy. quit the installed launcher before running your build.

## where stuff is

- `app/*.swift` - the swiftui app, one file per screen or subject. `Launcher.swift` is only the start. main window: `MainWindow.swift`, `MainHero.swift` (upper part), `MainBar.swift` (bar at the bottom). other windows: `Settings.swift`, `Setup.swift` (first run), `LogWindow.swift`, `Features.swift` (report, update notes, storage). `Runner.swift` runs `silverctl.sh` and holds the state (`ToolOutput.swift` reads what it prints), `Runner*.swift` is what it does by subject (play, install, update ...). `Style.swift` has the shared colours and buttons
- `silverctl.sh` - does the actual work (wine, setup, download, play, diagnostics). the app runs it and reads its `key=value` lines. most features can be tried from terminal, see [command line](README.md#command-line). the code itself is in `silverctl/`, one file per job (`runtime.sh` changes wine, `prefix.sh` is the windows environment, `play.sh` starts the game, `change.sh` keeps two changes from running at once ...). a new file has to be in the `SILVER_PARTS` list, `test/parts.sh` checks that
- `update-finish.sh` - swaps the app after it quits, and puts the old one back if the new one can't start
- `app/spwin.c`, `app/spgfx.c` - windows helpers built with mingw-w64 that run inside wine (hide the official launcher window, graphics check-up)
- `app/Localization/` - translations and `check-strings.py`
- `runtime/` - how silver wine gets built (`build-wine.sh`) and released, plus small test programs in `runtime/test/`
- `docs/` - translated user guides, faq pages and release notes (`docs/releases/<tag>.md`)
- `.github/workflows/` - CI (`build.yml`), the wine build and the release workflows

## rules for code changes

- **every visible string in all 12 languages.** ui text is written in korean in the swift code and in `silverctl.sh` messages, and that korean text is the key in every `Localizable.strings`. a new or changed string needs an entry in all 12 files, and `check-strings.py` fails on missing, mismatched or unused entries. if you don't write korean or can't do every language just say so in the PR and we'll help finish it
- **keep the scripts valid:** `for f in silverctl.sh silverctl/*.sh update-finish.sh make-dmg.sh release-mac.sh; do bash -n "$f"; done`
- **CI has to pass.** the `build` workflow lints the scripts and translations, builds the app on macOS and packages the dmg and zip for every PR
- **say how you tested it:** which mac and macOS, and whether you got to the title screen or into the game. if you couldn't test something say that too
- **one topic per PR.** don't mix a fix with unrelated formatting or refactoring
- **update the docs** when you change what the user sees or a `silverctl.sh` command or setting. at least [README.md](README.md), the translated guides can follow

### stuff this project won't do

these keep players' accounts and the project safe. PRs that cross them get closed:

- no reading, forging, replaying or passing on the official launcher's one-time launch value (`-Key`, its shared memory or pipe). the game always gets started by the official launcher's own start button
- no changes to the game's files, and no bypassing, disabling or hiding from the anti-cheat (ACE). editing the user config files the game itself reads (like `Engine.ini` and `GameUserSettings.ini` in the game's `Saved` folder) is fine
- no pulling keys out of or decrypting the official download manifest, and no downloading the game any way other than the official launcher
- no bundling stuff we can't redistribute: apple's GPTK / D3DMetal, the official launcher, game art, logos, music or video. the launcher can download official art to show on the user's mac only
- no telemetry and no sending user data anywhere unless the user presses a button that says so

## silver wine

silver wine is built from crossover's wine sources, DXMT and patches that `runtime/build-wine.sh` downloads at pinned commits (its header lists each one). no patch files are stored in this repo. to try a wine you built yourself: `./silverctl.sh install-runtime --from <archive.tar.xz>`, and `./silverctl.sh install-runtime` goes back to the released silver wine. runtime changes get tested on a real mac with the game and published as `wine-spN` releases, so open an issue first if you want to change it.

## security

if you find something that could expose players' data or accounts, please don't open a public issue. use [report a vulnerability](https://github.com/SELCORE/silver-palace-launcher/security/advisories/new) on github instead.

## license

by contributing you agree your contribution to the launcher is released under the [MIT license](LICENSE). changes to the silver wine build fall under the licenses of what it's built from (wine: LGPL 2.1+, DXMT: MIT, Endfield_FineWine patches: GPL 3.0), see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
