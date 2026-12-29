/**
 * GMCS CAMPUS v6.1 — Production Cloud Functions (asia-south1)
 * Server-authoritative handlers closing every P0/P1/P2 audit finding:
 * - notifyUnlockedTimeCapsules (P0-3)
 * - enforceShadowBanOnRoomMessage (P1-8)
 * - onPollVoteCreated, unlockKarmaCosmetic, recordDailyStreakIST, onNoteUpvoteWrite (P1-9, P2-21)
 * - submitQuizDuelScore (P1-10)
 * - syncVoiceRoomCounts (P1-12)
 * - deleteViewedOnceMedia (P1-13)
 * - syncRecipientInboxOnDm (P1-15)
 * - awardKarmaOnNoteDrop with 3/day IST cap (P1-17)
 * - deleteMyAccountComplete (P2-20)
 * - cleanupExpiredAmasAndPolls & pruneOldMarketplaceListings (P2-26)
 */

const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");
const { FieldValue, Timestamp } = require("firebase-admin/firestore");

if (!admin.apps.length) {
  admin.initializeApp();
}

const REGION = "asia-south1";
const db = admin.firestore();
const { istDateKey, istWeekKey } = require("./ist");

// ----------------------------------------------------------------------------
// P0-3: Notify authors when their sealed Campus Time Capsule unlocks
// ----------------------------------------------------------------------------
exports.notifyUnlockedTimeCapsules = onSchedule(
  { schedule: "every 60 minutes", region: REGION, timeZone: "Asia/Kolkata" },
  async () => {
    const now = Timestamp.now();
    const snap = await db
      .collection("time_capsules")
      .where("unlockAt", "<=", now)
      .where("notified", "==", false)
      .limit(100)
      .get();

    for (const doc of snap.docs) {
      const data = doc.data() || {};
      const uid = data.authorUid;
      let sent = 0;
      if (!uid) {
        await doc.ref.update({ notified: true }).catch(() => {});
        continue;
      }
        const devSnap = await db.collection("tokens").doc(uid).collection("devices").get();
        const tokens = devSnap.docs
          .map((d) => d.data()?.token)
          .filter((t) => typeof t === "string" && t.length > 20);
        if (tokens.length > 0) {
          const res = await admin
            .messaging()
            .sendEachForMulticast({
              tokens,
              notification: {
                title: "GMCS CAMPUS Time Capsule Unlocked",
                body: `Your capsule "${data.milestoneTitle || "Campus Memory"}" is now open.`,
              },
              data: { target: "time_capsule", capsuleId: doc.id },
            })
            .catch(() => ({ successCount: 0 }));
          sent = res.successCount || 0;
        }
      // Mark notified even when the author has no device token so the hourly
      // job does not retry the same unlocked capsule forever.
      await doc.ref.update({ notified: true }).catch(() => {});
      void sent;
    }
  }
);

// ----------------------------------------------------------------------------
// P1-8: Server-authoritative shadow-ban enforcement on room messages
// ----------------------------------------------------------------------------
async function applyShadowIfBanned(event, uidField = "senderId") {
  const data = event.data?.data();
  if (!data || !data[uidField]) return;
  const u = await db.collection("users").doc(data[uidField]).get();
  if (u.exists && u.data()?.shadowBanned === true) {
    await event.data.ref.update({ shadow: true });
  }
}

exports.enforceShadowBanOnRoomMessage = onDocumentCreated(
  { document: "rooms/{room}/messages/{id}", region: REGION },
  async (event) => {
    await applyShadowIfBanned(event, "senderId");
  }
);

exports.enforceShadowBanOnConfession = onDocumentCreated(
  { document: "rooms/confessions/posts/{postId}", region: REGION },
  async (event) => {
    const authDoc = await db.collection("authors").doc(event.params.postId).get();
    const uid = authDoc.data()?.authorId;
    if (!uid) return;
    const u = await db.collection("users").doc(uid).get();
    if (u.exists && u.data()?.shadowBanned === true) {
      await event.data.ref.update({ shadow: true });
    }
  }
);

