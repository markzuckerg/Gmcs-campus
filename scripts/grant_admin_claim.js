/**
 * One-off admin bootstrap script (replaces hardcoded owner phone PII in source).
 * Usage: GOOGLE_APPLICATION_CREDENTIALS=serviceAccount.json node scripts/grant_admin_claim.js <UID>
 */
const admin = require("firebase-admin");

const uid = process.argv[2];
if (!uid) {
  console.error("Usage: node scripts/grant_admin_claim.js <FIREBASE_AUTH_UID>");
  process.exit(1);
}

admin.initializeApp();
admin
  .auth()
  .setCustomUserClaims(uid, { admin: true })
  .then(() => {
    console.log(`Granted { admin: true } custom claim to UID: ${uid}`);
    process.exit(0);
  })
  .catch((err) => {
    console.error("Failed to set admin claim:", err);
    process.exit(1);
  });
