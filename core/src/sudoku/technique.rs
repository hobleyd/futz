//! The rules a person solves with, from easiest to hardest, and the `Step` a
//! rule produces when it applies.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Technique {
    FullHouse,
    NakedSingle,
    HiddenSingle,
    Pointing,
    Claiming,
    NakedPair,
    HiddenPair,
    NakedTriple,
    HiddenTriple,
    XWing,
    Skyscraper,
    TwoStringKite,
    XyWing,
    XyzWing,
    Swordfish,
    UniqueRectangle,
    NakedQuad,
    HiddenQuad,
    Jellyfish,
}

/// A group of rules shown together, from easiest to hardest.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum Tier {
    Singles,
    Intersections,
    Subsets,
    SingleDigit,
    Wings,
    Expert,
}

impl Tier {
    pub const ALL: [Tier; 6] = [Tier::Singles, Tier::Intersections, Tier::Subsets, Tier::SingleDigit, Tier::Wings, Tier::Expert];

    pub fn name(self) -> &'static str {
        match self {
            Tier::Singles => "Singles",
            Tier::Intersections => "Intersections",
            Tier::Subsets => "Pairs & triples",
            Tier::SingleDigit => "Single-digit patterns",
            Tier::Wings => "Wings",
            Tier::Expert => "Expert",
        }
    }

    pub fn blurb(self) -> &'static str {
        match self {
            Tier::Singles => "Find a cell that can take only one digit.",
            Tier::Intersections => "Where a box crosses a row or column, one rules out the other.",
            Tier::Subsets => "Groups of cells that share out a group of digits.",
            Tier::SingleDigit => "Follow one digit through rows and columns.",
            Tier::Wings => "Three two- or three-candidate cells that pinch a digit out.",
            Tier::Expert => "Bigger patterns, and puzzles having only one solution.",
        }
    }
}

impl Technique {
    /// Every rule, in the order the solver tries them (easiest first).
    pub const ALL: [Technique; 19] = [
        Technique::FullHouse,
        Technique::NakedSingle,
        Technique::HiddenSingle,
        Technique::Pointing,
        Technique::Claiming,
        Technique::NakedPair,
        Technique::HiddenPair,
        Technique::NakedTriple,
        Technique::HiddenTriple,
        Technique::XWing,
        Technique::Skyscraper,
        Technique::TwoStringKite,
        Technique::XyWing,
        Technique::XyzWing,
        Technique::Swordfish,
        Technique::UniqueRectangle,
        Technique::NakedQuad,
        Technique::HiddenQuad,
        Technique::Jellyfish,
    ];