exports.enforceShadowBanOnReply = onDocumentCreated(
  { document: "rooms/confessions/posts/{postId}/replies/{replyId}", region: REGION },
  async (event) => {
    const authDoc = await db.collection("replyAuthors").doc(event.params.replyId).get();
    const uid = authDoc.data()?.authorId;
    if (!uid) return;
    const u = await db.collection("users").doc(uid).get();
    if (u.exists && u.data()?.shadowBanned === true) {
      await event.data.ref.update({ shadow: true });
    }
  }
);

exports.enforceShadowBanOnDm = onDocumentCreated(
  { document: "conversations/{cid}/messages/{id}", region: REGION },
  async (event) => applyShadowIfBanned(event, "senderId")
);

exports.enforceShadowBanOnNote = onDocumentCreated(
  { document: "notes_vault/{noteId}", region: REGION },
  async (event) => applyShadowIfBanned(event, "uploaderUid")
);

exports.enforceShadowBanOnListing = onDocumentCreated(
  { document: "campus_listings/{listingId}", region: REGION },
  async (event) => applyShadowIfBanned(event, "sellerUid")
);


// ----------------------------------------------------------------------------
// P1-9: Transactional poll vote counting on polls/{pollId}/votes/{uid}
// ----------------------------------------------------------------------------
exports.onPollVoteCreated = onDocumentCreated(
  { document: "polls/{pollId}/votes/{uid}", region: REGION },
  async (event) => {
    const vote = event.data?.data();
    if (!vote || typeof vote.optionIndex !== "number") return;
    const pollRef = db.collection("polls").doc(event.params.pollId);
    await db.runTransaction(async (tx) => {
      const pollSnap = await tx.get(pollRef);
      if (!pollSnap.exists) return;
      const d = pollSnap.data() || {};
      const counts = Array.isArray(d.counts) ? [...d.counts] : [0, 0, 0, 0];
      const idx = vote.optionIndex;
      if (idx < 0 || idx >= counts.length) return;
      counts[idx] = Number(counts[idx] || 0) + 1;
      tx.update(pollRef, {
        counts,
        totalVotes: FieldValue.increment(1),
      });
    });
  }
);

// ----------------------------------------------------------------------------
// P1-9: Server-validated cosmetic unlock spending Karma points
// ----------------------------------------------------------------------------
const COSMETIC_COSTS = {
  ring_brass_halo: 100,
  pack_med_school: 200,
  ring_emerald_pulse: 350,
  theme_neon_hostel: 500,
  theme_royal_saffron: 800,
  ring_phantom_aurora: 1500,
};

exports.unlockKarmaCosmetic = onCall({ region: REGION }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in required.");
  const cosmeticId = String(request.data?.cosmeticId || "");
  const cost = COSMETIC_COSTS[cosmeticId];
  if (!cost) throw new HttpsError("invalid-argument", "Unknown cosmetic ID.");

  const ref = db.collection("karma_profiles").doc(request.auth.uid);
  let alreadyOwned = false;
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.data() || {};
    const unlocked = Array.isArray(data.unlockedIds) ? data.unlockedIds : [];
    if (unlocked.includes(cosmeticId)) {
      alreadyOwned = true;
      return;
    }
    const pts = Number(data.points || 0);
    if (pts < cost) {
      throw new HttpsError("failed-precondition", "Insufficient Karma points.");
    }
    tx.set(
      ref,
      {
        points: FieldValue.increment(-cost),
        unlockedIds: FieldValue.arrayUnion(cosmeticId),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  });
  return { unlocked: true, cosmeticId, alreadyOwned };
});

