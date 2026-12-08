import {test} from "node:test";
import assert from "node:assert/strict";
import {
  positionGroups, resolvePlayersPos, positionStats, formatStat, ordinal, swarmRows,
  beeswarm, careerRows, seasonForPlayer, careerPercentiles, searchPlayers, groupPlural,
  hasStatLine, laneOutcomes, outcomeLanes, withOutcomes, personOf
} from "./players.js";

const meta = {
  positions: [
    {pos: "QB", group: "Quarterback", key: "passing_yds", label: "Passing yards", format: "int"},
    {pos: "QB", group: "Quarterback", key: "passing_ypa", label: "Yards per attempt", format: "dec1"},
    {pos: "WR", group: "Receiver", key: "receiving_yds", label: "Receiving yards", format: "int"}
  ]
};

const rows = [
  {player_id: "1", name: "Joe Burrow", season: 2018, tier: 3, team: null, team_id: 99, passing_yds: 2894, passing_yds_pct: 93, passing_ypa_pct: 70},
  {player_id: "1", name: "Joe Burrow", season: 2019, tier: 3, team: null, team_id: 99, passing_yds: 5671, passing_yds_pct: 100, passing_ypa_pct: null},
  {player_id: "2", name: "Small Schooler", season: 2019, tier: 1, team: "Ferris State", team_id: null, passing_yds: 3000, passing_yds_pct: 95, passing_ypa_pct: 90},
  {player_id: "3", name: "Backup", season: 2019, tier: 2, team: null, team_id: 7, passing_yds: 20, passing_yds_pct: null, passing_ypa_pct: null}
];

test("positionGroups lists each group once, in meta order", () => {
  assert.deepEqual(positionGroups(meta), [{pos: "QB", group: "Quarterback"}, {pos: "WR", group: "Receiver"}]);
});

test("resolvePlayersPos falls back to QB for OL and junk", () => {
  assert.equal(resolvePlayersPos("WR", meta), "WR");
  assert.equal(resolvePlayersPos("OL", meta), "QB");
  assert.equal(resolvePlayersPos(null, meta), "QB");
});

test("positionStats keeps one group's stats, default first", () => {
  assert.deepEqual(positionStats(meta, "QB").map(s => s.key), ["passing_yds", "passing_ypa"]);
});

test("formatStat writes counts, decimals, rates and a dash for missing", () => {
  assert.equal(formatStat(5671, "int"), "5,671");
  assert.equal(formatStat(7.456, "dec1"), "7.5");
  assert.equal(formatStat(0.653, "pct"), "65%");
  assert.equal(formatStat(null, "int"), "–");
});

test("ordinal handles the teens", () => {
  assert.deepEqual([1, 2, 3, 4, 11, 12, 13, 21, 93, 100].map(ordinal),
    ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "93rd", "100th"]);
});

test("swarmRows keeps ranked players in the chosen tiers, plus the selected one", () => {
  const base = {season: 2019, key: "passing_yds", tiers: [3, 2], player: null};
  assert.deepEqual(swarmRows(rows, base).map(d => d.player_id), ["1"]);
  assert.deepEqual(swarmRows(rows, {...base, player: "2"}).map(d => d.player_id), ["1", "2"]);
  assert.deepEqual(swarmRows(rows, {...base, tiers: [1]}).map(d => d.player_id), ["2"]);
});

test("beeswarm keeps dots apart and near the axis", () => {
  const xs = [0, 0, 0, 50];
  const ys = beeswarm(xs, 5);
  assert.equal(ys[3], 0);
  assert.equal(ys.filter(y => y === 0).length, 2);
  for (let i = 0; i < xs.length; i++) {
    for (let j = i + 1; j < xs.length; j++) {
      const d = Math.hypot(xs[i] - xs[j], ys[i] - ys[j]);
      assert.ok(d >= 10 - 1e-6, `dots ${i} and ${j} overlap`);
    }
  }
});

