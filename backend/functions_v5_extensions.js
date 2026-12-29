/**
 * GMCS CAMPUS v5.0 — Cloud Functions Extensions (asia-south1)
 * - registerCrushCommitment: Zero-knowledge double-opt-in Crush Radar matcher
 * - sweepExpiredCheckinsAndPopups: Hourly TTL cleaner for Spot Check-Ins & 24h Pop-Up Rooms
 * - sweepBurnedDmMessages: 5-minute TTL enforcer for Disappearing Stranger DM messages
 * - awardCampusKarmaOnRelate: Server-authoritative Karma & Tier unlock engine
 * - sendPrivacySafePush: Respects lock-screen redaction & user quiet hours
 * - cleanupStaleVoiceRooms: Closes abandoned Chai Table voice rooms automatically
 */

const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");
const { FieldValue, Timestamp } = require("firebase-admin/firestore");

const REGION = "asia-south1";
if (!admin.apps.length) {
  admin.initializeApp();
}
const db = admin.firestore();

/**
 * 1. DOUBLE-OPT-IN CRUSH RADAR MATCHER
 * Stores a student's salted SHA-256 crush commitment and checks if any other
 * student already committed to `myNameHash` whose own `myNameHash` equals `targetHash`.
 */
exports.registerCrushCommitment = onCall({ region: REGION }, async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Sign in to use Crush Radar.");
  }
  const uid = request.auth.uid;
  const { targetHash, myNameHash, myFakeName, targetDisplayHint } = request.data || {};
  if (
    typeof targetHash !== "string" ||
    targetHash.length !== 64 ||
    typeof myNameHash !== "string" ||
    myNameHash.length !== 64
  ) {
    throw new HttpsError("invalid-argument", "Invalid SHA-256 commitment.");
  }

  const userCrushesRef = db.collection("users").doc(uid).collection("crushes");
  const existing = await userCrushesRef.get();
  if (existing.size >= 3) {
    throw new HttpsError("resource-exhausted", "Maximum 3 active crush slots.");
  }

  const myCrushDoc = userCrushesRef.doc();
  await myCrushDoc.set({
    ownerUid: uid,
    myNameHash,
    myFakeName: String(myFakeName || "Student").slice(0, 32),
    targetHash,
    targetDisplayHint: String(targetDisplayHint || "Secret").slice(0, 20),
    matched: false,
    createdAt: FieldValue.serverTimestamp(),
  });

  // Search for a reciprocal commitment across collectionGroup('crushes')
  const reciprocalSnap = await db
    .collectionGroup("crushes")
    .where("myNameHash", "==", targetHash)
    .where("targetHash", "==", myNameHash)
    .where("matched", "==", false)
    .limit(1)
    .get();

  if (reciprocalSnap.empty) {
    return { matched: false };
  }

  const partnerDoc = reciprocalSnap.docs[0];
  const partnerData = partnerDoc.data();
  const partnerUid = partnerData.ownerUid;
  if (!partnerUid || partnerUid === uid) {
    return { matched: false };
  }

  const pairUids = [uid, partnerUid].sort();
  const matchId = `crush_${pairUids[0]}_${pairUids[1]}`;
  const dmThreadId = pairUids.join("_");

  const batch = db.batch();
  batch.set(
    db.collection("crush_matches").doc(matchId),
    {
      uids: pairUids,
      namesByUid: {
        [uid]: String(myFakeName || "Student"),
        [partnerUid]: String(partnerData.myFakeName || "Campus Match"),
      },
      dmThreadId,
      matchedAt: FieldValue.serverTimestamp(),
      revealedByUids: [uid],
    },
    { merge: true }
  );
  batch.update(myCrushDoc, {
    matched: true,
    matchId,
    matchedFakeName: String(partnerData.myFakeName || "Campus Match"),
  });
  batch.update(partnerDoc.ref, {
    matched: true,
    matchId,
    matchedFakeName: String(myFakeName || "Student"),
  });
  await batch.commit();

  // Notify the partner using privacy-safe redacted push
  await dispatchPrivacySafePush({
    targetUid: partnerUid,
    channel: "crush",
    rawTitle: "Mutual Crush Match!",
    rawBody: `${myFakeName} also picked you on Crush Radar.`,
    routeTarget: "crush_radar",
  });

  return { matched: true, matchId, dmThreadId };
});

/**
 * 2. HOURLY SWEEPER FOR EXPIRED SPOT CHECK-INS & 24H POP-UP ROOMS
 */
exports.sweepExpiredCheckinsAndPopups = onSchedule(
  { schedule: "every 60 minutes", region: REGION, timeZone: "Asia/Kolkata" },
  async () => {
    const now = Timestamp.now();

    // Expire 2-hour spot check-ins
    const expiredCheckins = await db
      .collection("spot_checkins")
      .where("expiresAt", "<=", now)
      .limit(300)
      .get();
    if (!expiredCheckins.empty) {
      const batch = db.batch();
      expiredCheckins.docs.forEach((doc) => batch.delete(doc.ref));
      await batch.commit();
    }

    // Archive expired 24-hour Pop-Up Rooms
    const expiredRooms = await db
      .collection("popup_rooms")
      .where("archived", "==", false)
      .where("expiresAt", "<=", now)
      .limit(100)
      .get();
    if (!expiredRooms.empty) {
      const batch = db.batch();
      expiredRooms.docs.forEach((doc) =>
        batch.update(doc.ref, { archived: true })
      );
      await batch.commit();
    }
  }
);