// ----------------------------------------------------------------------------
// P1-9 & P2-21: Server-authoritative IST daily streak callable
// ----------------------------------------------------------------------------
exports.recordDailyStreakIST = onCall({ region: REGION }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in required.");
  const uid = request.auth.uid;
  const today = istDateKey();
  const yesterday = istDateKey(new Date(Date.now() - 24 * 60 * 60 * 1000));
  const userRef = db.collection("users").doc(uid);

  const result = await db.runTransaction(async (tx) => {
    const snap = await tx.get(userRef);
    const d = snap.data() || {};
    if (d.lastActiveDate === today) {
      return { streakDays: Number(d.streakDays || 1), awarded: false };
    }
    const prev = Number(d.streakDays || 0);
    const updated = d.lastActiveDate === yesterday ? prev + 1 : 1;
    tx.update(userRef, {
      streakDays: updated,
      lastActiveDate: today,
      lastStreakDate: today,
    });
    return { streakDays: updated, awarded: true };
  });
  if (result.awarded) {
    await db.collection("karma_profiles").doc(uid).set(
      {
        points: FieldValue.increment(10),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  }
  return { streakDays: result.streakDays, dateKey: today };
});

// ----------------------------------------------------------------------------
// P1-9: Transactional notes_vault upvote counter via upvotes/{uid} subcollection
// ----------------------------------------------------------------------------
exports.onNoteUpvoteWrite = onDocumentWritten(
  { document: "notes_vault/{noteId}/upvotes/{uid}", region: REGION },
  async (event) => {
    const before = event.data?.before?.exists;
    const after = event.data?.after?.exists;
    if (before === after) return;
    const delta = after ? 1 : -1;
    const voterUid = event.params.uid;
    await db
      .collection("notes_vault")
      .doc(event.params.noteId)
      .update({
        upvotes: FieldValue.increment(delta),
        upvoterUids: after
          ? FieldValue.arrayUnion(voterUid)
          : FieldValue.arrayRemove(voterUid),
      })
      .catch(() => {});
  }
);

// ----------------------------------------------------------------------------
// P1-10: Validated Quiz Duel score submission callable
// ----------------------------------------------------------------------------
exports.submitQuizDuelScore = onCall({ region: REGION }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in required.");
  const uid = request.auth.uid;
  const { fakeName, correctCount, elapsedMs } = request.data || {};
  const correct = Number(correctCount);
  const elapsed = Number(elapsedMs);
  if (
    !Number.isInteger(correct) ||
    correct < 0 ||
    correct > 5 ||
    !Number.isFinite(elapsed) ||
    elapsed < 2000 ||
    elapsed > 180000
  ) {
    throw new HttpsError("invalid-argument", "Invalid quiz duel telemetry.");
  }
  const remaining = Math.max(0, Math.min(120000, 120000 - elapsed));
  const score = correct * 100 + (correct === 0 ? 0 : Math.round(remaining / 1000));
  const wk = istWeekKey();
  const docRef = db.collection("quiz_leaderboard").doc(`${wk}_${uid}`);

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(docRef);
    const prevBest = Number(snap.data()?.bestScore || 0);
    const prevFast = Number(snap.data()?.fastestMs || 120000);
    tx.set(
      docRef,
      {
        uid,
        fakeName: String(fakeName || "Student").slice(0, 24),
        weekKey: wk,
        bestScore: Math.max(prevBest, score),
        fastestMs: Math.min(prevFast, Math.round(elapsed)),
        totalPlayed: FieldValue.increment(1),
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true }
    );
  });
  return { score, weekKey: wk };
});

// ----------------------------------------------------------------------------
// P1-12: Server-maintained Voice Room speaker/listener counts
// ----------------------------------------------------------------------------
exports.syncVoiceRoomCounts = onDocumentWritten(
  { document: "voice_rooms/{roomId}/participants/{uid}", region: REGION },
  async (event) => {
    const roomRef = db.collection("voice_rooms").doc(event.params.roomId);
    const parts = await roomRef.collection("participants").get();
    let speakers = 0;
    let listeners = 0;
    parts.forEach((p) => {
      const r = p.data()?.role;
      if (r === "host" || r === "speaker") speakers++;
      else listeners++;
    });
    await roomRef
      .update({
        speakerCount: speakers,
        listenerCount: listeners,
        ...(speakers + listeners === 0 ? { isLive: false } : {}),
      })
      .catch(() => {});
  }
);

