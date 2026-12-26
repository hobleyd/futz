use super::crossword::{lay_out, Crossword, Limits};
use super::dictionary::Dictionary;
use super::game::{Game, Guess};
use crate::rng::Rng;
use std::path::PathBuf;
use std::sync::OnceLock;

pub fn dictionary_path() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("words/dict.db")
}

/// The SharpBlue dictionary, read once for every test.
pub fn dictionary() -> &'static Dictionary {
    static DICT: OnceLock<Dictionary> = OnceLock::new();
    DICT.get_or_init(|| {
        Dictionary::open(&dictionary_path()).expect("core/words/dict.db is missing: run tools/fetch-dictionary.sh")
    })
}

#[test]
fn the_word_list_is_sorted_lower_case_letters() {
    let d = dictionary();
    assert!(d.len() > 280_000, "{} words", d.len());
    let words: Vec<&str> = d.words().collect();
    assert!(words.windows(2).all(|p| p[0] < p[1]));
    assert!(words.iter().all(|w| !w.is_empty() && w.bytes().all(|b| b.is_ascii_lowercase())));
}

#[test]
fn it_has_the_words_from_each_edition() {
    // CSW15, CSW19 and CSW24 additions, and one CSW12 word the SharpBlue list kept.
    for w in ["aa", "qi", "zyzzyva", "ok", "yowza", "adorbs", "aegyo", "abomasuses"] {
        assert!(dictionary().is_word(w), "{w}");
    }
    assert!(!dictionary().is_word("qz"));
    assert!(!dictionary().is_word("Cat"));
}

#[test]
fn words_from_finds_every_word_shortest_first() {
    let found = dictionary().words_from("tsar", 3);
    for w in ["art", "rat", "tar", "sat", "arts", "rats", "star", "tars", "tsar"] {
        assert!(found.contains(&w), "{w}");
    }
    assert!(!found.contains(&"at"), "too short");
    assert!(!found.contains(&"tatt"), "two t's");
    assert!(found.windows(2).all(|p| (p[0].len(), p[0]) < (p[1].len(), p[1])));
}

#[test]
fn a_puzzle_from_start_to_finish() {
    let mut rng = Rng::seeded(1);
    let mut game = Game::dealt("x".into(), "stare", dictionary(), &mut rng);
    game.lay_out(Limits::default(), &mut rng);
    assert_ne!(game.letters, "stare");
    let mut sorted: Vec<u8> = game.letters.bytes().collect();
    sorted.sort();
    assert_eq!(sorted, b"aerst");

    assert!(game.view().words.iter().all(|w| w.word.is_none()), "nothing shown until found");
    assert_eq!(game.guess("tea"), Guess::Found);
    assert_eq!(game.guess("TEA"), Guess::AlreadyFound);
    assert_eq!(game.guess("at"), Guess::TooShort);
    assert_eq!(game.guess("tees"), Guess::NotTheLetters);
    assert_eq!(game.guess("aest"), Guess::NotAWord);
    let view = game.view();
    assert_eq!(view.found, 1);
    assert_eq!(view.words.iter().filter_map(|w| w.word.as_deref()).collect::<Vec<_>>(), ["tea"]);
    assert!(view.source_word.is_none());

    // The crossword's words complete it; the rest only score.
    let grid: Vec<String> = game.grid.placements.iter().map(|p| p.word.clone()).collect();
    let (last, before) = grid.split_last().unwrap();
    for w in before {
        game.guess(w);
    }
    assert!(!game.finished());
    game.guess(last);
    assert!(game.completed());
    let view = game.view();
    assert!(view.finished && view.completed && !view.revealed);
    assert_eq!(view.grid_found, view.grid_total);
    assert_eq!(view.blanks, 0);
    assert_eq!(view.source_word.as_deref(), Some("stare"));
    let score = game.score();
    game.give_up();
    assert!(!game.revealed, "nothing to give up once it's completed");

    // The next puzzle carries the score over.
    let mut next = Game::dealt("y".into(), "plates", dictionary(), &mut rng);
    next.lay_out(Limits::default(), &mut rng);
    next.follows(&game);
    assert_eq!(next.score(), score);
    let view = next.view();
    assert_eq!((view.score, view.carried, view.puzzle), (score, score, 2));
    next.guess("tap");
    assert_eq!(next.score(), score + next.points("tap") as i64);
}

