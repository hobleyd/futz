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
    let filled = call(&core, "sudoku.auto_notes", json!({}));
    let digit = filled["cells"][cell]["notes"][0].clone();
    call(&core, "sudoku.undo", json!({}));
    let after = call(&core, "sudoku.note", json!({ "cell": cell, "digit": digit, "elapsed": 12.5 }));
    assert_eq!(after["cells"][cell]["notes"], json!([digit]));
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
    assert!(core.call("anagram.next", &with_dict(json!({}))).is_err(), "not till it's completed");
    let over = call(&core, "anagram.give_up", json!({}));
    assert_eq!(over["finished"], true);
    assert_eq!(over["completed"], false);
    assert!(over["source_word"].is_string());
    assert_eq!(over["score"], -over["blanks"].as_i64().unwrap(), "a point a blank square");
    assert!(call(&core, "anagram.current", json!({})).is_null(), "a game given up's save is cleared");
    let cat = call(&core, "anagram.catalog", with_dict(json!({})));
    assert_eq!(cat["lengths"][3]["played"], 1);
    assert_eq!(cat["lengths"][3]["completed"], 0);
}

#[test]
fn a_completed_puzzle_goes_on_to_the_next() {
    let core = core();
    let game = call(&core, "anagram.new", with_dict(json!({ "length": 5 })));
    // The crossword's words, from the save.
    let saved: crate::anagram::game::Game = serde_json::from_str(&core.db().load("anagram").unwrap().unwrap()).unwrap();
    let mut done = Value::Null;
    for p in &saved.grid.placements {
        done = call(&core, "anagram.guess", json!({ "word": p.word }))["game"].clone();
    }
    assert_eq!(done["completed"], true);
    let score = done["score"].as_i64().unwrap();
    assert!(score > 0);
    assert_eq!(call(&core, "anagram.current", json!({}))["id"], game["id"], "kept till the next is dealt");
    call(&core, "anagram.give_up", json!({}));
    assert_eq!(call(&core, "anagram.current", json!({}))["completed"], true, "nothing to give up");

    let next = call(&core, "anagram.next", with_dict(json!({ "cols": 9, "rows": 6 })));
    assert_ne!(next["id"], game["id"]);
    assert_eq!(next["letters"].as_str().unwrap().len(), 5);
    assert_eq!((next["score"].as_i64(), next["carried"].as_i64(), next["puzzle"].as_u64()), (Some(score), Some(score), Some(2)));
    let cat = call(&core, "anagram.catalog", with_dict(json!({})));
    assert_eq!(cat["lengths"][1]["played"], 1);
    assert_eq!(cat["lengths"][1]["completed"], 1);
    assert!(cat["lengths"][1]["best_score"].is_null(), "the game's not over");

    let over = call(&core, "anagram.give_up", json!({}));
    assert_eq!(over["score"].as_i64().unwrap(), score - over["blanks"].as_i64().unwrap());
    let cat = call(&core, "anagram.catalog", with_dict(json!({})));
    assert_eq!(cat["lengths"][1]["played"], 2);
    assert_eq!(cat["lengths"][1]["completed"], 1);
    let best = over["score"].as_i64().unwrap();
    assert_eq!(cat["lengths"][1]["best_score"], if best > 0 { json!(best) } else { Value::Null });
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
        assert_eq!(out["game"]["completed"], i == 1);
    }
    let next = call(&core, "anagram.next", with_dict(json!({})));
    assert_eq!((next["source"].as_str(), next["letters"].as_str().map(str::len)), (Some("dealt"), Some(3)));
    assert_eq!(next["carried"], 6);
    call(&core, "anagram.abandon", json!({}));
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

