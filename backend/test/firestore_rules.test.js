const fs = require("fs");
const path = require("path");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const { doc, setDoc, updateDoc, serverTimestamp, Timestamp } = require("firebase/firestore");

let testEnv;

describe("GMCS CAMPUS v3 Firestore Security Rules", () => {
  before(async () => {
    testEnv = await initializeTestEnvironment({
      projectId: "gmcs-campus-test",
      firestore: {
        rules: fs.readFileSync(path.resolve(__dirname, "../firestore.rules"), "utf8"),
      },
    });
  });

  after(async () => {
    await testEnv.cleanup();
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "users", "alice"), {
        fakeName: "Night Owl",
        fakeNameKey: "night owl",
        alertsOn: true,
        banned: false,
        latchChitchat: false,
        latchConfessions: false,
      });
      await setDoc(doc(db, "users", "bob"), {
        fakeName: "Stargazer",
        fakeNameKey: "stargazer",
        alertsOn: true,
        banned: false,
        latchChitchat: false,
        latchConfessions: false,
      });
    });
  });

  it("blocks unauthenticated reads of user directory", async () => {
    const anonDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(setDoc(doc(anonDb, "users", "ghost"), { fakeName: "Ghost" }));
  });

  it("prevents a blocked user from unblocking themselves", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "users", "alice", "hides", "bob"), {
        until: Timestamp.fromDate(new Date("2100-01-01T00:00:00Z")),
        fakeName: "Stargazer",
        blockedBy: "alice",
      });
    });

    const bobDb = testEnv.authenticatedContext("bob").firestore();
    await assertFails(
      updateDoc(doc(bobDb, "users", "alice", "hides", "bob"), {
        until: Timestamp.fromDate(new Date("2020-01-01T00:00:00Z")),
        fakeName: "Stargazer",
        blockedBy: "alice",
      })
    );
  });

  it("enforces mutedUntil server-side on chitchat writes", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await updateDoc(doc(db, "users", "alice"), {
        mutedUntil: Timestamp.fromDate(new Date("2099-01-01T00:00:00Z")),
      });
    });

    const aliceDb = testEnv.authenticatedContext("alice").firestore();
    await assertFails(
      setDoc(doc(aliceDb, "rooms", "chitchats", "messages", "m1"), {
        senderId: "alice",
        senderName: "Night Owl",
        text: "Should be blocked while muted",
        createdAt: serverTimestamp(),
      })
    );
  });

  it("rejects reserved fake names in /names/{key}", async () => {
    const bobDb = testEnv.authenticatedContext("bob").firestore();
    await assertFails(setDoc(doc(bobDb, "names", "admin"), { uid: "bob" }));
    await assertSucceeds(setDoc(doc(bobDb, "names", "stargazer"), { uid: "bob" }));
    await assertFails(setDoc(doc(bobDb, "names", "campusfox"), { uid: "bob" }));
  });
});