#[test]
fn words_score_a_point_a_letter_or_two_off_the_grid() {
    let mut rng = Rng::seeded(4);
    let mut game = Game::dealt("x".into(), "plates", dictionary(), &mut rng);
    game.lay_out(Limits { cols: 6, rows: 3 }, &mut rng);
    let on = game.grid.placements[0].word.clone();
    let off = game.words.iter().find(|w| !game.grid.contains(w)).expect("a word that doesn't fit").clone();
    game.guess(&on);
    game.guess(&off);
    assert_eq!(game.score(), (on.len() + off.len() * 2) as i64);
    let view = game.view();
    assert_eq!(view.score, game.score());
    let off_view = view.words.iter().find(|w| w.word.as_deref() == Some(off.as_str())).unwrap();
    assert!(!off_view.in_grid);
    assert_eq!(off_view.points, off.len() * 2);
}

#[test]
fn showing_a_letter_costs_the_blank_squares_of_its_words() {
    let mut rng = Rng::seeded(7);
    let mut game = Game::dealt("x".into(), "plates", dictionary(), &mut rng);
    game.lay_out(Limits::default(), &mut rng);
    // A word with a square of its own and a square where another crosses it.
    let through = |game: &Game, at: (usize, usize)| game.grid.placements.iter().filter(|p| p.cells().any(|c| c == at)).count();
    let first = game
        .grid
        .placements
        .iter()
        .find(|p| p.cells().any(|at| through(&game, at) == 1) && p.cells().any(|at| through(&game, at) == 2))
        .expect("a word with both")
        .clone();
    let lone = first.cells().find(|&at| through(&game, at) == 1).unwrap();
    let crossing = first.cells().find(|&at| through(&game, at) == 2).unwrap();
    let down = game.grid.placements.iter().find(|p| p.word != first.word && p.cells().any(|c| c == crossing)).unwrap().word.len();
    assert_eq!(game.letter_cost(lone.0, lone.1), first.word.len());
    assert_eq!(game.letter_cost(crossing.0, crossing.1), first.word.len() + down);

    game.show_letter(lone.0, lone.1).unwrap();
    let cost = first.word.len() as i64;
    assert_eq!(game.score(), -cost, "a score can go below nothing");
    game.show_letter(lone.0, lone.1).unwrap();
    assert_eq!(game.score(), -cost, "showing it again is free");
    game.show_letter(crossing.0, crossing.1).unwrap();
    let cost = cost + (first.word.len() - 1 + down) as i64;
    assert_eq!(game.score(), -cost, "the square already showing isn't charged for");
    let view = game.view();
    assert_eq!(view.grid.shown.len(), 2);
    let k = first.cells().position(|at| at == lone).unwrap();
    assert_eq!(view.grid.shown[0].letter, first.word[k..k + 1]);

    game.guess(&first.word);
    let other = first.cells().find(|&at| at != lone && at != crossing).unwrap();
    game.show_letter(other.0, other.1).unwrap();
    assert_eq!(game.score(), first.word.len() as i64 - cost, "a letter you've found is free");

    // A word crossing it has one square fewer to pay for.
    let across = game.grid.placements.iter().find(|p| p.word != first.word && p.cells().any(|c| c == crossing)).unwrap().clone();
    let blank = across.cells().find(|&at| at != crossing && through(&game, at) == 1).expect("a square of its own");
    assert_eq!(game.letter_cost(blank.0, blank.1), down - across.cells().filter(|&at| first.cells().any(|c| c == at)).count());

    // A save from before the prices were kept charges the words' full lengths.
    let mut old = serde_json::to_value(&game).unwrap();
    old.as_object_mut().unwrap().remove("paid");
    let old: Game = serde_json::from_value(old).unwrap();
    assert_eq!(old.score(), first.word.len() as i64 - cost - 1);

    assert!(game.show_letter(game.grid.rows + 3, 0).is_err(), "off the grid");
    game.give_up();
    assert!(game.show_letter(first.row, first.col).is_err(), "it's over");
}