    pub fn id(self) -> &'static str {
        match self {
            Technique::FullHouse => "full_house",
            Technique::NakedSingle => "naked_single",
            Technique::HiddenSingle => "hidden_single",
            Technique::Pointing => "pointing",
            Technique::Claiming => "claiming",
            Technique::NakedPair => "naked_pair",
            Technique::HiddenPair => "hidden_pair",
            Technique::NakedTriple => "naked_triple",
            Technique::HiddenTriple => "hidden_triple",
            Technique::XWing => "x_wing",
            Technique::Skyscraper => "skyscraper",
            Technique::TwoStringKite => "two_string_kite",
            Technique::XyWing => "xy_wing",
            Technique::XyzWing => "xyz_wing",
            Technique::Swordfish => "swordfish",
            Technique::UniqueRectangle => "unique_rectangle",
            Technique::NakedQuad => "naked_quad",
            Technique::HiddenQuad => "hidden_quad",
            Technique::Jellyfish => "jellyfish",
        }
    }

    pub fn from_id(id: &str) -> Option<Technique> {
        Technique::ALL.into_iter().find(|t| t.id() == id)
    }

    /// Position in `ALL`: higher is harder.
    pub fn rank(self) -> usize {
        Technique::ALL.iter().position(|&t| t == self).unwrap()
    }

    pub fn name(self) -> &'static str {
        match self {
            Technique::FullHouse => "Full House",
            Technique::NakedSingle => "Naked Single",
            Technique::HiddenSingle => "Hidden Single",
            Technique::Pointing => "Pointing",
            Technique::Claiming => "Claiming",
            Technique::NakedPair => "Naked Pair",
            Technique::HiddenPair => "Hidden Pair",
            Technique::NakedTriple => "Naked Triple",
            Technique::HiddenTriple => "Hidden Triple",
            Technique::XWing => "X-Wing",
            Technique::Skyscraper => "Skyscraper",
            Technique::TwoStringKite => "Two-String Kite",
            Technique::XyWing => "XY-Wing",
            Technique::XyzWing => "XYZ-Wing",
            Technique::Swordfish => "Swordfish",
            Technique::UniqueRectangle => "Unique Rectangle",
            Technique::NakedQuad => "Naked Quad",
            Technique::HiddenQuad => "Hidden Quad",
            Technique::Jellyfish => "Jellyfish",
        }
    }

    pub fn tier(self) -> Tier {
        use Technique::*;
        match self {
            FullHouse | NakedSingle | HiddenSingle => Tier::Singles,
            Pointing | Claiming => Tier::Intersections,
            NakedPair | HiddenPair | NakedTriple | HiddenTriple => Tier::Subsets,
            XWing | Skyscraper | TwoStringKite => Tier::SingleDigit,
            XyWing | XyzWing => Tier::Wings,
            Swordfish | UniqueRectangle | NakedQuad | HiddenQuad | Jellyfish => Tier::Expert,
        }
    }

    /// One line: what to look for.
    pub fn summary(self) -> &'static str {
        match self {
            Technique::FullHouse => "A row, column or box with just one empty cell.",
            Technique::NakedSingle => "A cell where only one digit is still possible.",
            Technique::HiddenSingle => "A digit that fits in only one cell of a row, column or box.",
            Technique::Pointing => "A digit confined to one row or column inside a box.",
            Technique::Claiming => "A digit confined to one box inside a row or column.",
            Technique::NakedPair => "Two cells in a house with the same two candidates.",
            Technique::HiddenPair => "Two digits that fit in only the same two cells of a house.",
            Technique::NakedTriple => "Three cells in a house sharing just three candidates.",
            Technique::HiddenTriple => "Three digits that fit in only the same three cells of a house.",
            Technique::XWing => "A digit in exactly two places in each of two rows, lined up in two columns.",
            Technique::Skyscraper => "Two rows (or columns) with a digit in two places, sharing one column.",
            Technique::TwoStringKite => "A row pair and a column pair for a digit, joined in one box.",
            Technique::XyWing => "A two-candidate pivot and two pincers that pinch out a digit.",
            Technique::XyzWing => "A three-candidate pivot and two pincers that pinch out a digit.",
            Technique::Swordfish => "An X-Wing across three rows and three columns.",
            Technique::UniqueRectangle => "Avoid four cells that could swap two digits.",
            Technique::NakedQuad => "Four cells in a house sharing just four candidates.",
            Technique::HiddenQuad => "Four digits that fit in only the same four cells of a house.",
            Technique::Jellyfish => "An X-Wing across four rows and four columns.",
        }
    }

    /// How the rule works, for the rules page and a hint.
    pub fn explanation(self) -> &'static str {
        match self {
            Technique::FullHouse => "When a row, column or box has eight digits filled in, the ninth cell takes whichever digit is missing.",
            Technique::NakedSingle => "Look at a cell and cross off every digit already in its row, column and box. If only one digit is left, it goes there.",
            Technique::HiddenSingle => "Pick a digit and a row, column or box that doesn't have it yet. If every cell but one is ruled out (filled, or the digit is already in its row, column or box), the digit goes in that one cell.",
            Technique::Pointing => "If, inside a box, a digit can only go in cells that lie on one row (or one column), then wherever it goes in the box it's on that line. So the digit can be crossed off the rest of that row or column, outside the box.",
            Technique::Claiming => "If, in a row or column, a digit can only go in cells that lie inside one box, then wherever it goes it's in that box. So the digit can be crossed off the other cells of the box.",
            Technique::NakedPair => "Two cells in the same row, column or box that can each hold only the same two digits will take those two digits between them. Cross both digits off every other cell in that house.",
            Technique::HiddenPair => "If two digits can each go in only the same two cells of a house, those cells must hold those two digits. Cross every other candidate off those two cells.",
            Technique::NakedTriple => "Three cells in a house whose candidates, taken together, are just three digits will hold those three digits. Cross them off the house's other cells. Each cell needn't have all three.",
            Technique::HiddenTriple => "If three digits can go in only the same three cells of a house, those cells hold those digits. Cross every other candidate off them.",
            Technique::XWing => "Take a digit that has exactly two possible cells in one row, and exactly two in another row, in the same two columns. The digit must sit at opposite corners of that rectangle, either way using both columns. Cross it off the rest of those two columns. (The same works with rows and columns swapped.)",
            Technique::Skyscraper => "Two rows each have a digit in exactly two places, and one of those places is in the same column for both. One of the other two ends must hold the digit: if one doesn't, its row forces the shared column, which forces the other end. So cross the digit off any cell that sees both ends.",
            Technique::TwoStringKite => "A digit has exactly two places in a row and exactly two in a column, and one end of each sits in the same box. Both of those can't be the digit, so one of the two far ends must be. Cross the digit off any cell that sees both far ends.",
            Technique::XyWing => "A pivot cell has two candidates, X and Y. It sees one cell with X and Z, and another with Y and Z. Whichever the pivot is, one of those pincers becomes Z. So any cell that sees both pincers can't be Z.",
            Technique::XyzWing => "A pivot cell has three candidates, X, Y and Z. It sees one cell with X and Z and another with Y and Z. One of the three must be Z, so any cell that sees all three can't be Z.",
            Technique::Swordfish => "Like an X-Wing with three lines. A digit's places in three rows all fall within the same three columns. The three rows put it once in each of those columns, so cross it off the rest of the three columns (or the same, rows and columns swapped).",
            Technique::UniqueRectangle => "A proper sudoku has only one solution. Four cells at the corners of a rectangle covering two boxes, three of them with just the candidates A and B, would let A and B swap if the fourth were also A or B. That would give two solutions, so the fourth cell must be something else. Cross A and B off it.",
            Technique::NakedQuad => "Four cells in a house whose candidates, taken together, are just four digits will hold those digits. Cross them off the house's other cells.",
            Technique::HiddenQuad => "If four digits can go in only the same four cells of a house, those cells hold those digits. Cross every other candidate off them.",
            Technique::Jellyfish => "Like a Swordfish with four lines. A digit's places in four rows all fall within the same four columns, so cross it off the rest of those columns (or rows and columns swapped).",
        }
    }
}