#[test]
fn a_lab_rack_through_the_api() {
    let core = core();
    let cat = call(&core, "lab.catalog", json!({}));
    assert_eq!(cat["in_progress"], false);
    let levels = cat["levels"].as_array().unwrap();
    assert_eq!(levels.len(), 6);
    assert_eq!(levels[0]["level"]["id"], "apprentice");
    assert_eq!(levels[0]["level"]["flasks"], 6);
    assert!(levels[0]["best_moves"].is_null());
    assert!(call(&core, "lab.current", json!({})).is_null());

    let game = call(&core, "lab.new", json!({ "level": "apprentice" }));
    assert_eq!(game["flasks"].as_array().unwrap().len(), 6);
    assert_eq!(game["capacity"], 4);
    assert_eq!(game["moves"], 0);
    assert_eq!(call(&core, "lab.current", json!({}))["id"], game["id"]);

    // A pour that can't happen moves nothing.
    let out = call(&core, "lab.pour", json!({ "from": 4, "to": 0 }));
    assert_eq!(out["poured"], 0, "flask 4 is a spare, empty");

    // Follow the hints to the end.
    let mut last = game;
    for _ in 0..200 {
        let out = call(&core, "lab.hint", json!({}));
        assert_eq!(out["hint"]["kind"], "pour");
        let (from, to) = (out["hint"]["from"].clone(), out["hint"]["to"].clone());
        let out = call(&core, "lab.pour", json!({ "from": from, "to": to }));
        assert!(out["poured"].as_u64().unwrap() > 0);
        last = out["game"].clone();
        if last["solved"] == true {
            break;
        }
    }
    assert_eq!(last["solved"], true);
    assert!(call(&core, "lab.current", json!({})).is_null(), "a solved rack's save is cleared");
    let cat = call(&core, "lab.catalog", json!({}));
    assert_eq!(cat["levels"][0]["solved"], 1);
    assert_eq!(cat["levels"][0]["clean"], 0);
    assert_eq!(cat["levels"][0]["best_moves"], last["moves"]);
}

#[test]
fn lab_undo_restart_and_errors() {
    let core = core();
    assert!(core.call("lab.new", &json!({ "level": "intern" })).is_err());
    assert!(core.call("lab.undo", &json!({})).is_err(), "nothing in progress");
    call(&core, "lab.new", json!({ "level": "chemist" }));
    let hint = call(&core, "lab.hint", json!({}))["hint"].clone();
    let after = call(&core, "lab.pour", json!({ "from": hint["from"], "to": hint["to"] }))["game"].clone();
    assert_eq!(after["moves"], 2, "the hint and the pour");
    assert_eq!(after["hints"], 1);
    assert_eq!(after["can_undo"], true);
    let undone = call(&core, "lab.undo", json!({}));
    assert_eq!(undone["moves"], 3);
    call(&core, "lab.pour", json!({ "from": hint["from"], "to": hint["to"] }));
    let restarted = call(&core, "lab.restart", json!({}));
    assert_eq!(restarted["flasks"], undone["flasks"]);
    assert!(core.call("lab.pour", &json!({ "from": 99, "to": 0 })).is_err());
    call(&core, "lab.abandon", json!({}));
    assert!(call(&core, "lab.current", json!({})).is_null());
}

#[test]
fn a_game_of_blocks_through_the_api() {
    let core = core();
    let cat = call(&core, "blocks.catalog", json!({}));
    assert_eq!(cat["played"], 0);
    assert!(cat["best"].is_null());
    assert!(call(&core, "blocks.current", json!({})).is_null());

    let game = call(&core, "blocks.new", json!({}));
    assert_eq!(game["size"], 8);
    assert_eq!(game["hand"].as_array().unwrap().len(), 3);
    assert_eq!(call(&core, "blocks.current", json!({}))["id"], game["id"]);

    // Play the first piece that fits wherever it first fits, until it's over.
    let mut game = game;
    let mut moves = 0;
    while game["over"] == false {
        let hand = game["hand"].as_array().unwrap().clone();
        let slot = hand.iter().position(|h| h["fits"] == true).expect("the game would be over");
        let out = (0..8)
            .flat_map(|r| (0..8).map(move |c| (r, c)))
            .map(|(r, c)| call(&core, "blocks.place", json!({ "slot": slot, "row": r, "col": c })))
            .find(|out| out["placement"]["placed"] == true)
            .expect("it fits somewhere");
        game = out["game"].clone();
        moves += 1;
        assert!(moves < 1000);
    }
    assert!(call(&core, "blocks.current", json!({})).is_null(), "a finished game's save is cleared");
    let cat = call(&core, "blocks.catalog", json!({}));
    assert_eq!(cat["played"], 1);
    assert_eq!(cat["best"], game["score"]);
}

