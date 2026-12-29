const functions = require("firebase-functions/v1");
const admin = require("firebase-admin");
const { FieldValue } = require("firebase-admin/firestore");
const { istDateKey } = require("./ist");

admin.initializeApp();
const db = admin.firestore();
const region = functions.region("asia-south1");

const BLOCKED_LINK_REGEX = /(https?:\/\/[^\s]+|bit\.ly\/|t\.me\/|wa\.me\/)/i;
const SPAM_REPEAT_REGEX = /(.)\1{14,}/;

const DAILY_PROMPTS = [
  "What is one unspoken rule every GMCS student learns in their first month?",
  "Drop your most controversial opinion about campus canteen food.",
  "Who is the unsung hero of your batch right now (fake names or hints only)?",
  "What is the wildest thing that happened during a lecture this week?",
  "If you could teleport anywhere from campus right now, where would you go?",
  "Best late-night study snack that actually keeps you awake?",
  "One thing you wish seniors had told you on Day 1 at GMCS?",
];

async function deviceTokenDocs(uid) {
  const snap = await db.collection("tokens").doc(uid).collection("devices").get();
  return snap.docs
    .map((d) => ({ ref: d.ref, token: d.get("token") }))
    .filter((item) => typeof item.token === "string" && item.token.length > 0);
}

async function sendAndPrune(tokenDocs, payloadBuilder) {
  if (tokenDocs.length === 0) return;

  for (let i = 0; i < tokenDocs.length; i += 400) {
    const chunk = tokenDocs.slice(i, i + 400);
    const tokens = chunk.map((c) => c.token);
    const res = await admin.messaging().sendEachForMulticast(payloadBuilder(tokens));

    const staleRefs = [];
    res.responses.forEach((r, idx) => {
      if (!r.success && r.error) {
        const code = r.error.code || "";
        if (
          code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token"
        ) {
          staleRefs.push(chunk[idx].ref);
        }
      }
    });

    if (staleRefs.length > 0) {
      const batch = db.batch();
      staleRefs.forEach((ref) => batch.delete(ref));
      await batch.commit();
    }
  }
}

async function roomAlert(latchField, body, open, senderId) {
  const users = await db
    .collection("users")
    .where("alertsOn", "==", true)
    .where("banned", "==", false)
    .get();

  const targets = users.docs.filter(
    (doc) => doc.id !== senderId && doc.get(latchField) !== true
  );
  if (targets.length === 0) return;

  const picked = [];
  for (let i = 0; i < targets.length; i += 50) {
    const slice = targets.slice(i, i + 50);
    const tokenLists = await Promise.all(slice.map((doc) => deviceTokenDocs(doc.id)));
    slice.forEach((doc, idx) => {
      if (tokenLists[idx].length > 0) {
        picked.push({ id: doc.id, tokenDocs: tokenLists[idx] });
      }
    });
  }
  if (picked.length === 0) return;

  for (let i = 0; i < picked.length; i += 400) {
    const batch = db.batch();
    picked.slice(i, i + 400).forEach((row) => {
      batch.update(db.collection("users").doc(row.id), { [latchField]: true });
    });
    await batch.commit();
  }

  const allTokenDocs = picked.flatMap((p) => p.tokenDocs);
  await sendAndPrune(allTokenDocs, (tokens) => ({
    tokens,
    data: { channel: "room", open },
    notification: { title: "GMCS CAMPUS", body },
    android: { priority: "high", notification: { channelId: "campus_room" } },
    apns: { payload: { aps: { sound: "default" } } },
  }));
}