// ----------------------------------------------------------------------------
// P1-13: Delete Storage file once a view-once DM message has been viewed
// ----------------------------------------------------------------------------
async function deleteViewedOnceMedia(event) {
  const before = event.data?.before?.data() || {};
  const after = event.data?.after?.data() || {};
  if (after.viewOnce !== true) return;
  let objPath = after.mediaPath ? String(after.mediaPath) : "";
  if (!objPath && after.mediaUrl) {
    const m = String(after.mediaUrl).match(/\/o\/([^?]+)/);
    if (m && m[1]) objPath = decodeURIComponent(m[1]);
  }
  if (!objPath) return;
  const prevCount = Array.isArray(before.viewedBy) ? before.viewedBy.length : 0;
  const nextCount = Array.isArray(after.viewedBy) ? after.viewedBy.length : 0;
  if (prevCount === 0 && nextCount > 0) {
    await admin.storage().bucket().file(objPath).delete().catch(() => {});
    await event.data.after.ref.update({ mediaUrl: "", mediaPath: "" }).catch(() => {});
  }
}

exports.deleteViewedOnceDmMedia = onDocumentUpdated(
  { document: "conversations/{cid}/messages/{id}", region: REGION },
  deleteViewedOnceMedia
);

exports.deleteViewedOnceRoomMedia = onDocumentUpdated(
  { document: "rooms/{room}/messages/{id}", region: REGION },
  deleteViewedOnceMedia
);

// ----------------------------------------------------------------------------
// P1-15: Server-side recipient inbox update on DM create (stops inbox spam)
// ----------------------------------------------------------------------------
exports.syncRecipientInboxOnDm = onDocumentCreated(
  { document: "conversations/{cid}/messages/{id}", region: REGION },
  async (event) => {
    const m = event.data?.data();
    if (!m || !m.senderId || !m.recipientId) return;
    const snippet = m.encrypted === true ? "Encrypted message" : String(m.text || "").slice(0, 80);
    await db
      .collection("inbox")
      .doc(m.recipientId)
      .collection("peers")
      .doc(m.senderId)
      .set(
        {
          fakeName: String(m.senderName || "Stranger").slice(0, 24),
          lastText: snippet,
          lastAt: FieldValue.serverTimestamp(),
          unread: FieldValue.increment(1),
          conversationId: event.params.cid,
        },
        { merge: true }
      );
  }
);

// ----------------------------------------------------------------------------
// P1-17: Anti-farming Karma award on Note Drop (max 3 awards per user per IST day)
// ----------------------------------------------------------------------------
exports.awardKarmaOnNoteDrop = onDocumentCreated(
  { document: "notes_vault/{noteId}", region: REGION },
  async (event) => {
    const data = event.data?.data();
    if (!data || !data.uploaderUid) return;
    if (String(data.contentSummary || "").trim().length < 25) return;

    const today = istDateKey();
    const ref = db.collection("karma_profiles").doc(data.uploaderUid);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      const daily = (snap.data()?.dailyAwards || {})[today] || 0;
      if (daily >= 3) return;
      tx.set(
        ref,
        {
          points: FieldValue.increment(15),
          [`dailyAwards.${today}`]: daily + 1,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    });
  }
);

// ----------------------------------------------------------------------------
// P2-20 / v6.4: Unlimited Paginated Account Purge & Content Anonymization
// ----------------------------------------------------------------------------
async function deleteQueryInBatches(query) {
  while (true) {
    const snap = await query.limit(400).get();
    if (snap.empty) break;
    const b = db.batch();
    snap.docs.forEach((d) => b.delete(d.ref));
    await b.commit();
    if (snap.size < 400) break;
  }
}