#[test]
fn a_game_of_bus_stop_through_the_api() {
    let core = core();
    assert!(core.call("bus.send", &json!({ "bus": 0 })).is_err(), "no game yet");
    assert!(core.call("bus.undo", &json!({})).is_err());
    let mut game = call(&core, "bus.new", json!({ "start": "village" }));
    assert_eq!(game["level"], 5);
    assert!(core.call("bus.new", &json!({ "start": "the_moon" })).is_err());
    assert_eq!(game["queues"].as_array().unwrap().len(), 2);
    assert_eq!(call(&core, "bus.current", json!({}))["id"], game["id"]);
    let refused = call(&core, "bus.send", json!({ "bus": 999 }));
    assert_eq!(refused["steps"], json!([]));
    assert_eq!(refused["game"]["can_undo"], false);

    let lane = game["lanes"].as_array().unwrap().iter().find(|l| l.as_array().is_some_and(|l| !l.is_empty())).unwrap();
    let sent = call(&core, "bus.send", json!({ "bus": lane[0]["id"] }));
    assert_eq!(sent["game"]["can_undo"], true);
    assert_eq!(call(&core, "bus.undo", json!({})), game);
    assert_eq!(call(&core, "bus.current", json!({})), game, "and it's saved");

    // Send the front bus of the first lane with one in it, until it's over.
    let mut sends = 0;
    while game["over"] == false {
        let lane = game["lanes"].as_array().unwrap().iter().find(|l| l.as_array().is_some_and(|l| !l.is_empty())).unwrap();
        let out = call(&core, "bus.send", json!({ "bus": lane[0]["id"] }));
        assert_eq!(out["steps"][0]["kind"], "sent");
        game = out["game"].clone();
        sends += 1;
        assert!(sends < 10_000);
    }
    assert!(call(&core, "bus.current", json!({})).is_null(), "a finished game's save is cleared");
    let cat = call(&core, "bus.catalog", json!({}));
    assert_eq!(cat["starts"][1]["played"], 1);
    assert_eq!(cat["starts"][1]["best"], game["level"]);
    assert_eq!(cat["starts"][0]["played"], 0);
}

#[test]
fn a_board_of_hexes_through_the_api() {
    let core = core();
    let cat = call(&core, "hexes.catalog", json!({}));
    let levels = cat["levels"].as_array().unwrap();
    assert_eq!(levels.len(), 5);
    assert_eq!(levels[0]["level"]["id"], "novice");
    assert_eq!(levels[0]["played"], 0);
    assert_eq!(cat["in_progress"], false);
    assert!(call(&core, "hexes.current", json!({})).is_null());
    assert!(core.call("hexes.new", &json!({ "level": "muggle" })).is_err());

    let game = call(&core, "hexes.new", json!({ "level": "novice" }));
    assert_eq!(game["cells"].as_array().unwrap().len(), 19);
    assert_eq!(game["cells"][9], json!([0, 0]));
    assert_eq!(game["total"], 40);
    assert_eq!(game["clear_at"], 10);
    assert_eq!(call(&core, "hexes.current", json!({}))["id"], game["id"]);

    let stacks = game["stacks"].as_array().unwrap();
    let from = stacks.iter().position(|s| !s.as_array().unwrap().is_empty()).unwrap();
    let to = stacks.iter().position(|s| s.as_array().unwrap().is_empty()).unwrap();
    let full = stacks.iter().rposition(|s| !s.as_array().unwrap().is_empty() && *s != stacks[from]).unwrap();
    let refused = call(&core, "hexes.move", json!({ "from": from, "to": full }));
    assert!(refused["move"].is_null(), "not onto a stack");
    let out = call(&core, "hexes.move", json!({ "from": from, "to": to }));
    assert_eq!(out["move"]["from"], from);
    assert!(out["move"]["moved"].as_u64().unwrap() >= 1);
    assert_eq!(out["game"]["moves"], 1);
    assert_eq!(out["game"]["can_undo"], true);
    let undone = call(&core, "hexes.undo", json!({}));
    assert_eq!(undone["stacks"], game["stacks"]);
    call(&core, "hexes.move", json!({ "from": from, "to": to }));
    assert_eq!(call(&core, "hexes.restart", json!({}))["stacks"], game["stacks"]);
    assert!(core.call("hexes.move", &json!({ "from": 99, "to": 0 })).is_err());

    let over = call(&core, "hexes.finish", json!({}));
    assert_eq!(over["over"], true);
    assert_eq!(over["cleared"], false);
    assert!(call(&core, "hexes.current", json!({})).is_null(), "a finished game's save is cleared");
    let cat = call(&core, "hexes.catalog", json!({}));
    assert_eq!(cat["levels"][0]["played"], 1);
    assert_eq!(cat["levels"][0]["best"], 0);
    assert_eq!(cat["levels"][0]["cleared"], 0);

    call(&core, "hexes.new", json!({ "level": "archmage" }));
    call(&core, "hexes.abandon", json!({}));
    assert!(call(&core, "hexes.current", json!({})).is_null());
    assert_eq!(call(&core, "hexes.catalog", json!({}))["levels"][4]["played"], 0, "abandoned isn't recorded");
}