/**
 * 3. DISAPPEARING STRANGER DM BURN TIMER ENFORCER (EVERY 5 MINUTES)
 */
exports.sweepBurnedDmMessages = onSchedule(
  { schedule: "every 5 minutes", region: REGION, timeZone: "Asia/Kolkata" },
  async () => {
    const now = Timestamp.now();
    const burnedSnap = await db
      .collectionGroup("messages")
      .where("expiresAt", "<=", now)
      .limit(400)
      .get();

    if (burnedSnap.empty) return;
    const batch = db.batch();
    burnedSnap.docs.forEach((doc) => batch.delete(doc.ref));
    await batch.commit();
  }
);

/**
 * 4. AUTO-CLOSE ABANDONED CHAI TABLE VOICE ROOMS
 */
exports.cleanupStaleVoiceRooms = onSchedule(
  { schedule: "every 15 minutes", region: REGION, timeZone: "Asia/Kolkata" },
  async () => {
    const cutoff = Timestamp.fromMillis(
      Date.now() - 3 * 60 * 60 * 1000
    );
    const staleRooms = await db
      .collection("voice_rooms")
      .where("isLive", "==", true)
      .where("createdAt", "<=", cutoff)
      .limit(50)
      .get();

    for (const doc of staleRooms.docs) {
      const parts = await doc.ref.collection("participants").limit(1).get();
      if (parts.empty) {
        await doc.ref.update({ isLive: false, speakerCount: 0, listenerCount: 0 });
      }
    }
  }
);

/**
 * 5. SERVER-AUTHORITATIVE CAMPUS KARMA ENGINE
 * Awards +8 Karma whenever a student posts a helpful thread reply.
 */
exports.awardKarmaOnConfessionRelate = onDocumentCreated(
  {
    document: "rooms/confessions/posts/{postId}/relates/{uid}",
    region: REGION,
  },
  async (event) => {
    const uid = event.params.uid;
    if (!uid) return;
    await db.collection("karma_profiles").doc(uid).set(
      {
        points: FieldValue.increment(5),
        confessionRelates: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  }
);

exports.awardKarmaOnAmaHosted = onDocumentCreated(
  {
    document: "amas/{amaId}",
    region: REGION,
  },
  async (event) => {
    const hostUid = event.data?.data()?.hostUid;
    if (!hostUid) return;
    await db.collection("karma_profiles").doc(hostUid).set(
      {
        points: FieldValue.increment(40),
        amasHosted: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  }
);

exports.awardKarmaOnThreadReply = onDocumentCreated(
  {
    document: "rooms/{room}/messages/{msgId}/thread_replies/{replyId}",
    region: REGION,
  },
  async (event) => {
    const data = event.data?.data();
    if (!data || !data.uid) return;
    const karmaRef = db.collection("karma_profiles").doc(data.uid);
    await karmaRef.set(
      {
        points: FieldValue.increment(8),
        helpfulReplies: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  }
);

/**
 * 6. PRIVACY-SAFE PUSH NOTIFICATION HELPER
 * Respects per-user lock-screen redaction and IST quiet hours.
 */
async function dispatchPrivacySafePush({
  targetUid,
  channel,
  rawTitle,
  rawBody,
  routeTarget,
}) {
  const userSnap = await db.collection("users").doc(targetUid).get();
  if (!userSnap.exists) return;
  const user = userSnap.data() || {};
  const devSnap = await db.collection("tokens").doc(targetUid).collection("devices").get();
  const tokens = devSnap.docs
    .map((d) => d.data()?.token)
    .filter((t) => typeof t === "string" && t.length > 20);
  if (!tokens.length) return;

  const prefs = user.pushPrefs || {
    redactLockScreen: true,
    quietHoursEnabled: true,
    quietStartHour: 2,
    quietEndHour: 8,
  };

  // Compute current IST hour (UTC+5:30)
  const istNow = new Date(Date.now() + 5.5 * 60 * 60 * 1000);
  const istHour = istNow.getUTCHours();
  if (prefs.quietHoursEnabled) {
    const start = Number(prefs.quietStartHour ?? 2);
    const end = Number(prefs.quietEndHour ?? 8);
    const inQuiet =
      start < end
        ? istHour >= start && istHour < end
        : istHour >= start || istHour < end;
    if (inQuiet && channel !== "crush") {
      return; // Defer non-critical alerts during DND quiet hours
    }
  }

  const title = prefs.redactLockScreen ? "GMCS CAMPUS" : rawTitle;
  const body = prefs.redactLockScreen
    ? channel === "crush"
      ? "Something secret just unlocked on your radar."
      : "New whisper waiting on GMCS CAMPUS."
    : rawBody;

  await admin.messaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    data: { target: routeTarget || "home", channel },
    android: { priority: "high" },
  });
}