async function anonymizeQueryInBatches(query, patch) {
  while (true) {
    const snap = await query.limit(400).get();
    if (snap.empty) break;
    const b = db.batch();
    snap.docs.forEach((d) => b.update(d.ref, patch));
    await b.commit();
    if (snap.size < 400) break;
  }
}

async function purgeDeletedAccount(uid) {
  // 1. Delete direct user-owned root docs
  const singleDocs = [
    db.collection("users").doc(uid),
    db.collection("private").doc(uid),
    db.collection("e2ee_keys").doc(uid),
    db.collection("karma_profiles").doc(uid),
    db.collection("spot_checkins").doc(uid),
  ];
  for (const ref of singleDocs) {
    await ref.delete().catch(() => {});
  }

  // 2. Delete all paginated subcollections (no 250-doc ceiling)
  const subCols = [
    db.collection("users").doc(uid).collection("crushes"),
    db.collection("users").doc(uid).collection("hides"),
    db.collection("users").doc(uid).collection("mine").doc("posts").collection("ids"),
    db.collection("users").doc(uid).collection("mine").doc("replies").collection("ids"),
    db.collection("tokens").doc(uid).collection("devices"),
    db.collection("inbox").doc(uid).collection("peers"),
  ];
  for (const colRef of subCols) {
    await deleteQueryInBatches(colRef);
  }

  // 3a. Redact confessions & replies owned by uid via authors / replyAuthors before purging identity maps
  const postAuthSnap = await db.collection("authors").where("authorId", "==", uid).get();
  for (const ad of postAuthSnap.docs) {
    await db.collection("rooms").doc("confessions").collection("posts").doc(ad.id)
      .update({ text: "[deleted]", deleted: true }).catch(() => {});
  }
  const replyAuthSnap = await db.collection("replyAuthors").where("authorId", "==", uid).get();
  for (const rd of replyAuthSnap.docs) {
    const postId = rd.data()?.postId;
    if (!postId) continue;
    await db
      .collection("rooms")
      .doc("confessions")
      .collection("posts")
      .doc(String(postId))
      .collection("replies")
      .doc(rd.id)
      .update({ text: "[deleted]", deleted: true })
      .catch(() => {});
  }

  // 3b. Delete identifying mappings & owned top-level records
  for (const [col, field] of [
    ["authors", "authorId"],
    ["replyAuthors", "authorId"],
    ["names", "uid"],
    ["notes_vault", "uploaderUid"],
    ["campus_listings", "sellerUid"],
    ["time_capsules", "authorUid"],
    ["amas", "hostUid"],
    ["quiz_leaderboard", "uid"],
  ]) {
    await deleteQueryInBatches(db.collection(col).where(field, "==", uid));
  }

  const matchSnap = await db
    .collection("crush_matches")
    .where("uids", "array-contains", uid)
    .get();
  for (const match of matchSnap.docs) {
    await match.ref.delete().catch(() => {});
  }

  // 4. Anonymize historical chat messages, DMs, confessions, replies & AMA questions
  const anonMsgPatch = {
    senderId: "deleted",
    senderName: "Deleted User",
    text: "[deleted]",
    mediaUrl: "",
    mediaPath: "",
    deleted: true,
  };
  await anonymizeQueryInBatches(
    db.collectionGroup("messages").where("senderId", "==", uid),
    anonMsgPatch
  );
  await anonymizeQueryInBatches(
    db.collection("rooms").doc("confessions").collection("posts").where("authorId", "==", uid),
    { authorId: "deleted", text: "[deleted]", deleted: true }
  );
  await anonymizeQueryInBatches(
    db.collectionGroup("replies").where("authorId", "==", uid),
    { authorId: "deleted", text: "[deleted]", deleted: true }
  );
  await anonymizeQueryInBatches(
    db.collectionGroup("questions").where("authorId", "==", uid),
    { authorId: "deleted", text: "[deleted]" }
  );
  await anonymizeQueryInBatches(
    db.collectionGroup("messages").where("uid", "==", uid),
    { uid: "deleted", senderName: "Deleted User", text: "[deleted]" }
  );

  // 5. Tightened Storage cleanup: delete only this user's own prefixes
  const bucket = admin.storage().bucket();
  await bucket.deleteFiles({ prefix: `media/chitchats/${uid}/` }).catch(() => {});
  await bucket.deleteFiles({ prefix: `media/after_hours/${uid}/` }).catch(() => {});
  const convSnap = await db
    .collection("conversations")
    .where("members", "array-contains", uid)
    .get();
  for (const conv of convSnap.docs) {
    await bucket
      .deleteFiles({ prefix: `media/dm/${conv.id}/${uid}/` })
      .catch(() => {});
    const members = Array.isArray(conv.data()?.members) ? conv.data().members : [];
    for (const other of members) {
      if (other && other !== uid) {
        await db
          .collection("inbox")
          .doc(String(other))
          .collection("peers")
          .doc(uid)
          .delete()
          .catch(() => {});
      }
    }
  }

  await admin.auth().deleteUser(uid).catch(() => {});
  return { purged: true, uid };
}