/// Two phones' engines, each with its own random numbers and history.
fn two_phones() -> (Core, Core) {
    let a = Core::with_db(std::env::temp_dir(), Db::in_memory().unwrap(), Rng::seeded(11));
    let b = Core::with_db(std::env::temp_dir(), Db::in_memory().unwrap(), Rng::seeded(99));
    (a, b)
}

#[test]
fn a_seed_deals_the_same_game_on_both_phones() {
    let (a, b) = two_phones();
    let seed = json!(0xDEAD_BEEF_u64);
    for (method, args, key) in [
        ("sudoku.new", json!({ "technique": "x_wing", "seed": seed }), "cells"),
        ("lab.new", json!({ "level": "chemist", "seed": seed }), "flasks"),
        ("hexes.new", json!({ "level": "enchanter", "seed": seed }), "stacks"),
        ("blocks.new", json!({ "seed": seed }), "hand"),
        ("anagram.new", with_dict(json!({ "length": 7, "cols": 12, "rows": 9, "seed": seed })), "grid"),
    ] {
        let one = call(&a, method, args.clone());
        // Phone b has dealt something else first: the seed alone decides.
        let mut unseeded = args.clone();
        unseeded.as_object_mut().unwrap().remove("seed");
        call(&b, method, unseeded);
        let two = call(&b, method, args);
        assert_eq!(one[key], two[key], "{method}");
        assert_eq!(one["letters"], two["letters"], "{method}");
    }
    let other = call(&a, "lab.new", json!({ "level": "chemist", "seed": 1 }));
    assert_ne!(other["flasks"], call(&b, "lab.current", json!({}))["flasks"], "another seed, another rack");
}

#[test]
fn a_seeded_game_of_blocks_draws_the_same_hands_from_the_same_board() {
    let (a, b) = two_phones();
    let first = call(&a, "blocks.new", json!({ "seed": 5 }));
    call(&b, "blocks.new", json!({ "seed": 5 }));
    // Both play the same pieces to the same places, so their next hands match.
    let mut game = first;
    for _ in 0..6 {
        let (slot, row, col) = first_fit(&game);
        let one = call(&a, "blocks.place", json!({ "slot": slot, "row": row, "col": col }));
        let two = call(&b, "blocks.place", json!({ "slot": slot, "row": row, "col": col }));
        assert_eq!(one["game"]["hand"], two["game"]["hand"]);
        game = one["game"].clone();
    }
}