test("beeswarm spreads a tall tie across the band instead of growing", () => {
  const xs = new Array(200).fill(10);
  const ys = beeswarm(xs, 4, 40);
  assert.ok(ys.every(y => Math.abs(y) <= 40));
  assert.equal(new Set(ys).size > 50, true);
});

test("careerRows sorts one player's seasons", () => {
  const c = careerRows([rows[1], rows[0], rows[2]], "1");
  assert.deepEqual(c.map(d => d.season), [2018, 2019]);
});

test("seasonForPlayer keeps the season if the player has it, else their latest", () => {
  const c = careerRows(rows, "1");
  assert.equal(seasonForPlayer(c, 2018), 2018);
  assert.equal(seasonForPlayer(c, 2026), 2019);
  assert.equal(seasonForPlayer([], 2026), 2026);
});

test("careerPercentiles leaves a gap, not a zero", () => {
  const long = careerPercentiles(careerRows(rows, "1"), positionStats(meta, "QB"));
  assert.equal(long.length, 4);
  assert.deepEqual(long.filter(d => d.stat === "Yards per attempt").map(d => d.pct), [70, null]);
});

test("searchPlayers matches name starts first, then school, one row per player", () => {
  const team = d => d.team ?? (d.team_id === 99 ? "LSU" : "Other");
  const byName = searchPlayers(rows, "bur", team);
  assert.deepEqual(byName.map(d => [d.player_id, d.season]), [["1", 2019]]);
  assert.deepEqual(searchPlayers(rows, "ferris", team).map(d => d.player_id), ["2"]);
  assert.deepEqual(searchPlayers(rows, "lsu", team).map(d => d.player_id), ["1"]);
  assert.deepEqual(searchPlayers(rows, "b", team), []);
});

// Bo Nix as CFBD split him (decision 0057): Auburn on 4567218, Oregon on
// 4426338, both rows keyed to the Oregon id as the person.
const split = [
  {player_id: "4567218", person_identifier: "4426338", name: "Bo Nix", season: 2021, tier: 3, team_id: 2, outcome: "round_1", passing_yds: 2294, passing_yds_pct: 70},
  {player_id: "4426338", person_identifier: "4426338", name: "Bo Nix", season: 2022, tier: 3, team_id: 3, outcome: "round_1", passing_yds: 3593, passing_yds_pct: 90},
  {player_id: "4426338", person_identifier: "4426338", name: "Bo Nix", season: 2023, tier: 3, team_id: 3, outcome: "round_1", passing_yds: 4508, passing_yds_pct: 99},
  {player_id: "9", person_identifier: "9", name: "Other Passer", season: 2021, tier: 3, team_id: 2, outcome: "none", passing_yds: 1500, passing_yds_pct: 40}
];

test("personOf resolves either id of a split transfer to the person", () => {
  assert.equal(personOf(split, "4567218"), "4426338");
  assert.equal(personOf(split, "4426338"), "4426338");
  assert.equal(personOf(split, 9), "9");
  // Rows without person_identifier (older shards) and unknown ids are their own person.
  assert.equal(personOf(rows, "1"), "1");
  assert.equal(personOf([{player_id: "5", person_identifier: null}], "5"), "5");
  assert.equal(personOf(split, "123"), "123");
  assert.equal(personOf(split, null), null);
});

test("careerRows joins a split transfer's two ids into one career", () => {
  for (const id of ["4567218", "4426338"]) {
    assert.deepEqual(careerRows(split, id).map(d => d.season), [2021, 2022, 2023]);
  }
});

test("searchPlayers lists a split transfer once, on his latest season", () => {
  const found = searchPlayers(split, "nix", () => "");
  assert.deepEqual(found.map(d => [d.player_id, d.season]), [["4426338", 2023]]);
});

test("the selected split transfer stays in the swarm and the outcome filter", () => {
  const dots = swarmRows(split, {season: 2021, key: "passing_yds", tiers: [3], player: "4426338", outcomes: ["none"]});
  assert.deepEqual(dots.map(d => d.player_id), ["4567218", "9"]);
  assert.deepEqual(withOutcomes(split, ["none"], "4426338").map(d => d.player_id), ["4567218", "4426338", "4426338", "9"]);
});

