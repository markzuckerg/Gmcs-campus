const { describe, it } = require("node:test");
const assert = require("node:assert/strict");
const { istDateKey, istWeekKey, isAfterHoursOpenIst } = require("../ist");

describe("IST date and week keys", () => {
  it("uses Asia/Kolkata calendar date, not the host timezone", () => {
    // 2026-11-22 20:00 UTC == 2026-11-23 01:30 IST
    const utcEvening = new Date("2026-11-22T20:00:00.000Z");
    assert.equal(istDateKey(utcEvening), "2026-11-23");
  });

  it("computes a stable week key shared with the Flutter client", () => {
    const sample = new Date("2026-11-23T06:30:00.000Z"); // 12:00 IST
    const key = istWeekKey(sample);
    assert.match(key, /^2026-W\d{2}$/);
    assert.equal(istWeekKey(sample), istWeekKey(new Date(sample.getTime() + 1000)));
  });

  it("opens After Hours from 22:00 to 04:00 IST", () => {
    assert.equal(isAfterHoursOpenIst(new Date("2026-11-22T16:30:00.000Z")), true); // 22:00 IST
    assert.equal(isAfterHoursOpenIst(new Date("2026-11-22T22:00:00.000Z")), true); // 03:30 IST
    assert.equal(isAfterHoursOpenIst(new Date("2026-11-22T22:30:00.000Z")), false); // 04:00 IST
    assert.equal(isAfterHoursOpenIst(new Date("2026-11-22T09:30:00.000Z")), false); // 15:00 IST
  });
});

describe("Cloud Functions modules load", () => {
  it("exports the v5 and v6 callables the Flutter client invokes", () => {
    const v5 = require("../functions_v5_extensions");
    const v6 = require("../functions_v6_extensions");
    for (const name of [
      "registerCrushCommitment",
      "sweepExpiredCheckinsAndPopups",
      "sweepBurnedDmMessages",
      "awardKarmaOnThreadReply",
      "awardKarmaOnConfessionRelate",
      "awardKarmaOnAmaHosted",
    ]) {
      assert.equal(typeof v5[name], "function", name);
    }
    for (const name of [
      "unlockKarmaCosmetic",
      "recordDailyStreakIST",
      "submitQuizDuelScore",
      "deleteMyAccountComplete",
      "deleteViewedOnceDmMedia",
      "deleteViewedOnceRoomMedia",
      "onNoteUpvoteWrite",
    ]) {
      assert.equal(typeof v6[name], "function", name);
    }
  });
});