/// The first piece in hand and the first place it fits.
fn first_fit(game: &Value) -> (usize, usize, usize) {
    let size = game["size"].as_u64().unwrap() as usize;
    let board = game["board"].as_array().unwrap();
    for (slot, piece) in game["hand"].as_array().unwrap().iter().enumerate() {
        let Some(cells) = piece["shape"]["cells"].as_array() else { continue };
        let cells: Vec<(usize, usize)> =
            cells.iter().map(|c| (c[0].as_u64().unwrap() as usize, c[1].as_u64().unwrap() as usize)).collect();
        for row in 0..size {
            for col in 0..size {
                let fits = cells.iter().all(|&(r, c)| row + r < size && col + c < size && board[(row + r) * size + col + c].is_null());
                if fits {
                    return (slot, row, col);
                }
            }
        }
    }
    panic!("nothing fits");
}

#[test]
fn an_anagram_match_shares_the_words_out() {
    let (host, guest) = two_phones();
    let args = with_dict(json!({ "length": 6, "seed": 42, "versus": true }));
    let game = call(&host, "anagram.new", args.clone());
    call(&guest, "anagram.new", args);
    assert_eq!(game["versus"], true);
    let saved: crate::anagram::game::Game = serde_json::from_str(&host.db().load("anagram").unwrap().unwrap()).unwrap();
    let words: Vec<String> = saved.grid.placements.iter().map(|p| p.word.clone()).collect();
    assert!(words.len() >= 2);
    let (w0, w1) = (&words[0], &words[1]);

    // The host finds one; the guest hears of it, and can't find it now.
    assert_eq!(call(&host, "anagram.guess", json!({ "word": w0 }))["result"], "found");
    let seen = call(&guest, "anagram.opponent_found", json!({ "word": w0, "wins_ties": false }));
    let entry = seen["grid"]["entries"].as_array().unwrap().iter().find(|e| e["word"] == json!(w0)).unwrap().clone();
    assert_eq!((entry["taken"].as_bool(), entry["found"].as_bool()), (Some(true), Some(false)));
    assert_eq!(seen["opponent_score"], w0.len());
    assert_eq!(seen["score"], 0);
    assert_eq!(call(&guest, "anagram.guess", json!({ "word": w0 }))["result"], "taken");

    // Both find the next before hearing of the other's: the host keeps it.
    call(&host, "anagram.guess", json!({ "word": w1 }));
    call(&guest, "anagram.guess", json!({ "word": w1 }));
    let h = call(&host, "anagram.opponent_found", json!({ "word": w1, "wins_ties": true }));
    let g = call(&guest, "anagram.opponent_found", json!({ "word": w1, "wins_ties": false }));
    assert_eq!(h["score"], g["opponent_score"]);
    assert_eq!(g["score"], h["opponent_score"]);
    assert_eq!(h["score"], (w0.len() + w1.len()) as i64);

    // Letters can't be shown, and ending the match costs nothing.
    assert!(guest.call("anagram.show_letter", &json!({ "row": 0, "col": 0 })).is_err());
    let over = call(&guest, "anagram.give_up", json!({}));
    assert_eq!(over["score"], 0, "no points off for blank squares");

    // The guest finding the rest completes the crossword for both.
    for w in &words[2..] {
        call(&host, "anagram.opponent_found", json!({ "word": w, "wins_ties": true }));
    }
    let done = call(&host, "anagram.current", json!({}));
    assert_eq!(done["completed"], true);
    assert_eq!(done["grid_found"], done["grid_total"]);
}

