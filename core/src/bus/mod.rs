//! Bus Stop: two queues of people in coloured outfits, and a depot of buses
//! in the same colours. Send a bus to a stop and whoever's at the front of a
//! queue in its colour gets on; a full bus leaves and frees its stop. When
//! every bus has left, the next level starts. The game's over when every stop
//! has a bus at it and none is the colour of either person at the front.
//!
//! - `yard`: the queues, the depot and the stops, and the rule for boarding
//! - `deal`: how hard each level is, dealing one, and checking it can be done
//! - `game`: a game in play, level after level

pub mod deal;
pub mod game;
pub mod yard;

#[cfg(test)]
mod tests;

/// Queues of people.
pub const QUEUES: usize = 2;
/// Stops a bus can wait at.
pub const STOPS: usize = 3;
/// Seats on a bus: it leaves when they're full.
pub const SEATS: u8 = 4;
/// Colours there are.
pub const COLOURS: usize = 8;
/// The most buses parked one behind another in a lane of the depot.
pub const LANE_DEPTH: usize = 4;
