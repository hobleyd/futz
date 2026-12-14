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

    for w in game.words.clone() {
        game.guess(&w);
    }
    assert!(game.completed());
    let view = game.view();
    assert!(view.finished && !view.revealed);
    assert_eq!(view.source_word.as_deref(), Some("stare"));
}

#[test]
fn revealing_shows_every_word() {
    let mut game = Game::dealt("x".into(), "plates", dictionary(), &mut Rng::seeded(2));
    game.guess("tap");
    game.reveal();
    assert!(game.finished() && !game.completed());
    let view = game.view();
    assert!(view.words.iter().all(|w| w.word.is_some()));
    assert_eq!(view.words.iter().filter(|w| w.found).count(), 1);
}

#[test]
fn your_own_letters() {
    let mut rng = Rng::seeded(3);
    let game = Game::entered("x".into(), " Q-u e,e n ", dictionary(), &mut rng).unwrap();
    assert_eq!(game.letters.len(), 5);
    assert!(game.words.contains(&"queen".to_string()));
    assert!(Game::entered("x".into(), "ab", dictionary(), &mut rng).is_err());
    assert!(Game::entered("x".into(), "qqqx", dictionary(), &mut rng).is_err());
    assert!(Game::entered("x".into(), &"e".repeat(16), dictionary(), &mut rng).is_err());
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
    fn a_see_reference_shows_that_words_definition() {
        let d = dictionary().define("subpena").unwrap();
        let see = d.links.iter().find(|l| l.relation == "See").expect("a See link");
        assert_eq!(see.definition.word, "subpoena");
        assert!(!see.definition.senses.is_empty());
    }
}
