use super::Core;
use crate::db::Db;
use crate::rng::Rng;
use serde_json::{json, Value};

fn core() -> Core {
    Core::with_db(std::env::temp_dir(), Db::in_memory().unwrap(), Rng::seeded(3))
}

fn call(core: &Core, method: &str, args: Value) -> Value {
    core.call(method, &args).unwrap_or_else(|e| panic!("{method}: {e}"))
}

fn first_empty(game: &Value) -> usize {
    game["cells"].as_array().unwrap().iter().position(|c| c["value"] == 0).unwrap()
}

#[test]
fn catalog_lists_every_rule_by_tier() {
    let core = core();
    let cat = call(&core, "sudoku.catalog", json!({}));
    let tiers = cat["tiers"].as_array().unwrap();
    assert_eq!(tiers.len(), 6);
    let rules: usize = tiers.iter().map(|t| t["rules"].as_array().unwrap().len()).sum();
    assert_eq!(rules, 19);
    assert_eq!(tiers[0]["rules"][0]["technique"]["id"], "full_house");
    assert_eq!(cat["in_progress"], false);
}

#[test]
fn a_game_from_start_to_finish() {
    let core = core();
    assert!(call(&core, "sudoku.current", json!({})).is_null());
    let game = call(&core, "sudoku.new", json!({ "technique": "x_wing" }));
    assert_eq!(game["technique"]["id"], "x_wing");
    assert_eq!(game["source"], "bank");
    assert_eq!(call(&core, "sudoku.current", json!({}))["id"], game["id"]);

    let cell = first_empty(&game);
    let after = call(&core, "sudoku.note", json!({ "cell": cell, "digit": 4, "elapsed": 12.5 }));
    assert_eq!(after["cells"][cell]["notes"], json!([4]));
    assert_eq!(after["elapsed"], 12.5);
    let after = call(&core, "sudoku.undo", json!({}));
    assert_eq!(after["cells"][cell]["notes"], json!([]));

    let out = call(&core, "sudoku.hint", json!({}));
    assert!(out["hint"]["title"].as_str().unwrap().starts_with("Next rule"));
    assert_eq!(out["game"]["hints"], 1);

    // Solve it: place every digit of the solution.
    let solution = {
        let p = crate::sudoku::parse(game["puzzle"].as_str().unwrap()).unwrap();
        crate::sudoku::solver::unique_solution(&p).unwrap()
    };
    let mut last = Value::Null;
    for (c, cell) in game["cells"].as_array().unwrap().iter().enumerate() {
        if cell["value"] == 0 {
            last = call(&core, "sudoku.place", json!({ "cell": c, "digit": solution[c], "elapsed": 300 }));
        }
    }
    assert_eq!(last["solved"], true);
    assert!(call(&core, "sudoku.current", json!({})).is_null(), "a solved game isn't kept");

    let cat = call(&core, "sudoku.catalog", json!({}));
    let x = cat["tiers"].as_array().unwrap().iter().flat_map(|t| t["rules"].as_array().unwrap().iter()).find(|r| r["technique"]["id"] == "x_wing").unwrap().clone();
    assert_eq!(x["solved"], 1);
    assert_eq!(x["clean"], 0);
    assert_eq!(x["best_seconds"], 300.0);
}

#[test]
fn new_doesnt_repeat_a_puzzle() {
    let core = core();
    let a = call(&core, "sudoku.new", json!({ "technique": "hidden_single" }));
    let b = call(&core, "sudoku.new", json!({ "technique": "hidden_single" }));
    assert_ne!(a["puzzle"], b["puzzle"]);
}

#[test]
fn grading_and_entering_a_puzzle() {
    let core = core();
    let easy = "003020600900305001001806400008102900700000008006708200002609500800203009005010300";
    let g = call(&core, "sudoku.grade", json!({ "puzzle": easy }));
    assert_eq!(g["solved_by_rules"], true);
    assert!(g["uses"].as_array().unwrap().len() >= 1);
    let game = call(&core, "sudoku.enter", json!({ "puzzle": easy }));
    assert_eq!(game["source"], "entered");
    assert!(core.call("sudoku.grade", &json!({ "puzzle": "12" })).is_err());
    assert!(core.call("sudoku.place", &json!({ "cell": 2, "digit": 1 })).is_err(), "givens can't be changed");
}

