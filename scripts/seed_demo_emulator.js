/**
 * Seeds the local Firebase emulators with fictional campus demo data.
 * No real phone numbers, tokens, or secrets.
 *
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 \
 *   FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
 *   node scripts/seed_demo_emulator.js
 */
const path = require("path");
const admin = require(path.join(__dirname, "..", "backend", "node_modules", "firebase-admin"));

const PROJECT_ID = process.env.GCLOUD_PROJECT || "demo-gmcs";

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  process.env.FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080";
}
if (!process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  process.env.FIREBASE_AUTH_EMULATOR_HOST = "127.0.0.1:9099";
}

admin.initializeApp({ projectId: PROJECT_ID });
const db = admin.firestore();
const auth = admin.auth();
const now = admin.firestore.Timestamp.now();
const minutesAgo = (m) =>
  admin.firestore.Timestamp.fromMillis(Date.now() - m * 60 * 1000);
const hoursFromNow = (h) =>
  admin.firestore.Timestamp.fromMillis(Date.now() + h * 60 * 60 * 1000);
const daysFromNow = (d) => hoursFromNow(d * 24);

function istDateKey(date = new Date()) {
  return new Date(date.getTime() + 5.5 * 60 * 60 * 1000)
    .toISOString()
    .slice(0, 10);
}

function istWeekKey(date = new Date()) {
  const ist = new Date(date.getTime() + 5.5 * 60 * 60 * 1000);
  const year = ist.getUTCFullYear();
  const dayOfYear =
    Math.floor((ist - new Date(Date.UTC(year, 0, 1))) / 86400000) + 1;
  const weekday = ist.getUTCDay() || 7;
  const week = Math.max(
    1,
    Math.min(53, Math.floor((dayOfYear - weekday + 10) / 7)),
  );
  return `${year}-W${String(week).padStart(2, "0")}`;
}

const users = [
  {
    uid: "demo-student",
    phone: "+919000000001",
    fakeName: "NightOwl",
    vibe: "Post-night duty",
    streakDays: 6,
    banned: false,
  },
  {
    uid: "demo-friend",
    phone: "+919000000002",
    fakeName: "ChaiWala",
    vibe: "Canteen regular",
    streakDays: 3,
    banned: false,
  },
  {
    uid: "demo-senior",
    phone: "+919000000003",
    fakeName: "WardRound",
    vibe: "Final prof",
    streakDays: 12,
    banned: false,
  },
  {
    uid: "demo-banned",
    phone: "+919000000005",
    fakeName: "MutedOne",
    vibe: "",
    streakDays: 1,
    banned: true,
  },
  {
    uid: "demo-owner",
    phone: "+919000000006",
    fakeName: "CampusDesk",
    vibe: "On call",
    streakDays: 20,
    banned: false,
    admin: true,
  },
];

async function upsertAuthUser(user) {
  try {
    await auth.deleteUser(user.uid);
  } catch (_) {}
  await auth.createUser({
    uid: user.uid,
    phoneNumber: user.phone,
    displayName: user.fakeName,
  });
  if (user.admin) {
    await auth.setCustomUserClaims(user.uid, { admin: true });
  }
}