async function bumpStat(field, delta = 1) {
  await db
    .collection("stats")
    .doc("overview")
    .set(
      {
        [field]: FieldValue.increment(delta),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
}

async function autoModerateText(snap, kind, postId = "") {
  const data = snap.data() || {};
  const text = typeof data.text === "string" ? data.text : "";
  if (!text) return false;

  const hasLink = BLOCKED_LINK_REGEX.test(text);
  const hasSpam = SPAM_REPEAT_REGEX.test(text);
  if (!hasLink && !hasSpam) return false;

  await snap.ref.update({ shadow: true });
  await db.collection("reports").add({
    kind,
    targetId: snap.id,
    postId,
    preview: `[AUTO-FLAG: ${hasLink ? "LINK" : "SPAM"}] ${text.slice(0, 160)}`,
    reporterId: "system_automod",
    createdAt: FieldValue.serverTimestamp(),
  });
  return true;
}

exports.onChitchat = region.firestore
  .document("rooms/chitchats/messages/{id}")
  .onCreate(async (snap) => {
    const m = snap.data() || {};
    await bumpStat("totalChitchats", 1);
    if (m.shadow === true) return;
    const flagged = await autoModerateText(snap, "chitchat");
    if (flagged) return;

    await roomAlert(
      "latchChitchat",
      "Campus is buzzing in Anonymous chitchats",
      "chitchats",
      m.senderId || ""
    );
  });

exports.onConfession = region.firestore
  .document("rooms/confessions/posts/{id}")
  .onCreate(async (snap, context) => {
    const m = snap.data() || {};
    await bumpStat("totalConfessions", 1);
    if (m.shadow === true) return;
    const flagged = await autoModerateText(snap, "confession");
    if (flagged) return;

    const author = await db.collection("authors").doc(context.params.id).get();
    const senderId = author.exists ? author.get("authorId") || "" : "";
    await roomAlert(
      "latchConfessions",
      "Someone just dropped a new confession",
      "confessions",
      senderId
    );
  });

exports.onReply = region.firestore
  .document("rooms/confessions/posts/{postId}/replies/{id}")
  .onCreate(async (snap, context) => {
    const m = snap.data() || {};
    if (m.shadow === true) return;
    const postId = context.params.postId;
    const flagged = await autoModerateText(snap, "reply", postId);
    if (flagged) return;

    const replyAuthor = await db.collection("replyAuthors").doc(context.params.id).get();
    const replierId = replyAuthor.exists ? replyAuthor.get("authorId") || "" : "";

    const postAuthor = await db.collection("authors").doc(postId).get();
    const opId = postAuthor.exists ? postAuthor.get("authorId") || "" : "";
    if (opId && opId !== replierId) {
      const opUser = await db.collection("users").doc(opId).get();
      if (opUser.exists && opUser.get("alertsOn") === true && opUser.get("banned") !== true) {
        const tokens = await deviceTokenDocs(opId);
        await sendAndPrune(tokens, (t) => ({
          tokens: t,
          data: { channel: "room", open: "confessions" },
          notification: {
            title: "New reply on your confession",
            body: (snap.get("text") || "").slice(0, 90) || "Tap to read the reply",
          },
          android: { priority: "high", notification: { channelId: "campus_dm" } },
          apns: { payload: { aps: { sound: "default" } } },
        }));
      }
    }

    await roomAlert("latchConfessions", "New activity in Confessions", "confessions", replierId);
  });

exports.onDm = region.firestore
  .document("conversations/{cid}/messages/{id}")
  .onCreate(async (snap) => {
    const m = snap.data() || {};
    await bumpStat("totalDms", 1);
    const id = m.recipientId || "";
    if (!id) return;
    const user = await db.collection("users").doc(id).get();
    if (!user.exists || user.get("alertsOn") !== true || user.get("banned") === true) {
      return;
    }
    const body = m.encrypted === true
      ? "🔒 Encrypted message"
      : m.mediaType === "image"
        ? m.viewOnce
          ? "Sent a view-once photo"
          : "Sent a photo"
        : m.mediaType === "voice"
          ? "Sent a voice note"
          : m.text || "New message";

    const tokenDocs = await deviceTokenDocs(id);
    await sendAndPrune(tokenDocs, (tokens) => ({
      tokens,
      data: { channel: "dm", open: "strangers" },
      notification: {
        title: m.senderName || "GMCS CAMPUS",
        body,
      },
      android: { priority: "high", notification: { channelId: "campus_dm" } },
      apns: { payload: { aps: { sound: "default" } } },
    }));
  });

exports.onUserCreated = region.firestore
  .document("users/{uid}")
  .onCreate(async () => {
    await bumpStat("totalUsers", 1);
  });

exports.onUserUpdated = region.firestore
  .document("users/{uid}")
  .onUpdate(async (change, context) => {
    const beforeBanned = change.before.get("banned") === true;
    const afterBanned = change.after.get("banned") === true;
    if (!beforeBanned && afterBanned) {
      try {
        await admin.auth().revokeRefreshTokens(context.params.uid);
      } catch (_) {}
    }
  });

// Scheduled midnight IST drop: posts a fresh daily campus prompt.
exports.scheduledDailyPrompt = region.pubsub
  .schedule("0 0 * * *")
  .timeZone("Asia/Kolkata")
  .onRun(async () => {
    const now = new Date();
    const ist = new Date(now.getTime() + 5.5 * 60 * 60 * 1000);
    const key = istDateKey(now);
    const dayIndex = Math.floor(ist.getTime() / (24 * 60 * 60 * 1000));
    const question = DAILY_PROMPTS[dayIndex % DAILY_PROMPTS.length];

    await db.collection("prompts").doc("current").set({
      dateKey: key,
      question,
      updatedAt: FieldValue.serverTimestamp(),
    });
    return null;
  });

// Scheduled 4:00 AM IST sunrise wipe: clears all ephemeral After Hours messages.
exports.wipeAfterHoursAtSunrise = region.pubsub
  .schedule("0 4 * * *")
  .timeZone("Asia/Kolkata")
  .onRun(async () => {
    const col = db.collection("rooms").doc("after_hours").collection("messages");
    let snap = await col.limit(400).get();
    while (!snap.empty) {
      const batch = db.batch();
      snap.docs.forEach((d) => batch.delete(d.ref));
      await batch.commit();
      snap = await col.limit(400).get();
    }
    return null;
  });

exports.deleteMyAccount = region.https.onCall(async (data, context) => {
  if (!context.auth) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in first.");
  }
  const uid = context.auth.uid;
  if (context.auth.token.admin === true) {
    throw new functions.https.HttpsError(
      "failed-precondition",
      "The owner account can't be deleted."
    );
  }
  const user = await db.collection("users").doc(uid).get();
  if (user.exists && user.get("banned") === true) {
    throw new functions.https.HttpsError(
      "failed-precondition",
      "A banned account can't be deleted."
    );
  }
  const { purgeDeletedAccount } = require("./functions_v6_extensions");
  await purgeDeletedAccount(uid);
  await bumpStat("totalUsers", -1);
  return { ok: true };
});

// Re-export all GMCS CAMPUS v5.0 Cloud Functions (Crush Radar, TTL Sweepers, Karma, Smart Push)
Object.assign(exports, require("./functions_v5_extensions"));
Object.assign(exports, require("./functions_v6_extensions"));