#[test]
fn unknown_methods_and_bad_arguments_are_errors() {
    let core = core();
    assert!(core.call("nope", &json!({})).is_err());
    assert!(core.call("sudoku.nope", &json!({})).is_err());
    assert!(core.call("sudoku.new", &json!({ "technique": "guessing" })).is_err());
    assert!(core.call("sudoku.place", &json!({})).is_err(), "no game yet");
}

#[test]
fn every_rule_has_an_example() {
    let core = core();
    for t in crate::sudoku::technique::Technique::ALL {
        let e = call(&core, "sudoku.example", json!({ "technique": t.id() }));
        assert_eq!(e["technique"]["id"], t.id());
        assert_eq!(e["cells"].as_array().unwrap().len(), 81);
        assert!(!e["caption"].as_str().unwrap().is_empty());
    }
    assert!(core.call("sudoku.example", &json!({ "technique": "nope" })).is_err());
}

/// `args` with the path of the test dictionary (dict.db).
fn with_dict(mut args: Value) -> Value {
    args["dictionary"] = json!(crate::anagram::tests::dictionary_path());
    args
}

#[test]
fn an_anagram_puzzle_through_the_api() {
    let core = core();
    let cat = call(&core, "anagram.catalog", with_dict(json!({})));
    assert_eq!(cat["in_progress"], false);
    assert_eq!(cat["lengths"][0]["length"], 4);
    assert!(cat["dictionary_size"].as_u64().unwrap() > 280_000);
    assert!(call(&core, "anagram.current", json!({})).is_null());

    let game = call(&core, "anagram.new", with_dict(json!({ "length": 7 })));
    assert_eq!(game["letters"].as_str().unwrap().len(), 7);
    assert!(game["total"].as_u64().unwrap() >= 7);
    assert!(game["source_word"].is_null());
    assert_eq!(call(&core, "anagram.current", json!({}))["id"], game["id"]);

    let out = call(&core, "anagram.guess", json!({ "word": "zzz" }));
    assert_eq!(out["result"], "not_the_letters");
    let revealed = call(&core, "anagram.reveal", json!({}));
    assert_eq!(revealed["finished"], true);
    assert!(revealed["source_word"].is_string());
    assert!(call(&core, "anagram.current", json!({})).is_null(), "a finished puzzle's save is cleared");
    let cat = call(&core, "anagram.catalog", with_dict(json!({})));
    assert_eq!(cat["lengths"][3]["played"], 1);
    assert_eq!(cat["lengths"][3]["completed"], 0);
}

#[test]
fn finding_every_word_of_your_own_letters() {
    let core = core();
    let game = call(&core, "anagram.enter", with_dict(json!({ "letters": "cat" })));
    assert_eq!(game["source"], "entered");
    assert_eq!(game["total"], 2, "act, cat");
    for (i, w) in ["act", "cat"].iter().enumerate() {
        let out = call(&core, "anagram.guess", json!({ "word": w }));
        assert_eq!(out["result"], "found", "{w}");
        assert_eq!(out["game"]["finished"], i == 1);
    }
    assert!(call(&core, "anagram.current", json!({})).is_null());
    assert!(core.call("anagram.guess", &json!({ "word": "cat" })).is_err(), "nothing in progress");
    assert!(core.call("anagram.enter", &with_dict(json!({ "letters": "x" }))).is_err());
}

#[test]
fn anagram_calls_need_the_dictionary() {
    let core = core();
    assert!(core.call("anagram.new", &json!({ "length": 5 })).is_err());
    let err = core.call("anagram.new", &json!({ "length": 5, "dictionary": "/no/such/dict.db" })).unwrap_err();
    assert!(err.message.contains("no dictionary"), "{err}");
    let d = call(&core, "anagram.define", with_dict(json!({ "word": "teas" })));
    assert_eq!(d["links"][0]["relation"], "Plural of");
}