test("groupPlural reads naturally", () => {
  assert.equal(groupPlural("Quarterback"), "Quarterbacks");
  assert.equal(groupPlural("Defensive line"), "Defensive linemen");
  assert.equal(groupPlural("Special teams"), "Specialists");
});

test("hasStatLine tells a roster-only season from a stat season", () => {
  const stats = positionStats(meta, "QB");
  assert.equal(hasStatLine(rows[0], stats), true);
  assert.equal(hasStatLine({player_id: "4", season: 2017, passing_yds: null, passing_ypa: null}, stats), false);
  assert.equal(hasStatLine({player_id: "4", season: 2017}, stats), false);
});

const outcomeMeta = {
  outcomes: [
    {outcome: "round_1", lane: "drafted"}, {outcome: "rounds_2_to_3", lane: "drafted"},
    {outcome: "rounds_4_to_7", lane: "drafted"}, {outcome: "undrafted_free_agent", lane: "undrafted_free_agent"},
    {outcome: "none", lane: "none"}, {outcome: "active", lane: "active"}
  ],
  outcome_lanes: [
    {lane: "drafted", label: "Drafted"}, {lane: "undrafted_free_agent", label: "Undrafted free agent"},
    {lane: "none", label: "No NFL"}, {lane: "active", label: "Still playing"}
  ]
};

const laneRows = [
  {player_id: "1", outcome: "round_1"}, {player_id: "2", outcome: "none"},
  {player_id: "3", outcome: "undrafted_free_agent"}, {player_id: "4", outcome: "rounds_4_to_7"},
  {player_id: "5", outcome: "active"}
];

test("laneOutcomes lists the outcome codes in the checked lanes", () => {
  assert.deepEqual(laneOutcomes(outcomeMeta, ["drafted", "undrafted_free_agent"]), ["round_1", "rounds_2_to_3", "rounds_4_to_7", "undrafted_free_agent"]);
  assert.deepEqual(laneOutcomes(outcomeMeta, []), []);
});

test("withOutcomes keeps the shown outcomes, plus the selected player", () => {
  const shown = laneOutcomes(outcomeMeta, ["drafted"]);
  assert.deepEqual(withOutcomes(laneRows, shown).map(d => d.player_id), ["1", "4"]);
  assert.deepEqual(withOutcomes(laneRows, shown, "2").map(d => d.player_id), ["1", "2", "4"]);
});

test("outcomeLanes splits dots into the checked lanes, in lane order", () => {
  const lanes = outcomeLanes(laneRows, outcomeMeta, ["none", "drafted", "undrafted_free_agent"]);
  assert.deepEqual(lanes.map(l => l.lane), ["drafted", "undrafted_free_agent", "none"]);
  assert.deepEqual(lanes[0].rows.map(d => d.player_id), ["1", "4"]);
  assert.equal(lanes[1].label, "Undrafted free agent");
  // An empty checked lane stays, so the page can say why it is empty.
  const empty = outcomeLanes(laneRows.slice(0, 1), outcomeMeta, ["drafted", "none"]);
  assert.deepEqual(empty.map(l => l.rows.length), [1, 0]);
});

test("swarmRows narrows to shown outcomes but keeps the selected player", () => {
  const r = [
    {player_id: "1", season: 2019, tier: 3, outcome: "round_1", passing_yds_pct: 90},
    {player_id: "2", season: 2019, tier: 3, outcome: "none", passing_yds_pct: 50}
  ];
  const base = {season: 2019, key: "passing_yds", tiers: [3], player: null, outcomes: ["round_1"]};
  assert.deepEqual(swarmRows(r, base).map(d => d.player_id), ["1"]);
  assert.deepEqual(swarmRows(r, {...base, player: "2"}).map(d => d.player_id), ["1", "2"]);
  // No outcomes given: every outcome, as before.
  assert.deepEqual(swarmRows(r, {...base, outcomes: undefined}).map(d => d.player_id), ["1", "2"]);
});