#[test]
fn a_cube_of_arrows_through_the_api() {
    let core = core();
    assert!(call(&core, "arrows.current", json!({})).is_null());
    assert!(core.call("arrows.new", &json!({ "level": "nope" })).is_err());
    assert!(core.call("arrows.tap", &json!({ "arrow": 0 })).is_err(), "nothing in progress");
    let dealt = call(&core, "arrows.new", json!({ "level": "doodler" }));
    assert_eq!(dealt["arrows"].as_array().unwrap().len(), dealt["total"].as_u64().unwrap() as usize);

    // Tapping them in turn, over and over, clears it, with a miss for each hit.
    let mut game = dealt.clone();
    let mut misses = 0;
    while game["solved"] == false {
        for arrow in game["arrows"].as_array().unwrap().clone() {
            let out = call(&core, "arrows.tap", json!({ "arrow": arrow["id"] }));
            misses += u32::from(!out["slide"]["hit"].is_null());
            game = out["game"].clone();
        }
        assert_eq!(game["misses"], misses);
    }
    assert!(misses > 0);
    assert!(call(&core, "arrows.current", json!({})).is_null(), "a cleared cube's save is cleared");
    let first = call(&core, "arrows.catalog", json!({}))["levels"][0].clone();
    assert_eq!((&first["cleared"], &first["clean"], &first["fewest_misses"]), (&json!(1), &json!(0), &json!(misses)));

    // Restarting puts them all back.
    let dealt = call(&core, "arrows.new", json!({ "level": "draughter" }));
    for arrow in dealt["arrows"].as_array().unwrap() {
        call(&core, "arrows.tap", json!({ "arrow": arrow["id"] }));
    }
    assert_eq!(call(&core, "arrows.restart", json!({})), dealt);
}

/// Clears a cube of arrows in `seconds`, and returns the last tap's answer.
fn clear_a_cube(core: &Core, seconds: f64) -> Value {
    let mut game = call(core, "arrows.current", json!({}));
    loop {
        for arrow in game["arrows"].as_array().unwrap().clone() {
            let args = json!({ "arrow": arrow["id"], "elapsed": seconds });
            let answer: Value = serde_json::from_str(&crate::ffi::answer(Some(core), "arrows.tap", &args.to_string())).unwrap();
            game = answer["ok"]["game"].clone();
            if game["solved"] == true {
                return answer;
            }
        }
    }
}

#[test]
fn a_cube_of_arrows_is_timed() {
    let core = core();
    let fastest = || call(&core, "arrows.catalog", json!({}))["levels"][0]["best_seconds"].clone();
    let deal = || call(&core, "arrows.new", json!({ "level": "doodler" }));
    assert_eq!(deal()["elapsed"], 0.0);
    call(&core, "arrows.save_time", json!({ "elapsed": 12.5 }));
    assert_eq!(call(&core, "arrows.current", json!({}))["elapsed"], 12.5);
    assert_eq!(call(&core, "arrows.restart", json!({}))["elapsed"], 0.0);
    assert!(fastest().is_null());
    assert!(clear_a_cube(&core, 100.0).get("record").is_none(), "the first has nothing to beat");
    assert_eq!(fastest(), 100.0);

    // Its misses don't come into the time, but might be a best too: beating a
    // time by half is as big as it gets, so it's the one announced.
    deal();
    let faster = clear_a_cube(&core, 40.0);
    assert_eq!(faster["ok"]["game"]["elapsed"], 40.0);
    assert_eq!(fastest(), 40.0);
    assert_eq!(faster["record"]["size"], 1.0);
    deal();
    clear_a_cube(&core, 50.0);
    assert_eq!(fastest(), 40.0, "slower");
    assert_eq!(call(&core, "arrows.catalog", json!({}))["levels"][0]["cleared"], 3, "each counted once");

    // A cube begun before they were timed can't set one, unless it's restarted.
    deal();
    let forget = || {
        let mut saved: Value = serde_json::from_str(&core.db().load("arrows").unwrap().unwrap()).unwrap();
        saved.as_object_mut().unwrap().remove("elapsed");
        core.db().save("arrows", &saved.to_string()).unwrap();
    };
    forget();
    assert!(clear_a_cube(&core, 1.0)["ok"]["game"]["elapsed"].is_null());
    assert_eq!(fastest(), 40.0);
    deal();
    forget();
    assert_eq!(call(&core, "arrows.restart", json!({}))["elapsed"], 0.0);
}

/// Plays a Mad Lab rack by its hints, after `wasted` hints it doesn't need.
fn solve_a_rack(core: &Core, wasted: usize) -> Value {
    call(core, "lab.new", json!({ "level": "apprentice", "seed": 5 }));
    for _ in 0..wasted {
        call(core, "lab.hint", json!({}));
    }
    for _ in 0..200 {
        let hint = call(core, "lab.hint", json!({}))["hint"].clone();
        let answer = crate::ffi::answer(Some(core), "lab.pour", &json!({ "from": hint["from"], "to": hint["to"] }).to_string());
        let answer: Value = serde_json::from_str(&answer).unwrap();
        if answer["ok"]["game"]["solved"] == true {
            return answer;
        }
        assert!(answer.get("record").is_none(), "not till it's solved");
    }
    panic!("never solved");
}

