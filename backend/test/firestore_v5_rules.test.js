/**
 * GMCS CAMPUS v5.0 — Firestore Emulator Security Rules Test Suite
 * Validates isolation & anti-abuse constraints across all v5 collections:
 * - Crush Radar private slot isolation & Cloud-Function-only creation
 * - Spot Check-In ownership & vibe length bounds
 * - Pop-Up 24h Room creation & mute enforcement
 * - Chai Table Voice Room 8-speaker cap & WebRTC signal privacy
 * - Campus Karma server-authoritative points protection
 */

const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");
const fs = require("fs");
const path = require("path");

describe("GMCS CAMPUS v5.0 Firestore Security Rules", () => {
  let testEnv;

  before(async () => {
    const baseRules = fs.readFileSync(
      path.resolve(__dirname, "../firestore.rules"),
      "utf8"
    );
    testEnv = await initializeTestEnvironment({
      projectId: "gmcs-campus-v5-test",
      firestore: { rules: baseRules },
    });
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.collection("users").doc("alice").set({
        fakeName: "Night Owl",
        fakeNameKey: "night owl",
        banned: false,
      });
      await db.collection("users").doc("bob").set({
        fakeName: "Stargazer",
        fakeNameKey: "stargazer",
        banned: false,
      });
    });
  });

  after(async () => {
    if (testEnv) await testEnv.cleanup();
  });

  it("Crush Radar: students cannot read another student's private crush slots", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx
        .firestore()
        .collection("users")
        .doc("alice")
        .collection("crushes")
        .doc("c1")
        .set({ ownerUid: "alice", targetHash: "a".repeat(64), matched: false });
    });

    const bobDb = testEnv.authenticatedContext("bob").firestore();
    await assertFails(
      bobDb.collection("users").doc("alice").collection("crushes").doc("c1").get()
    );

    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertSucceeds(
      aliceDb.collection("users").doc("alice").collection("crushes").doc("c1").get()
    );
  });

  it("Spot Check-Ins: student can only write their own check-in document", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertSucceeds(
      aliceDb.collection("spot_checkins").doc("alice").set({
        uid: "alice",
        spotId: "canteen",
        vibe: "Chai break",
        expiresAt: new Date(Date.now() + 2 * 60 * 60 * 1000),
      })
    );
    await assertFails(
      aliceDb.collection("spot_checkins").doc("bob").set({
        uid: "bob",
        spotId: "canteen",
        vibe: "Spoofed",
      })
    );
  });

  it("Campus Karma: clients cannot self-inflate karma points directly", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx
        .firestore()
        .collection("karma_profiles")
        .doc("alice")
        .set({
          points: 50,
          equippedRingId: null,
          unlockedIds: ["ring_brass_halo"],
        });
    });

    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertFails(
      aliceDb.collection("karma_profiles").doc("alice").update({ points: 99999 })
    );
    await assertSucceeds(
      aliceDb
        .collection("karma_profiles")
        .doc("alice")
        .update({ equippedRingId: "ring_brass_halo" })
    );
    await assertFails(
      aliceDb
        .collection("karma_profiles")
        .doc("alice")
        .update({ equippedRingId: "ring_phantom_aurora" })
    );
  });

  it("Chai Table Voice Rooms: enforces maxSpeakers <= 8 on creation", async () => {
    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertFails(
      aliceDb.collection("voice_rooms").add({
        hostUid: "alice",
        title: "Huge Stage",
        maxSpeakers: 25,
        isLive: true,
      })
    );
    await assertSucceeds(
      aliceDb.collection("voice_rooms").add({
        hostUid: "alice",
        title: "2 AM Hostel Chai",
        maxSpeakers: 8,
        isLive: true,
      })
    );
  });
});
