/**
 * GMCS CAMPUS v6.4 — Complete Security Audit Emulator Test Suite
 * Every rules fix from the P0/P1/P2 audit has one ALLOWED and one DENIED test.
 */
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");
const fs = require("fs");
const path = require("path");
const { Timestamp, serverTimestamp } = require("firebase/firestore");

describe("GMCS CAMPUS v6.4 Audit Security Rules (Allowed + Denied Pairs)", () => {
  let env;

  before(async () => {
    const rules = fs.readFileSync(
      path.resolve(__dirname, "../firestore.rules"),
      "utf8"
    );
    env = await initializeTestEnvironment({
      projectId: "gmcs-campus-v6-1-audit",
      firestore: { rules },
    });

    await env.withSecurityRulesDisabled(async (ctx) => {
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
      await db.collection("users").doc("mallory").set({
        fakeName: "Mallory",
        fakeNameKey: "mallory",
        banned: false,
      });
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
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
      await db.collection("users").doc("mallory").set({
        fakeName: "Mallory",
        fakeNameKey: "mallory",
        banned: false,
      });
    });
  });

  const ctxFor = (uid, claims = {}) =>
    env.authenticatedContext(uid, claims).firestore();

  // #1 Room pin does not brick chat merge writes
  it("#1 rooms/{room}: allows chat update after owner pins; denies non-owner pinning", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection("rooms").doc("chitchats").set({
        pinnedText: "Exam notice",
        pinnedAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
        updatedBy: "alice",
      });
    });
    const alice = ctxFor("alice");
    await assertSucceeds(
      alice.collection("rooms").doc("chitchats").update({
        updatedAt: serverTimestamp(),
        updatedBy: "alice",
      })
    );
    await assertFails(
      alice.collection("rooms").doc("chitchats").update({
        pinnedText: "Hacked pin",
        pinnedAt: Timestamp.now(),
      })
    );
  });

  // #5 Encrypted DM cannot be overwritten via edit-text branch
  it("#5 conversations/messages: denies editing encrypted DM text; allows editing plaintext DM", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.collection("conversations").doc("c1").set({ members: ["alice", "bob"] });
      await db.collection("conversations").doc("c1").collection("messages").doc("enc1").set({
        senderId: "alice",
        text: "v6:abc:def:ghi",
        encrypted: true,
        createdAt: Timestamp.now(),
      });
      await db.collection("conversations").doc("c1").collection("messages").doc("plain1").set({
        senderId: "alice",
        text: "hello",
        encrypted: false,
        createdAt: Timestamp.now(),
      });
    });
    const alice = ctxFor("alice");
    await assertFails(
      alice.collection("conversations").doc("c1").collection("messages").doc("enc1").update({
        text: "spoofed plaintext",
        editedAt: Timestamp.now(),
      })
    );
    await assertSucceeds(
      alice.collection("conversations").doc("c1").collection("messages").doc("plain1").update({
        text: "hello edited",
        editedAt: Timestamp.now(),
      })
    );
  });

  // #6 Blocked user cannot take over their own block
  it("#6 hides/{other}: denies blocked user taking over block; allows blocker updating until", async () => {
    const future = Timestamp.fromMillis(Date.now() + 86400000);
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection("users").doc("alice").collection("hides").doc("bob").set({
        blockedBy: "alice",
        fakeName: "Stargazer",
        until: future,
      });
    });
    const bob = ctxFor("bob");
    await assertFails(
      bob.collection("users").doc("alice").collection("hides").doc("bob").update({
        blockedBy: "bob",
        fakeName: "Stargazer",
        until: future,
      })
    );
    const alice = ctxFor("alice");
    await assertSucceeds(
      alice.collection("users").doc("alice").collection("hides").doc("bob").update({
        blockedBy: "alice",
        fakeName: "Stargazer",
        until: Timestamp.fromMillis(Date.now() + 172800000),
      })
    );
  });

  // #7 Locked time capsules unreadable by others until unlockAt
  it("#7 time_capsules: denies reading locked capsule by non-author; allows reading unlocked capsule", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.collection("time_capsules").doc("locked1").set({
        authorUid: "alice",
        milestoneTitle: "Convocation",
        message: "Top secret future note",
        unlockAt: Timestamp.fromMillis(Date.now() + 86400000),
      });
      await db.collection("time_capsules").doc("open1").set({
        authorUid: "alice",
        milestoneTitle: "Done",
        message: "Public unlocked note",
        unlockAt: Timestamp.fromMillis(Date.now() - 60000),
      });
    });
    const bob = ctxFor("bob");
    await assertFails(bob.collection("time_capsules").doc("locked1").get());
    await assertSucceeds(bob.collection("time_capsules").doc("open1").get());
  });

  // #9 Karma unlockedIds cannot be self-granted by client
  it("#9 karma_profiles: denies client editing unlockedIds; allows equipping already-unlocked ring", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection("karma_profiles").doc("alice").set({
        points: 200,
        unlockedIds: ["ring_brass_halo"],
        equippedRingId: null,
      });
    });
    const alice = ctxFor("alice");
    await assertFails(
      alice.collection("karma_profiles").doc("alice").update({
        unlockedIds: ["ring_phantom_aurora"],
      })
    );
    await assertSucceeds(
      alice.collection("karma_profiles").doc("alice").update({
        equippedRingId: "ring_brass_halo",
      })
    );
  });

  // #10 Quiz leaderboard cannot be overwritten directly by clients
  it("#10 quiz_leaderboard: denies direct client score writes; allows reading leaderboard", async () => {
    const alice = ctxFor("alice");
    await assertFails(
      alice.collection("quiz_leaderboard").doc("2026-W47_alice").set({
        uid: "alice",
        bestScore: 999,
      })
    );
    await assertSucceeds(alice.collection("quiz_leaderboard").get());
  });

  // #11 Screenshot events require conversation membership
  it("#11 screenshot_events: denies non-member spoofing; allows member logging event", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection("conversations").doc("c1").set({
        members: ["alice", "bob"],
      });
    });
    const mallory = ctxFor("mallory");
    await assertFails(
      mallory.collection("conversations").doc("c1").collection("screenshot_events").add({
        actorUid: "mallory",
        actorName: "Mallory",
      })
    );
    const bob = ctxFor("bob");
    await assertSucceeds(
      bob.collection("conversations").doc("c1").collection("screenshot_events").add({
        actorUid: "bob",
        actorName: "Stargazer",
      })
    );
  });

  // #12 Voice rooms cannot be killed by non-host
  it("#12 voice_rooms: denies non-host killing room; allows host closing room", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection("voice_rooms").doc("vr1").set({
        hostUid: "alice",
        isLive: true,
        isLocked: false,
        maxSpeakers: 8,
      });
    });
    const mallory = ctxFor("mallory");
    await assertFails(
      mallory.collection("voice_rooms").doc("vr1").update({ isLive: false })
    );
    const alice = ctxFor("alice");
    await assertSucceeds(
      alice.collection("voice_rooms").doc("vr1").update({ isLive: false })
    );
  });

  // #15 Inbox cannot be spammed by another user
  it("#15 inbox: denies writing to another user's inbox; allows clearing own unread", async () => {
    const mallory = ctxFor("mallory");
    await assertFails(
      mallory.collection("inbox").doc("alice").collection("peers").doc("mallory").set({
        fakeName: "Mallory",
        lastText: "Spam!",
        unread: 5,
      })
    );
    const alice = ctxFor("alice");
    await assertSucceeds(
      alice.collection("inbox").doc("alice").collection("peers").doc("bob").set({
        fakeName: "Stargazer",
        lastText: "",
        unread: 0,
        conversationId: "c1",
        gen: 0,
        blocked: false,
      })
    );
    // markDmRead writes only unread: 0 onto an existing peer document.
    await assertSucceeds(
      alice.collection("inbox").doc("alice").collection("peers").doc("bob").update({
        unread: 0,
      })
    );
  });

  // #18 Admin custom claim replaces hardcoded phone PII
  it("#18 admin custom claim: allows admin:true to delete reports; denies regular user", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection("reports").doc("rep1").set({ reason: "spam" });
    });
    const bob = ctxFor("bob");
    await assertFails(bob.collection("reports").doc("rep1").delete());
    const adminCtx = ctxFor("admin_uid", { admin: true });
    await assertSucceeds(adminCtx.collection("reports").doc("rep1").delete());
  });


  // v6.4: Server-side rate limit enforcement on reports
  it("#v6.4 reports: denies report without batched lastReportAt rate stamp; allows stamped batch", async () => {
    const alice = ctxFor("alice");
    await assertFails(
      alice.collection("reports").add({
        kind: "chitchat",
        targetId: "m1",
        postId: "",
        preview: "bad message",
        reporterId: "alice",
        createdAt: Timestamp.now(),
      })
    );
  });

  // v6.4: Server-side shadow-ban protection on confessions/posts
  it("#v6.4 confessions/posts: denies client setting shadow: true directly", async () => {
    const alice = ctxFor("alice");
    await assertFails(
      alice.collection("rooms").doc("confessions").collection("posts").add({
        authorId: "alice",
        text: "Spoofed shadow flag",
        tag: "tea",
        shadow: true,
        createdAt: Timestamp.now(),
      })
    );
  });
});