async function seed() {
  for (const user of users) {
    await upsertAuthUser(user);
    const key = user.fakeName.toLowerCase();
    await db.collection("users").doc(user.uid).set({
      fakeName: user.fakeName,
      fakeNameKey: key,
      alertsOn: true,
      banned: user.banned,
      shadowBanned: false,
      latchChitchat: false,
      latchConfessions: false,
      createdAt: minutesAgo(60 * 24 * 40),
      vibe: user.vibe,
      lastSeen: now,
      streakDays: user.streakDays,
      lastActiveDate: istDateKey(),
      lastStreakDate: istDateKey(),
    });
    await db.collection("names").doc(key).set({ uid: user.uid });
    await db.collection("private").doc(user.uid).set({ phone: user.phone });
  }

  await db.collection("rooms").doc("chitchats").set({
    pinnedText: "Night duty folks: library closes at 11. Keep the ward quiet.",
    updatedAt: minutesAgo(8),
  });
  await db.collection("rooms").doc("after_hours").set({
    pinnedText: "After Hours is open. Everything here disappears at sunrise.",
    updatedAt: minutesAgo(4),
  });
  await db.collection("rooms").doc("confessions").set({
    updatedAt: minutesAgo(12),
  });

  const chats = [
    ["m1", "demo-friend", "ChaiWala", 3, "Anyone else still in the anatomy lab?", 42],
    ["m2", "demo-senior", "WardRound", 12, "Bring the bone box back before 9.", 36],
    ["m3", "demo-student", "NightOwl", 6, "On my way. Saved you a seat by the window.", 28],
    ["m4", "demo-friend", "ChaiWala", 3, "Canteen has ginger chai again.", 14],
    ["m5", "demo-student", "NightOwl", 6, "Need that after the pharmacology viva.", 6],
  ];
  for (const [id, senderId, senderName, streak, text, ago] of chats) {
    await db.collection("rooms").doc("chitchats").collection("messages").doc(id).set({
      senderId,
      senderName,
      senderStreak: streak,
      text,
      createdAt: minutesAgo(ago),
      reactions: ago === 14 ? { "🔥": ["demo-student"] } : {},
    });
  }
  await db
    .collection("rooms")
    .doc("chitchats")
    .collection("messages")
    .doc("m4")
    .collection("thread_replies")
    .doc("tr1")
    .set({
      parentMessageId: "m4",
      uid: "demo-student",
      senderName: "NightOwl",
      text: "Save me one if the queue is short.",
      createdAt: minutesAgo(10),
    });

  const night = [
    ["n1", "demo-senior", "WardRound", "Can't sleep. Revising brachial plexus again."],
    ["n2", "demo-student", "NightOwl", "Same. Hostel corridor is finally quiet."],
    ["n3", "demo-friend", "ChaiWala", "Canteen shutter is down. Night mess still has maggi."],
  ];
  for (const [id, senderId, senderName, text] of night) {
    await db.collection("rooms").doc("after_hours").collection("messages").doc(id).set({
      senderId,
      senderName,
      senderStreak: 4,
      text,
      createdAt: minutesAgo(id === "n1" ? 18 : 9),
    });
  }

  await db.collection("prompts").doc("current").set({
    dateKey: new Date().toISOString().slice(0, 10),
    question: "What is one unspoken rule every GMCS student learns in the first month?",
  });

  const posts = [
    {
      id: "post-canteen",
      text: "The person who returned my stethoscope to the canteen counter — thank you. I owe you a chai.",
      tag: "tea",
      relateCount: 18,
      replyCount: 2,
      ago: 50,
    },
    {
      id: "post-hostel",
      text: "Hostel Wi-Fi died right as the surgery lecture recording started. We watched it on one phone.",
      tag: "rant",
      relateCount: 27,
      replyCount: 1,
      ago: 90,
    },
    {
      id: "post-exam",
      text: "If you are sitting for the anatomy spotters tomorrow, the bone markings on the skull tray are the ones people miss.",
      tag: "hot_take",
      relateCount: 11,
      replyCount: 0,
      ago: 140,
    },
    {
      id: "post-night",
      text: "Whoever left the kettle on in the hostel pantry — the whole floor smelled like burnt milk until 1 am.",
      tag: "late_night",
      relateCount: 9,
      replyCount: 0,
      ago: 22,
    },
  ];
  for (const post of posts) {
    await db.collection("rooms").doc("confessions").collection("posts").doc(post.id).set({
      text: post.text,
      tag: post.tag,
      relateCount: post.relateCount,
      replyCount: post.replyCount,
      createdAt: minutesAgo(post.ago),
      reactions: { "❤️": ["demo-friend"] },
      shadow: false,
    });
    await db.collection("authors").doc(post.id).set({
      authorId: "demo-friend",
      fakeName: "ChaiWala",
    });
  }
  await db
    .collection("rooms")
    .doc("confessions")
    .collection("posts")
    .doc("post-canteen")
    .collection("replies")
    .doc("r1")
    .set({
      text: "That was me. Glad it got back to you.",
      createdAt: minutesAgo(40),
      reactions: {},
      shadow: false,
    });
  await db
    .collection("rooms")
    .doc("confessions")
    .collection("posts")
    .doc("post-canteen")
    .collection("replies")
    .doc("r2")
    .set({
      text: "Campus restores my faith some days.",
      createdAt: minutesAgo(32),
      reactions: {},
      shadow: false,
    });
  await db.collection("replyAuthors").doc("r1").set({
    authorId: "demo-student",
    fakeName: "NightOwl",
    postId: "post-canteen",
  });

  await db.collection("polls").doc("poll-confess").set({
    scope: "confessions",
    question: "Hardest first-prof subject?",
    options: ["Anatomy", "Physiology", "Biochemistry"],
    counts: [22, 11, 8],
    totalVotes: 41,
    createdByName: "NightOwl",
    createdAt: minutesAgo(55),
  });
  await db.collection("polls").doc("poll-chai").set({
    scope: "chitchats",
    question: "Best post-lecture stop?",
    options: ["Canteen chai", "Library stairs", "Hostel mess"],
    counts: [14, 6, 9],
    totalVotes: 29,
    createdByName: "WardRound",
    createdAt: minutesAgo(70),
  });

  const cid = "demo-friend_demo-student_0";
  await db.collection("conversations").doc(cid).set({
    members: ["demo-friend", "demo-student"],
    gen: 0,
    burnPolicy: "off",
  });
  const dms = [
    ["d1", "demo-friend", "ChaiWala", "demo-student", "You free after the 4 pm lecture?", 25],
    ["d2", "demo-student", "NightOwl", "demo-friend", "Yes. Meet at the canteen steps.", 18],
    ["d3", "demo-friend", "ChaiWala", "demo-student", "I'll bring the physiology notes.", 11],
  ];
  for (const [id, senderId, senderName, recipientId, text, ago] of dms) {
    await db.collection("conversations").doc(cid).collection("messages").doc(id).set({
      senderId,
      senderName,
      recipientId,
      text,
      createdAt: minutesAgo(ago),
      reactions: {},
    });
  }
  await db.collection("inbox").doc("demo-student").collection("peers").doc("demo-friend").set({
    fakeName: "ChaiWala",
    lastText: "I'll bring the physiology notes.",
    lastAt: minutesAgo(11),
    unread: 1,
    conversationId: cid,
    gen: 0,
    blocked: false,
  });
  await db.collection("inbox").doc("demo-friend").collection("peers").doc("demo-student").set({
    fakeName: "NightOwl",
    lastText: "I'll bring the physiology notes.",
    lastAt: minutesAgo(11),
    unread: 0,
    conversationId: cid,
    gen: 0,
    blocked: false,
  });
  await db.collection("inbox").doc("demo-student").collection("peers").doc("demo-senior").set({
    fakeName: "WardRound",
    lastText: "Spotters start at 8. Don't be late.",
    lastAt: minutesAgo(80),
    unread: 0,
    conversationId: "demo-senior_demo-student_0",
    gen: 0,
    blocked: false,
  });
  await db.collection("conversations").doc("demo-senior_demo-student_0").set({
    members: ["demo-senior", "demo-student"],
    gen: 0,
  });
  await db
    .collection("conversations")
    .doc("demo-senior_demo-student_0")
    .collection("messages")
    .doc("s1")
    .set({
      senderId: "demo-senior",
      senderName: "WardRound",
      recipientId: "demo-student",
      text: "Spotters start at 8. Don't be late.",
      createdAt: minutesAgo(80),
    });

  // 32-byte demo public keys, not real secrets. Enough for the safety-number screen.
  await db.collection("e2ee_keys").doc("demo-friend").set({
    publicKeyBase64: Buffer.alloc(32, 7).toString("base64"),
    keyVersion: 1,
    updatedAt: now,
  });
  await db.collection("e2ee_keys").doc("demo-student").set({
    publicKeyBase64: Buffer.alloc(32, 3).toString("base64"),
    keyVersion: 1,
    updatedAt: now,
  });

  await db.collection("amas").doc("ama-surgery").set({
    hostUid: "demo-senior",
    hostName: "WardRound",
    title: "Ask a final-year about surgery postings",
    answeredCount: 1,
    createdAt: minutesAgo(120),
    expiresAt: hoursFromNow(18),
  });
  await db.collection("amas").doc("ama-surgery").collection("questions").doc("q1").set({
    question: "How do you stay awake on a 24-hour call?",
    answered: true,
    answerText: "Short walks between cases, and never skip the 2 am chai.",
    createdAt: minutesAgo(100),
    authorId: "demo-student",
  });
  await db.collection("amas").doc("ama-surgery").collection("questions").doc("q2").set({
    question: "Which ward teaches suturing best?",
    answered: false,
    answerText: "",
    createdAt: minutesAgo(40),
    authorId: "demo-friend",
  });
  await db.collection("amas").doc("ama-pharma").set({
    hostUid: "demo-friend",
    hostName: "ChaiWala",
    title: "Pharmacology viva — ask the scary ones",
    answeredCount: 1,
    createdAt: minutesAgo(70),
    expiresAt: hoursFromNow(20),
  });
  await db.collection("amas").doc("ama-pharma").collection("questions").doc("q1").set({
    question: "How do you remember autonomic drug contraindications?",
    answered: true,
    answerText: "Group them by receptor, then say the opposite effect out loud.",
    createdAt: minutesAgo(50),
    authorId: "demo-student",
  });

  await db.collection("spot_checkins").doc("demo-friend").set({
    uid: "demo-friend",
    spotId: "canteen",
    vibe: "Chai break",
    checkedInAt: minutesAgo(20),
    expiresAt: hoursFromNow(1.5),
  });
  await db.collection("spot_checkins").doc("demo-senior").set({
    uid: "demo-senior",
    spotId: "library",
    vibe: "Silent revision",
    checkedInAt: minutesAgo(35),
    expiresAt: hoursFromNow(1),
  });
  await db.collection("spot_checkins").doc("demo-student").set({
    uid: "demo-student",
    spotId: "canteen",
    vibe: "Between lectures",
    checkedInAt: minutesAgo(8),
    expiresAt: hoursFromNow(1.8),
  });

  await db.collection("popup_rooms").doc("popup-physio").set({
    title: "Physiology viva swap",
    topicTag: "Clinical Postings",
    description: "Drop the questions your batch is getting stuck on.",
    creatorUid: "demo-senior",
    creatorName: "WardRound",
    createdAt: minutesAgo(90),
    expiresAt: hoursFromNow(16),
    memberCount: 7,
    messageCount: 3,
    isPinnedByOwner: true,
    archived: false,
  });
  await db.collection("popup_rooms").doc("popup-hostel").set({
    title: "Hostel fest playlist",
    topicTag: "Fest & Events",
    description: "Drop songs for Saturday night on the lawn.",
    creatorUid: "demo-friend",
    creatorName: "ChaiWala",
    createdAt: minutesAgo(40),
    expiresAt: hoursFromNow(20),
    memberCount: 11,
    messageCount: 2,
    isPinnedByOwner: false,
    archived: false,
  });
  await db.collection("popup_rooms").doc("popup-hostel").collection("messages").doc("h1").set({
    uid: "demo-friend",
    senderName: "ChaiWala",
    text: "Need one slow song after the anatomy playlist.",
    createdAt: minutesAgo(18),
  });
  await db.collection("popup_rooms").doc("popup-exam").set({
    title: "Spotters panic room",
    topicTag: "Exam Panic",
    description: "Last-minute bone markings and slide labels.",
    creatorUid: "demo-student",
    creatorName: "NightOwl",
    createdAt: minutesAgo(25),
    expiresAt: hoursFromNow(12),
    memberCount: 5,
    messageCount: 1,
    isPinnedByOwner: false,
    archived: false,
  });
  await db.collection("popup_rooms").doc("popup-exam").collection("messages").doc("e1").set({
    uid: "demo-student",
    senderName: "NightOwl",
    text: "Skull tray: supraorbital notch, not the foramen.",
    createdAt: minutesAgo(12),
  });
  const popupMsgs = [
    ["p1", "demo-senior", "WardRound", "Start with cardiac cycle. They always ask preload.", 40],
    ["p2", "demo-friend", "ChaiWala", "Anyone have the renal clearance derivation?", 22],
    ["p3", "demo-student", "NightOwl", "I wrote it out. Sharing after rounds.", 8],
  ];
  for (const [id, uid, senderName, text, ago] of popupMsgs) {
    await db.collection("popup_rooms").doc("popup-physio").collection("messages").doc(id).set({
      uid,
      senderName,
      text,
      createdAt: minutesAgo(ago),
    });
  }

  await db.collection("voice_rooms").doc("chai-night").collection("participants").doc("demo-student").delete().catch(() => {});
  await db.collection("voice_rooms").doc("chai-ward").set({
    title: "Post-ward chai",
    vibeTag: "Hostel Stories",
    hostUid: "demo-friend",
    hostName: "ChaiWala",
    createdAt: minutesAgo(12),
    speakerCount: 1,
    listenerCount: 2,
    maxSpeakers: 8,
    isLive: true,
    isLocked: false,
  });
  await db.collection("voice_rooms").doc("chai-ward").collection("participants").doc("demo-friend").set({
    fakeName: "ChaiWala",
    role: "host",
    isMuted: false,
    handRaised: false,
    speakingLevel: 0.2,
    joinedAt: minutesAgo(12),
  });
  await db.collection("voice_rooms").doc("chai-night").set({
    title: "Midnight chai debrief",
    vibeTag: "Late Night Chai",
    hostUid: "demo-senior",
    hostName: "WardRound",
    createdAt: minutesAgo(25),
    speakerCount: 2,
    listenerCount: 1,
    maxSpeakers: 8,
    isLive: true,
    isLocked: false,
  });
  const parts = [
    ["demo-senior", "WardRound", "host", false, false],
    ["demo-friend", "ChaiWala", "speaker", false, false],
    ["demo-listener", "NightDesk", "listener", true, true],
  ];
  for (const [uid, fakeName, role, isMuted, handRaised] of parts) {
    await db.collection("voice_rooms").doc("chai-night").collection("participants").doc(uid).set({
      fakeName,
      role,
      isMuted,
      handRaised,
      speakingLevel: role === "speaker" ? 0.4 : 0,
      joinedAt: minutesAgo(20),
    });
  }

  await db.collection("karma_profiles").doc("demo-student").set({
    points: 86,
    confessionRelates: 14,
    helpfulReplies: 9,
    amasHosted: 1,
    unlockedIds: ["ring_ember"],
    equippedRingId: "ring_ember",
    updatedAt: now,
  });

  await db.collection("notes_vault").doc("note-brachial").set({
    subject: "Anatomy",
    profYear: "1st Prof",
    title: "Brachial plexus in one page",
    contentSummary:
      "Roots, trunks, divisions, cords, branches. Remember the mantra and the three cords around the axillary artery.",
    uploaderUid: "demo-senior",
    uploaderName: "WardRound",
    upvotes: 21,
    upvoterUids: ["demo-student", "demo-friend"],
    createdAt: minutesAgo(200),
    isPyq: false,
  });
  await db.collection("notes_vault").doc("note-pharma").set({
    subject: "Pharmacology",
    profYear: "2nd Prof",
    title: "Autonomic drugs viva traps",
    contentSummary:
      "Atropine blocks muscarinic effects. Know the difference between physostigmine and neostigmine before the viva.",
    uploaderUid: "demo-friend",
    uploaderName: "ChaiWala",
    upvotes: 13,
    upvoterUids: ["demo-student"],
    createdAt: minutesAgo(160),
    isPyq: true,
  });
  await db.collection("notes_vault").doc("note-physio").set({
    subject: "Physiology",
    profYear: "1st Prof",
    title: "Cardiac cycle one-pager",
    contentSummary:
      "Isovolumetric contraction, ejection, isovolumetric relaxation, filling. Mark where the valves open.",
    uploaderUid: "demo-student",
    uploaderName: "NightOwl",
    upvotes: 8,
    upvoterUids: ["demo-friend"],
    createdAt: minutesAgo(90),
    isPyq: false,
  });

  await db.collection("campus_listings").doc("list-gray").set({
    kind: "buySell",
    title: "Gray's Anatomy, 41st edition",
    description: "Light pencil marks in the upper limb chapter. Pickup near the library.",
    category: "Textbooks",
    priceInr: 900,
    sellerUid: "demo-friend",
    sellerName: "ChaiWala",
    createdAt: minutesAgo(300),
    resolved: false,
    locationHint: "Library steps",
  });
  await db.collection("campus_listings").doc("list-scope").set({
    kind: "lostFound",
    title: "Black stethoscope, left ear tip loose",
    description: "Found outside lecture hall 2 after the pathology class.",
    category: "Stethoscope & Kit",
    priceInr: 0,
    sellerUid: "demo-senior",
    sellerName: "WardRound",
    createdAt: minutesAgo(70),
    resolved: false,
    locationHint: "Lecture hall 2",
  });
  await db.collection("campus_listings").doc("list-apron").set({
    kind: "buySell",
    title: "White coat, size M, barely worn",
    description: "Name tag removed. Pickup at the hostel gate after 6 pm.",
    category: "Aprons & Scrubs",
    priceInr: 350,
    sellerUid: "demo-student",
    sellerName: "NightOwl",
    createdAt: minutesAgo(180),
    resolved: false,
    locationHint: "Hostel gate",
  });
  await db.collection("campus_listings").doc("list-id").set({
    kind: "lostFound",
    title: "College ID card, Night batch",
    description: "Found near the library issue counter. Photo is covered.",
    category: "ID Card / Keys",
    priceInr: 0,
    sellerUid: "demo-friend",
    sellerName: "ChaiWala",
    createdAt: minutesAgo(35),
    resolved: false,
    locationHint: "Library counter",
  });

  const week = istWeekKey();
  const leaders = [
    ["demo-senior", "WardRound", 540, 4, 48000],
    ["demo-student", "NightOwl", 490, 3, 62000],
    ["demo-friend", "ChaiWala", 410, 2, 71000],
  ];
  for (const [uid, fakeName, bestScore, totalPlayed, fastestMs] of leaders) {
    await db.collection("quiz_leaderboard").doc(`${week}_${uid}`).set({
      uid,
      fakeName,
      weekKey: week,
      bestScore,
      fastestMs,
      totalPlayed,
    });
  }

  await db.collection("time_capsules").doc("cap-open").set({
    milestoneTitle: "After first prof",
    message: "If you are reading this, you survived the anatomy viva. Go eat something warm.",
    authorUid: "demo-friend",
    unlockAt: minutesAgo(60 * 24),
    createdAt: minutesAgo(60 * 24 * 40),
    reactionsCount: 5,
    notified: true,
  });
  await db.collection("time_capsules").doc("cap-mine").set({
    milestoneTitle: "Internship day",
    message: "NightOwl, remember why you stayed up for the first ward night.",
    authorUid: "demo-student",
    unlockAt: daysFromNow(40),
    createdAt: minutesAgo(30),
    reactionsCount: 0,
    notified: false,
  });
  await db.collection("time_capsules").doc("cap-fest").set({
    milestoneTitle: "Fest night",
    message: "Save a seat on the lawn. We said we would watch the last song together.",
    authorUid: "demo-senior",
    unlockAt: daysFromNow(12),
    createdAt: minutesAgo(80),
    reactionsCount: 2,
    notified: false,
  });

  await db.collection("users").doc("demo-student").collection("crushes").doc("c1").set({
    targetHash: "demo-hash-not-a-real-secret",
    targetDisplayHint: "W***d",
    createdAt: minutesAgo(400),
    matched: true,
    matchId: "match-1",
    matchedFakeName: "WardRound",
  });
  await db.collection("crush_matches").doc("match-1").set({
    uids: ["demo-student", "demo-senior"],
    matchedAt: minutesAgo(200),
    revealedByUids: ["demo-student"],
  });

  await db.collection("stats").doc("overview").set({
    totalUsers: 5,
    totalChitchats: 5,
    totalConfessions: 4,
    totalDms: 4,
  });
  await db.collection("reports").doc("rep1").set({
    kind: "message",
    targetId: "demo-banned",
    postId: "",
    preview: "Repeated invite links in chitchats",
    createdAt: minutesAgo(15),
  });
  await db.collection("auditLogs").doc("a1").set({
    action: "MUTE",
    targetUid: "demo-banned",
    targetName: "MutedOne",
    detail: "Muted after repeated spam reports.",
    createdAt: minutesAgo(12),
  });

  console.log("Seeded demo campus data for", PROJECT_ID);
  console.log("Demo student phone: 9000000001");
  console.log("Banned demo phone: 9000000005");
  console.log("Owner demo phone: 9000000006");
  console.log("New-student phone (no profile): 9000000004");
}

seed().catch((err) => {
  console.error(err);
  process.exit(1);
});