/// A rule as the app shows it.
#[derive(Debug, Clone, Serialize)]
pub struct Info {
    pub id: &'static str,
    pub name: &'static str,
    pub tier: Tier,
    pub tier_name: &'static str,
    pub rank: usize,
    pub summary: &'static str,
    pub explanation: &'static str,
}

impl Technique {
    pub fn info(self) -> Info {
        Info {
            id: self.id(),
            name: self.name(),
            tier: self.tier(),
            tier_name: self.tier().name(),
            rank: self.rank(),
            summary: self.summary(),
            explanation: self.explanation(),
        }
    }
}

/// One application of a rule: what it places or crosses off, and the
/// pattern behind it (for a hint to point at).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Step {
    pub technique: Technique,
    pub placements: Vec<(usize, u8)>,
    pub eliminations: Vec<(usize, u8)>,
    /// The digits the pattern is about.
    pub digits: Vec<u8>,
    /// The houses to look in.
    pub houses: Vec<usize>,
    /// The cells of the pattern.
    pub cells: Vec<usize>,
}

impl Step {
    pub fn place(technique: Technique, cell: usize, d: u8) -> Step {
        Step { technique, placements: vec![(cell, d)], eliminations: vec![], digits: vec![d], houses: vec![], cells: vec![cell] }
    }

    pub fn eliminate(technique: Technique, eliminations: Vec<(usize, u8)>) -> Step {
        Step { technique, placements: vec![], eliminations, digits: vec![], houses: vec![], cells: vec![] }
    }

    pub fn houses(mut self, houses: Vec<usize>) -> Step {
        self.houses = houses;
        self
    }

    pub fn cells(mut self, cells: Vec<usize>) -> Step {
        self.cells = cells;
        self
    }

    pub fn digits(mut self, digits: Vec<u8>) -> Step {
        self.digits = digits;
        self
    }
}
