# Futz

An iPhone, iPad and Android app of the time-wasting games I like to play, done better: Sudoku, Anagrams, Mad Lab, Toy Blocks, Hexes, Bus Stop and Arrows.

**Beat your own best and there are fireworks**: a high score (Anagrams, Toy Blocks, Hexes), the
furthest level (Bus Stop), the fewest moves (Mad Lab, Hexes) or misses (Arrows), or the fastest
time (Sudoku, Arrows). The more you beat it by, or the longer it had stood, the bigger the display: half
as good again, or three months, gets the lot. Your first result has nothing to beat, and matches
don't count. With Reduce Motion on (or Android's animations off) it's just the announcement.

**See how you're getting on**: Past games, on each game's front page and when a game's over, graphs
your last 50 results at a level, with the latest highlighted and a line at your best. It opens on the level you played last. Hexes has a graph of scores and one of moves, and
Arrows one of misses and one of times. Matches aren't in it.

## Sudoku

- **Puzzles sorted by the rule they need.** Futz solves every puzzle the way a person does,
  always reaching for the easiest rule that makes progress, and files it under the hardest rule
  it had to use. Pick a rule (say, X-Wing) and you get a puzzle that can't be finished without
  it. There are 19 rules in six tiers:

  | Tier | Rules |
  |---|---|
  | Singles | Full House, Naked Single, Hidden Single |
  | Intersections | Pointing, Claiming |
  | Pairs & triples | Naked Pair, Hidden Pair, Naked Triple, Hidden Triple |
  | Single-digit patterns | X-Wing, Skyscraper, Two-String Kite |
  | Wings | XY-Wing, XYZ-Wing |
  | Expert | Swordfish, Unique Rectangle, Naked Quad, Hidden Quad, Jellyfish |

- **Hints name the rule, never the answer.** The hint button says which rule makes progress
  from where you are, e.g. "Next rule: Hidden Single". Ask again and it shows where to look (a
  row, column, box or the cells of the pattern). A third time, it shows which digits the pattern
  is about. It never fills a cell. (For a Full House or Naked Single, the digit plus the cell
  would be the answer, so it stops at where.) "How it works" explains the rule.
- **Hints use what you know.** Your pencil marks count. If you've crossed off candidates, the
  hint starts from there, so it won't send you back to a Pointing you've already done. If a digit
  you entered is wrong, or a note leaves out the digit a cell needs, the hint says so first and
  can show where.