#[test]
fn beating_your_best_comes_with_the_answer() {
    let core = core();
    assert!(solve_a_rack(&core, 9).get("record").is_none(), "the first has nothing to beat");
    let better = solve_a_rack(&core, 5);
    assert_eq!(better["record"]["title"], "Your fewest moves yet");
    assert!(solve_a_rack(&core, 5).get("record").is_none(), "a tie");
    assert!(solve_a_rack(&core, 7).get("record").is_none(), "worse");

    // The same again by one move, but over a best that's stood for a month
    // (from when it was first set, not from the tie).
    let size = |answer: &Value| answer["record"]["size"].as_f64().unwrap();
    let quick = size(&solve_a_rack(&core, 4));
    core.db().age_results(30);
    let long = solve_a_rack(&core, 3);
    assert!(size(&long) > quick + 0.3);
    assert!(long["record"]["detail"].as_str().unwrap().ends_with("stood for 4 weeks."), "{long}");
    assert!(core.take_record().is_none(), "told once");
}

#[test]
fn past_results_are_there_to_graph_with_the_level_played_last() {
    let core = core();
    let past = |game: &str| call(&core, "history.results", json!({ "game": game }));
    for game in ["sudoku", "anagram", "lab", "blocks", "hexes", "bus", "arrows"] {
        assert_eq!(past(game), json!({ "latest": null, "levels": [] }), "{game}");
    }
    assert!(core.call("history.results", &json!({ "game": "chess" })).is_err());

    // A real game's result.
    let moves: Vec<Value> = [4, 0].iter().map(|&wasted| solve_a_rack(&core, wasted)["ok"]["game"]["moves"].clone()).collect();
    let lab = past("lab");
    let graph = &lab["levels"][0]["graphs"][0];
    assert_eq!((&lab["latest"], &graph["name"], &graph["lower_is_better"]), (&lab["levels"][0]["id"], &json!("Moves"), &json!(true)));
    let shown: Vec<f64> = graph["results"].as_array().unwrap().iter().map(|r| r["value"].as_f64().unwrap()).collect();
    assert_eq!(shown, moves.iter().map(|m| m.as_f64().unwrap()).collect::<Vec<_>>(), "oldest first");
    assert!(graph["results"][1]["at"].as_i64().unwrap() > 1_700_000_000);

    let record = |game: &str, category: &str, value: f64| core.db().record_result(game, "", Some(category), value, 0).unwrap();
    // Two measures of a cube, and an easier level played since a harder one.
    record("arrows", "architect", 3.0);
    record("arrows", "architect.time", 200.0);
    record("arrows", "doodler", 0.0);
    let arrows = past("arrows");
    assert_eq!(arrows["latest"], "doodler");
    assert_eq!(arrows["levels"][1]["graphs"][1]["results"][0]["text"], "3:20");
    assert_eq!(arrows["levels"][0]["graphs"].as_array().unwrap().len(), 1, "no times, so no graph of them");

    // Anagrams' scores were once kept with its puzzles, which score nothing now.
    record("anagram", "len7", 30.0);
    record("anagram", "len7", 0.0);
    record("anagram", "len7-game", 45.0);
    record("anagram", "len7-game", 0.0);
    let graph = past("anagram")["levels"][0]["graphs"][0].clone();
    let shown: Vec<f64> = graph["results"].as_array().unwrap().iter().map(|r| r["value"].as_f64().unwrap()).collect();
    assert_eq!(shown, [30.0, 45.0, 0.0]);
    assert_eq!(graph["best"]["text"], "45 points");

    record("sudoku", "beyond", 900.0);
    assert_eq!(past("sudoku")["levels"][0]["name"], "Beyond the rules");
}