exports.purgeDeletedAccount = purgeDeletedAccount;

exports.deleteMyAccountComplete = onCall({ region: REGION }, async (request) => {
  if (!request.auth) throw new HttpsError("unauthenticated", "Sign in required.");
  if (request.auth.token.admin === true) {
    throw new HttpsError("failed-precondition", "Owner account cannot be deleted.");
  }
  return purgeDeletedAccount(request.auth.uid);
});

// ----------------------------------------------------------------------------
// P2-26: Scheduled cleanup of expired AMAs, Polls, and stale 45d listings
// ----------------------------------------------------------------------------
exports.cleanupExpiredAmasAndPolls = onSchedule(
  { schedule: "every 24 hours", region: REGION, timeZone: "Asia/Kolkata" },
  async () => {
    const now = Timestamp.now();
    for (const col of ["amas", "polls"]) {
      const expired = await db
        .collection(col)
        .where("expiresAt", "<=", now)
        .limit(100)
        .get();
      for (const doc of expired.docs) {
        await db.recursiveDelete(doc.ref);
      }
    }
  }
);

exports.pruneOldMarketplaceListings = onSchedule(
  { schedule: "every 24 hours", region: REGION, timeZone: "Asia/Kolkata" },
  async () => {
    const cutoff = Timestamp.fromMillis(
      Date.now() - 45 * 24 * 60 * 60 * 1000
    );
    const stale = await db
      .collection("campus_listings")
      .where("resolved", "==", false)
      .where("createdAt", "<=", cutoff)
      .limit(200)
      .get();
    if (stale.empty) return;
    const batch = db.batch();
    stale.docs.forEach((doc) => batch.update(doc.ref, { resolved: true }));
    await batch.commit();
  }
);

// ----------------------------------------------------------------------------
// P1-6: Sync recipient inbox blocked status server-side when hide is written
// ----------------------------------------------------------------------------
exports.onHideWriteSyncInbox = onDocumentWritten(
  { document: "users/{uid}/hides/{other}", region: REGION },
  async (event) => {
    const { uid, other } = event.params;
    const after = event.data?.after?.data();
    if (!after) return;
    const untilMs = after.until?.toMillis ? after.until.toMillis() : 0;
    const isBlocked = untilMs > Date.now() + 60000;
    await db
      .collection("inbox")
      .doc(uid)
      .collection("peers")
      .doc(other)
      .set(
        isBlocked
          ? { blocked: true, fakeName: String(after.fakeName || "") }
          : { blocked: false, conversationId: "", lastText: "", unread: 0 },
        { merge: true }
      )
      .catch(() => {});
  }
);