/// Checks `grid` is a proper crossword of some of `words`: every run of two
/// or more letters is one of its words, they all join up, and it fits.
fn check_crossword(grid: &Crossword, words: &[String], limits: Limits) {
    assert!(grid.cols <= limits.cols.max(words.iter().map(String::len).max().unwrap()), "{} cols", grid.cols);
    assert!(grid.rows <= limits.rows, "{} rows", grid.rows);
    let mut cells = vec![vec![b'.'; grid.cols]; grid.rows];
    for p in &grid.placements {
        assert!(words.contains(&p.word), "{} isn't one of the words", p.word);
        for ((r, c), ch) in p.cells().zip(p.word.bytes()) {
            assert!(cells[r][c] == b'.' || cells[r][c] == ch, "{} clashes at {r},{c}", p.word);
            cells[r][c] = ch;
        }
    }
    let mut runs = Vec::new();
    for row in &cells {
        for run in row.split(|&b| b == b'.') {
            if run.len() > 1 {
                runs.push((String::from_utf8(run.to_vec()).unwrap(), true));
            }
        }
    }
    for c in 0..grid.cols {
        let col: Vec<u8> = cells.iter().map(|row| row[c]).collect();
        for run in col.split(|&b| b == b'.') {
            if run.len() > 1 {
                runs.push((String::from_utf8(run.to_vec()).unwrap(), false));
            }
        }
    }
    let mut placed: Vec<(String, bool)> = grid.placements.iter().map(|p| (p.word.clone(), p.across)).collect();
    placed.sort();
    runs.sort();
    let picture = cells.iter().map(|r| String::from_utf8(r.clone()).unwrap()).collect::<Vec<_>>().join("\n");
    assert_eq!(runs, placed, "\n{picture}");

    // Every word crosses into the rest.
    let mut joined = vec![0usize];
    let mut grew = true;
    while grew {
        grew = false;
        for (i, p) in grid.placements.iter().enumerate() {
            if joined.contains(&i) {
                continue;
            }
            let touches = joined.iter().any(|&j| p.cells().any(|a| grid.placements[j].cells().any(|b| a == b)));
            if touches {
                joined.push(i);
                grew = true;
            }
        }
    }
    assert_eq!(joined.len(), grid.placements.len(), "\n{picture}");
}

#[test]
fn the_crossword_starts_with_the_longest_word_and_fits() {
    for (seed, word) in ["stare", "plates", "strange", "trainees", "abdominal", "personality"].iter().enumerate() {
        let words: Vec<String> = dictionary().words_from(word, 3).into_iter().map(String::from).collect();
        let limits = Limits { cols: 12, rows: 9 };
        let grid = lay_out(&words, limits, &mut Rng::seeded(seed as u64));
        assert_eq!(grid.placements[0].word.len(), word.len(), "{word}");
        assert!(grid.placements[0].across);
        assert!(grid.placements.len() > 3, "{word}: only {} words", grid.placements.len());
        check_crossword(&grid, &words, limits);
    }
}

#[test]
fn a_tight_grid_holds_fewer_words_longest_first() {
    let words: Vec<String> = dictionary().words_from("trainees", 3).into_iter().map(String::from).collect();
    let roomy = lay_out(&words, Limits { cols: 14, rows: 12 }, &mut Rng::seeded(5));
    let tight = lay_out(&words, Limits { cols: 8, rows: 3 }, &mut Rng::seeded(5));
    check_crossword(&tight, &words, Limits { cols: 8, rows: 3 });
    assert!(tight.placements.len() < roomy.placements.len());
    assert!(tight.rows <= 3 && tight.cols <= 8);
}

#[test]
fn a_grid_is_at_least_as_wide_as_the_longest_word() {
    let words: Vec<String> = dictionary().words_from("personality", 3).into_iter().map(String::from).collect();
    let grid = lay_out(&words, Limits { cols: 5, rows: 5 }, &mut Rng::seeded(6));
    assert_eq!(grid.cols.max(11), grid.cols);
    check_crossword(&grid, &words, Limits { cols: 5, rows: 5 });
}

#[test]
fn giving_up_shows_every_word_for_a_point_a_blank_square() {
    let mut rng = Rng::seeded(2);
    let mut game = Game::dealt("x".into(), "plates", dictionary(), &mut rng);
    game.lay_out(Limits::default(), &mut rng);
    game.carried = 40;
    let squares: std::collections::BTreeSet<(usize, usize)> = game.grid.placements.iter().flat_map(|p| p.cells()).collect();
    assert_eq!(game.blanks(), squares.len());
    let word = game.grid.placements[0].clone();
    game.guess(&word.word);
    let blanks = squares.len() - word.word.len();
    assert_eq!(game.blanks(), blanks, "a word found fills its squares");
    let lone = squares.iter().copied().find(|&at| !word.cells().any(|c| c == at)).expect("a square off the first word");
    game.show_letter(lone.0, lone.1).unwrap();
    assert_eq!(game.blanks(), blanks - 1, "so does a letter shown");
    let before = game.score();
    game.give_up();
    assert!(game.finished() && !game.completed());
    assert_eq!(game.score(), before - (blanks - 1) as i64);
    let view = game.view();
    assert!(view.words.iter().all(|w| w.word.is_some()));
    assert_eq!(view.words.iter().filter(|w| w.found).count(), 1);
    assert_eq!(view.blanks, blanks - 1);
}