- **Your own puzzles.** Type or paste one in from a newspaper or a book, or scan it: take a
  photo (the document camera finds the page's edges) or choose one from your library. Futz finds
  the grid, straightens it and reads each cell, then shows the photo under the board so you can
  check every digit and fix any it misread. Futz checks it has
  exactly one solution and tells you which rules it needs ("Needs Swordfish · Hidden Single ×31 ·
  Pointing ×4 · …"), then you can play it with the same hints. Puzzles beyond these rules say so.
- **The rest.** Pencil marks, "Fill In All Notes", undo, restart (also undoable), placing a digit crosses it off
  its peers' notes, a note that clashes with a digit in its row, column or box blows up and is gone, clashing digits turn red, the selected digit lights up everywhere, a count
  of each digit left, and a clock that only runs while you're playing. The game in progress is
  saved after every move. Each rule keeps how many you've solved, how many without hints, and
  your best time.

## Anagrams

- **Pick a length** (4 to 10 letters) and you get the letters of a random word that long, mixed
  up round a wheel. Drag from letter to letter to spell a word, and drag back onto the letter
  before to take one off. The shuffle button in the middle moves the letters round.
- **The words make a crossword** above the wheel. The longest word goes across, then as many of
  the rest as fit on the screen cross it, longest first. A tile per letter stays blank until you
  find a word through it, so each word you find gives you letters of the ones it crosses. Find
  every word in the crossword to complete the puzzle, and the game goes on to another of as
  many letters, with your score carried over.
- **The words that don't fit are listed below it**, "off the shelf": shortest first, a dash per
  letter until you find it. A word you find scrolls into view and lights up.
- **Stuck?** Press the arrow beside the off-the-shelf bar, then tap a blank square in the
  crossword to see its letter. It costs a point for each square still blank in the word it's in, or in both
  words where two cross: each blank square shows its cost while the arrow's down.
- **Scoring:** a word scores a point a letter, or two a letter if it's off the shelf. Each length
  keeps your best game's score.
- **Or bring your own letters** (up to 15), e.g. a Scrabble rack, and find every word in them.
- **Give Up** ends the game and shows the words you missed in red, for a point for each square
  still blank in the crossword. Each length counts the puzzles you've played and how many you
  completed the crossword of.
- **The dictionary is Collins Scrabble Words**: the SharpBlue dictionary's list (CSW15, plus
  words dropped from CSW12 it kept), with the words CSW19 and CSW24 added, 281,582 in all.
  Words of 3 letters or more count.
- **Tap a word you've found** (or one shown at the end) for its definition from the SharpBlue
  dictionary, with examples. A form of another word says so ("Plural of ROUND") and gives that
  word's meanings.

## Mad Lab

- **Sort the reagents.** A rack of test tubes, each holding four layers of mixed reagents, and
  two empty flasks. Tap a flask to pick it up and another to pour into it: the top layers go
  if the flask is empty or has the same reagent on top, as many as fit. Sort every flask down
  to one reagent and it's corked and bubbles. Sort them all: "It's alive!"
- **Six levels**, from Apprentice (4 reagents, 6 flasks) to Evil Genius (14 reagents, 16
  flasks). Every rack dealt has been solved by the engine first.
- **Each reagent has a symbol** as well as a colour, so they can be told apart without telling
  colours apart.
- **Hints** show which flask to pour into which. Follow them and they keep to one plan, so
  they finish the rack. If you've poured yourself into a dead end, the hint says how many
  pours to take back (and does it for you). Undo as often as you like, or restart.
- Each level counts the racks you've solved, how many without hints, and your fewest moves.
  Every pour, undo and hint counts as a move.

## Toy Blocks

- **Drag the pieces onto the tray.** Three pieces at a time go onto an 8 × 8 board. A piece is
  one of the seven Tetris shapes, a three-block corner, a line of five, three or two, two
  blocks touching at a corner, a 3 × 3 square, or a big corner of five (three blocks along each
  side), turned any of its ways (36 shapes in all). The small pieces come three times as often
  as the big square, the big corner, the line of five and the diagonal pair, and the S and Z
  twice as often. Three more come when they're all down.
- **Every hand can be played.** Futz only deals three pieces that can all go onto the board as
  it stands, in some order (counting the lines each one clears). It's up to you to find that
  order. A dragged piece rides above your finger, a ghost shows where it would land,
  and the rows and columns it would fill light up.
- **Fill a row or a column and it clears.** Rows and columns filled together clear together.
- **Score:** a point for each block, and 10 for each line cleared, multiplied by the number
  cleared at once: one line scores 10, two ×2 (40), three ×3 (90), and so on.
- **Empty the board** and score a bonus of 100, then 200 the next time in the same game, 300
  the time after, and so on.
- **It's over when none of your pieces will fit.** That happens when you've placed pieces so
  that the rest of the hand no longer fits, or when the board is too broken up for any hand at
  all. Nothing marks a piece that has nowhere to go: seeing it coming is up to you. Futz keeps your best score.

## Hexes

- **Stacks of hexagonal tiles on a honeycomb.** Tap a stack to pick it up (the run of one
  colour on top lifts), then tap an empty cell: that run hops over, tile by tile. Then every
  stack touching that cell with the same colour on top adds its top run to the pile.
- **Drag to spin the board**, all the way round, and tilt it from nearly side on to straight
  above, to see what's hidden behind a tall stack. A flick keeps it spinning. A tap picks the
  stack you can see, whichever way it's turned. Once it's turned, a small button in its corner
  puts it straight.
- **Ten of a colour, and nothing else, fly away** into the night sky, and score a point a tile.
  The new pile is always one colour (it started on an empty cell), so it flies as soon as it
  reaches ten. A run of ten or more sitting on other colours has to be moved first.
- **The board settles by itself.** Whenever touching stacks show the same colour on top
  (say a move uncovered one), the whole group's top runs gather into one pile, without a tap,
  and each merge plays out in turn, the farthest first, so none is left behind. The engine
  picks the better place: first a pile that flies away, then onto a stack of only that colour,
  then onto the stack the most others touch. A board is dealt settled.
- **Empty the board** to win. Every board deals ten tiles of each colour, in short runs
  (how short depends on the level). If every cell fills up, nothing can move: undo, or end
  the game for the points so far.
- **Five levels**, from Novice (4 colours, 13 stacks on 19 cells, runs of up to three) to
  Archmage (10 colours, 33 stacks on 37 cells, every tile dealt on its own, with no two of a
  colour together). Shorter runs scatter each colour across more stacks. A search clears every
  level's boards in testing (all 60 Archmage boards tried); a greedy player clears 99% of Novice
  boards, 77% of Hedge Witch, 37% of Enchanter, 8% of Sorcerer and none of Archmage.
- **Each colour is a gem with a symbol** on the top tile, so they can be told apart without
  telling colours apart. Undo as often as you like, or restart.
- Each level counts the games played and the boards cleared, with your best score and the fewest
  moves you've cleared one in. An undo counts as a move, and so does the move it takes back.

## Bus Stop

- **Two queues, and a depot of buses.** Everyone's dressed in one colour, and only boards a bus
  of that colour, from the front of their queue. Tap a bus to send it to one of the three stops;
  only the front bus in each lane of the depot can go.
- **Buses drive.** Seen from above, each pulls up its lane, steers round onto the road and brakes
  into its bay, and pulls out past the others when it's full. The ones behind it move up.
- **People walk.** The queue shuffles up as its front goes, and whoever's boarding walks along the
  pavement and in under the roof. The bus waits until the last one's on.
- **A bus leaves when its four seats are full**, which frees the stop. If two buses of a colour
  are waiting, the fuller one fills first. A bus is sent to the stop that's been empty longest, so
  it only waits for another to pull out if every stop still looks taken.
- **When every bus has left, the next level starts.** Level 1 has 4 buses in 3 colours; there's
  a bus more each level up to 20, and a colour more every other level up to 8.
- **Five places to start**: Learner Driver (level 1), Village Run (5), Cross Town (9), Rush Hour
  (13) and Last Bus Home (17), all open from the off. The levels go up from there, and each start
  counts its games and keeps the furthest level you've reached from it.
- **It's over when every stop has a bus and none matches either person at the front.** Until then,
  undo as often as you like, a bus at a time, back to the start of the level.
- **Every level can be finished.** Futz makes each one by working out a way through, then checks
  it with a search. Sending whichever bus suits the front of a queue finishes nearly every level
  1, about half of level 8 and a fifth of level 17: look further back, and at what's parked
  behind.
- **Each colour has a symbol**, on the bus and on the coat, so they can be told apart without
  telling colours apart. It isn't in Head to Head.

## Arrows

- **A cube covered in arrows.** Tap one and it slides the way its head points, its body following
  round the bends. When the head hits the edge of the side it's on, the arrow's gone. Clear all six
  sides.
- **Arrows wrap round the cube.** About half of them bend over an edge onto the next side (or two),
  so what's in an arrow's way may have its head on another side.
- **If it hits another arrow, that's a miss.** Both flash red, the phone buzzes, and the arrow goes
  back where it was. Misses are counted, but don't end the game.
- **Turn the cube** by dragging it (a flick keeps it going), or tap one of the letters below to turn
  to that side. Each letter shows how many arrows are on that side, or partly on it.
- **Pinch to zoom**, up to four times, for the bigger cubes. Dragging still turns the cube, which
  brings the rest of it into view.
- **Five levels**: Doodler (4 × 4 squares a side, about 32 arrows), Draughter (6 × 6), Architect
  (8 × 8), Surveyor (12 × 12) and Cartographer (16 × 16, about 154 arrows, some over 30 squares
  long). Under a third of them can go at first.
- **You can't get stuck.** Every cube is dealt so it can be cleared, and an arrow going only ever
  makes space, so there's always one that can go.
- **It's timed**, while the cube's on screen. A miss costs no more than the time it takes.
- Each level counts the cubes you've cleared and how many without a miss, with your fewest misses
  and your fastest time. It isn't in Head to Head.

## Head to Head

- **Play someone nearby.** Both open Head to Head (under the games) and each phone lists the
  others nearby, on the same Wi-Fi or directly from phone to phone (Wi-Fi has to be
  on, but needn't be joined to a network; iOS can't do this over Bluetooth). Invite one; whoever invites
  picks the games. The other side gets the same puzzle at the same moment: both phones deal
  from the host's seed.
- **Sudoku, Mad Lab and Hexes race.** The same puzzle, rack or board; first to finish wins
  (each phone times from its own start, so the faster time wins even if messages cross).
  Giving up hands it to the other player if they finish. A bar above the game shows the
  other player's progress and the clock.
- **Toy Blocks is for points.** Each hand is drawn from the seed and how many pieces have gone
  down, so both get the same hands while their boards take the same pieces. Highest score once
  you're both out of room wins.
- **Anagrams share one puzzle.** The same letters and crossword (sized to the smaller screen).
  A word goes to whoever finds it first: it fills in on both screens, in blue on the other's,
  and the other can't find it. If both find a word before hearing of the other's, the host
  keeps it, and both phones apply that rule, so they always agree. Letters can't be shown, and
  either player can end the match; the higher score wins once the crossword's complete.
- **See how the other player's doing.** A bar above the game races your lane against theirs,
  filling after every move: squares filled in Sudoku, layers sorted in Mad Lab, tiles flown in
  Hexes, points in Toy Blocks and Anagrams. It calls out each change of lead.
- **A dropped connection comes back.** Each phone checks the other's there every couple of
  seconds. If the link's lost it reconnects and sends again whatever didn't get through; if it
  can't within about half a minute, you're told they've left.
- **Watch their board in miniature.** Beside the lanes, a thumbnail of the other player's board
  updates after every move; tap it for a bigger look. Sudoku shows which squares they've
  filled, not the digits.
- **Android phones play iPhones.** They speak the same protocol. An Android phone has to be on
  the same Wi-Fi as the other one, though: the direct phone-to-phone link is Apple's own.
- **Matches don't touch your own games.** They run on a second engine with its own saves and
  stats (`Application Support/Futz/Match`), so the puzzle you're part-way through stays put.

## How it's built

    core/src/
      sudoku/
        board.rs        digits plus each empty cell's candidates
        solver.rs       brute force: the solution, and checking it's the only one
        technique.rs    the 19 rules: names, tiers, explanations; a Step
        techniques.rs   a finder for each rule
        grade.rs        solve simplest-rule-first; category = hardest rule used
        generate.rs     random grid, dig out symmetric pairs while unique
        bank.rs         the graded puzzle bank (bank/sudoku.txt)
        game.rs         a puzzle in play: entries, notes, undo, hints
      anagram/
        dictionary.rs   dict.db: the word list, every word some letters make, definitions
        definitions.rs  reading dict.db's words and what a word means
        game.rs         a puzzle in play: the letters, the words, what's found
      lab/
        flasks.rs       the pour rule, dealing a rack, a solver (depth-first, on the heap)
        game.rs         a rack in play: pours, undo, restart, hints that keep to a plan
      blocks/
        shapes.rs       the pieces (tetrominoes and the rest) in every orientation
        game.rs         the board, the hand, placing a piece, clearing lines, scoring
      hexes/
        board.rs        the honeycomb, the rule of a move, the board settling, dealing a board
        game.rs         a board in play: moves, undo, restart, the score
      bus/
        yard.rs         the queues, the depot and the stops; who boards what
        deal.rs         how hard each level is, dealing one, a solver
        game.rs         a game in play, level after level
      arrows/
        cube.rs         how the sides join, what's in an arrow's way, covering a cube
        game.rs         a cube in play: taps, misses, restart
      db.rs             SQLite: game in progress, results, puzzles dealt
      records.rs        beating your own best: what to say, and how big a win it is
      api/              what the app can call, one module per game
      ffi.rs            the C function Swift calls
      jni.rs            the same, for Kotlin (the `jni` feature)
    core/bank/sudoku.txt   ~60 puzzles per rule, made by examples/build_bank.rs
    core/words/dict.db     the SharpBlue dictionary: the anagram words and their definitions
                           (not in git: tools/fetch-dictionary.sh)
    App/                main.swift is the app; the rest is a library, FutzKit, that it and the tests link
      Core/             Engine (the FFI), Room (how much space a screen has), and Celebration
                        (the fireworks)
      Home/             the list of games, navigation
      Games/Sudoku/     service (typed API), store (screen logic), views, and the photo
                        reader (PuzzleScanner: Vision finds the grid and reads the digits)
      Games/Anagram/    service, store, views, and the letter wheel
      Games/Lab/        Mad Lab: service, store, views, the flask and the reagents
      Games/Blocks/     Toy Blocks: service, store, views, the wooden blocks
      Games/Hexes/      Hexes: service, store, views, the gem tiles and the night sky
      Games/Bus/        Bus Stop: service, store, views, the buses and how they drive, the people
      Games/Arrows/     Arrows: service, store, views, the cube (geometry, turning, drawing)
      History/          a game's past results on a graph, in that game's own look
      Match/            Head to Head: finding phones (Network framework), the
                        messages, who won, the lobby and the match bar
    Tests/              XCTest: the store against a fake, the real engine's contract
    android/app/src/
      main/kotlin/…/futz/
        core/           Engine (the JNI), fonts, the fireworks, and what the screens share
        home/ games/ history/ match/   as in App/, file for file where it can be
      test/             the stores against fakes, the real engine's contract, whole matches
      androidTest/      what needs a phone: Bonjour, and reading a printed puzzle
    tools/              icon, install to a phone or tablet, simulator

As in veyra, the Swift app links the engine as a static library and talks to it through a
single C function (`fz_call(method, json)`, see `core/include/futz_core.h` and `core/src/api/`).
All game logic lives in Rust. The Swift side shows what the engine reports after each move.
Each game has a typed service protocol (`SudokuService`), so the store and screens can be tested
against a fake. The Swift tests link the app's code as a library (`FutzKit`), so they call it
without launching the app.

Tests run at three levels:
- `cargo test` covers the engine. At every position along 150 generated solves, every rule's
  finder is checked never to place a wrong digit or cross off a right one. Each rule is also
  tested on a hand-built board. Every bank puzzle is re-graded. Puzzles are played start to
  finish by following only the hints, which must take exactly the rule they were graded with.
- XCTest covers the store: input, notes mode, hint levels and the clock. It also checks that
  the photo reader reads back every cell of a rendered, slightly rotated puzzle page.
- A contract test drives the real engine through the typed Swift service.

### The puzzle bank

Puzzles needing the rarer rules can take millions of attempts to find, so they're made ahead of
time and shipped in `core/bank/sudoku.txt`:

    cd core && cargo run --release --example build_bank -- <minutes> <per rule> <seed>

The builder keeps what the bank already has and tops each rule up to the limit, so run it
again with a new seed to fill a rare rule. Once every bank puzzle for a rule has been dealt, the
app tries to make a fresh one on the phone for a few seconds. If it can't, it deals a bank
puzzle again.

### Backgrounds that move

Embers, stars and bubbles go through `Ambient` (in Kotlin, `ambientClock`), which draws them a few
times a second and holds them still off the screen, in Low Power Mode (or the battery saver) and
when the phone's hot. Drawn every frame, they made phones hot. Anything else that moves by itself
should stop when it's done.

### iPad

The iPad runs the same screens, any way up. `Room` (`App/Core/Room.swift`) says how much space
there is, not which device it is, so an iPad sharing its screen gets the phone's layout when it's
narrow. On a wide screen Sudoku, Anagrams and Toy Blocks put their controls beside the board.
Bus Stop is laid out as for a phone and magnified. Front pages keep to a column
(`comfortableWidth`). An iPad's crosswords are dealt to fit either way up.

### Android

A separate app in Kotlin and Jetpack Compose over the same engine, which it calls through JNI
(`core/src/jni.rs`). It's laid out as the Swift one is (services, stores, views, `Room`), so a
change to one is easy to find in the other. What differs:

- **Fonts.** iOS's own (Baskerville, Chalkboard, Didot and so on) aren't on Android, so it ships
  the nearest free ones. Their licences are in `android/font-licences/`.
- **Scanning a puzzle.** Google's document camera and ML Kit in place of VisionKit and Vision.
  `GridFinder` finds the grid's corners, which Vision does by itself.
- **Head to Head.** `NsdManager` for Bonjour, and Bouncy Castle for TLS with a shared key, as
  Android's own TLS hasn't the cipher iOS offers. `match/SwiftEnum.kt` writes messages the way
  Swift's `Codable` does. If you change `MatchMessage` or `MatchFrame`, change both, and raise the
  protocol version in both.

Its version is `MARKETING_VERSION` in `project.yml`, the same as the iOS app's.

### Adding a game

Add `core/src/<game>/` and `core/src/api/<game>.rs` (methods prefixed `<game>.`, added to
`HANDLERS`), then `App/Games/<Game>/` with a service, a store and views. Finally, add an entry
and routes in `App/Home/HomeView.swift`. For Android, the same under
`android/app/src/main/kotlin/au/com/sharpblue/futz/games/`, with its routes in `home/Navigator.kt`,
`home/HomeScreen.kt` and `MainActivity.kt`.

For its past games to be graphed, give the engine module a `history()` and add it to
`core/src/api/history.rs`, `PastGame` and its look (`History/`, in both apps).

To have a beaten best celebrated, record results with `Core::finish`, and put `.theEnd()` (in
Kotlin, `TheEnd()`) on what the game shows when it's over.

## Building

You need Rust (via rustup) with the iOS targets, Xcode 27 or later, and XcodeGen:

    rustup target add aarch64-apple-ios aarch64-apple-ios-sim
    brew install xcodegen
    xcodegen generate
    open Futz.xcodeproj

Xcode builds the engine itself in a build phase (`scripts/build-rust.sh`).

Anagrams uses the SharpBlue dictionary (`dict.db`, lexora's `db/dictionary.db`) for its words
and definitions. Its words are Collins Scrabble Words, which Collins licenses, so it isn't in git.
The app ships it, so fetch it before building:

    tools/fetch-dictionary.sh   # needs ssh access to hobleyd/lexora on GitHub

    cd core && cargo test        # the engine's tests (Rust)
    xcodebuild test -project Futz.xcodeproj -scheme Futz \
      -destination 'platform=iOS Simulator,name=iPhone 18 Pro'   # the app's tests (Swift)

To run it:

    tools/sim.sh                          # in the simulator
    tools/ios-device.sh                   # on the one paired iPhone or iPad
    tools/ios-device.sh "<name or UDID>"

`ios-device.sh` installs with `xcrun devicectl`, which installs over the existing app and keeps
its data. Never uninstall Futz to reinstall it: that deletes your game in progress and stats.

### Android

You need the Android SDK with NDK 28.2.13676358 (Android Studio installs both), and Rust with
the Android targets. Gradle builds the engine itself (`scripts/build-rust-android.sh`).

    rustup target add aarch64-linux-android x86_64-linux-android

    tools/android-device.sh               # release build, on the one connected phone
    tools/android-debug.sh                # debug build, on a phone or emulator
    tools/android-debug.sh FUTZ_DEBUG_LAB=chemist   # straight to a screen: see DebugLaunch.kt

Both install over the top, which keeps the app's data. A release is signed with the key that
`android/key.properties` describes (`keyAlias`, `keyPassword`, `storeFile`, `storePassword`; not in
git), or with the debug key if there isn't one.

    cd android
    ./gradlew :app:testDebugUnitTest            # on this computer, engine and all
    ./gradlew :app:connectedDebugAndroidTest    # on a phone or emulator; uninstalls Futz after

The last deletes Futz's data on that phone, so use an emulator. To play the Android match code
against the real iOS app, build that into a simulator, then:

    FUTZ_INTEROP=<simulator UDID> ./gradlew :app:testDebugUnitTest --tests '*MatchInteropTest'

## Releases

Every push to `main` runs `.github/workflows/release.yml`. It tests the engine, builds both apps,
runs their tests, uploads a signed iOS build to TestFlight, and attaches a signed
`futz-<version>-release.apk` to the GitHub release for the version in `project.yml`, making the
release if there isn't one. Pushing again without a new version replaces that APK. Pull requests
run the tests and the builds only.

Each job fetches the dictionary from the private lexora repo's `db/dictionary.db`, with a
read-only deploy key whose private half is the `LEXORA_DEPLOY_KEY` secret. The APK includes that
dictionary. The iOS build number is the workflow run number. Releasing needs these repository
secrets, named as in the other apps:

| Secret | Contents |
|---|---|
| `IOS_DIST_CERT_P12` | Apple Distribution certificate and key, as base64 of the `.p12` |
| `IOS_DIST_CERT_PASSWORD` | Password of that `.p12` |
| `IOS_PROVISIONING_PROFILE_B64` | App Store profile named `Futz App Store` for `au.com.sharpblue.futz`, base64 |
| `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` | App Store Connect API key used for the upload |
| `KEY_BASE_64`, `KEY_ALIAS`, `KEY_PASSWORD` | Android signing keystore as base64, its key's alias, and the password of both |

Push them from `../ansible` like the other apps. Add `hobleyd/futz` with
`credentials: [distribution, asc_key]` to `roles/apple_signing/defaults/main.yml`, then run
`scripts/add_provisioning_profile.sh <profile> --repo hobleyd/futz --secret IOS_PROVISIONING_PROFILE_B64`.
The upload also needs an App ID and an app record for `au.com.sharpblue.futz` in App Store
Connect.

The Android key is SharpBlue's shared one, which ishtar's playbook pushes (`roles/android_signing`).
Don't change it, because Android won't install an update signed with a different one.

## Known limits

- **Grading is simplest-rule-first.** A puzzle filed under X-Wing used an X-Wing when nothing
  easier worked. Another solving order might avoid it, as with every rule-based grader.
- **Unique Rectangle assumes one solution.** That holds for every puzzle Futz deals and every
  puzzle it accepts, since it checks typed-in puzzles first.
- **Beyond the rules.** Puzzles that need chains (X-Chains, AICs, forcing nets) aren't dealt.
  Typed-in ones can be played, but once the rules run out the hint says no rule here gets
  further.