#[test]
fn your_own_letters() {
    let mut rng = Rng::seeded(3);
    let game = Game::entered("x".into(), " Q-u e,e n ", dictionary(), Limits::default(), &mut rng).unwrap();
    assert_eq!(game.letters.len(), 5);
    assert!(game.words.contains(&"queen".to_string()));
    assert!(Game::entered("x".into(), "ab", dictionary(), Limits::default(), &mut rng).is_err());
    assert!(Game::entered("x".into(), "qqqx", dictionary(), Limits::default(), &mut rng).is_err());
    assert!(Game::entered("x".into(), &"e".repeat(16), dictionary(), Limits::default(), &mut rng).is_err());
}

mod definitions {
    use super::dictionary;
    use crate::anagram::definitions::Definition;

    fn senses(d: &Definition) -> Vec<&str> {
        d.senses.iter().map(|s| s.text.as_str()).collect()
    }

    #[test]
    fn a_word_with_meanings_and_examples() {
        let d = dictionary().define("School").unwrap();
        assert_eq!(d.word, "school");
        assert!(senses(&d).contains(&"a large group of fish"));
        let fish = d.senses.iter().find(|s| s.text == "a large group of fish").unwrap();
        assert_eq!(fish.examples, ["a school of small glittering fish swam by"]);
    }

    #[test]
    fn a_form_of_another_word_links_to_it() {
        let d = dictionary().define("rounds").unwrap();
        let link = &d.links[0];
        assert_eq!(link.relation, "Plural of");
        assert_eq!(link.definition.word, "round");
        assert!(senses(&link.definition).contains(&"having a circular shape"));

        // Two steps: unmerriest → merriest → merry.
        let d = dictionary().define("unmerriest").unwrap();
        assert_eq!(d.links[0].relation, "Opposite of");
        assert_eq!(d.links[0].definition.links[0].relation, "Superlative of");
    }

    #[test]
    fn a_variant_with_a_note() {
        let d = dictionary().define("ake").unwrap();
        assert_eq!(d.links[0].relation, "Another word for");
        assert_eq!(d.links[0].definition.word, "ache");
        assert_eq!(d.links[0].note.as_deref(), Some("obsolete"));
    }

    #[test]
    fn unknown_or_undefined_words_come_back_empty() {
        let d = dictionary().define("qqqq").unwrap();
        assert!(d.senses.is_empty() && d.links.is_empty());
    }

    #[test]
    fn see_also_finds_the_word_referred_to() {
        use crate::anagram::definitions::see_also;
        assert_eq!(see_also(" See Voodoo."), ["voodoo"]);
        assert_eq!(see_also("Food. [Obs.] See Cates."), ["cates"]);
        assert_eq!(see_also(" See Astrofel. [Obs.]"), ["astrofel"]);
        assert_eq!(see_also(" See 1st Warble, 1 (b)."), ["warble"]);
        assert_eq!(see_also("See Burying beetle, under Bury, v. t."), ["bury"]);
        assert_eq!(see_also("by carding it. See the Note under Card, v. t."), ["card"]);
        assert_eq!(see_also("A cayman. See Yacare. Also see Alligator."), ["yacare"]);
        assert_eq!(see_also("someone who goes to see movies"), Vec::<String>::new());
        assert_eq!(see_also("Overseen. See Rhizopoda; also Mica."), ["rhizopoda"]);
        assert_eq!(see_also(" A sunk fence. See Ha-ha. Mason."), ["haha"]);
    }

    #[test]
    fn marked_links_find_the_word_and_leave_the_text_to_show() {
        use crate::anagram::definitions::marked_links;
        assert_eq!(marked_links("Variant spelling of [[subpoena]]."), (vec!["subpoena".to_string()], "Variant spelling of subpoena.".to_string()));
        assert_eq!(marked_links(" A sunk fence. See [[haha|Ha-ha]]. Mason."), (vec!["haha".to_string()], " A sunk fence. See Ha-ha. Mason.".to_string()));
        assert_eq!(
            marked_links("See [[Lecythis]], and [[monkeypot|Monkey-pot]]."),
            (vec!["lecythis".to_string(), "monkeypot".to_string()], "See Lecythis, and Monkey-pot.".to_string())
        );
        assert_eq!(marked_links("an unclosed [[link"), (vec![], "an unclosed [[link".to_string()));
    }

    #[test]
    fn a_see_reference_shows_that_words_definition() {
        let d = dictionary().define("subpena").unwrap();
        let see = d.links.iter().find(|l| l.relation == "See").expect("a See link");
        assert_eq!(see.definition.word, "subpoena");
        assert!(!see.definition.senses.is_empty());
    }
}
