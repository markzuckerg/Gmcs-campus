/**
 * Captures phone-sized screenshots of the running Flutter web app.
 * Expects the web build on http://127.0.0.1:4173 and seeded emulators.
 *
 *   node scripts/capture_screenshots.mjs
 */
import { createRequire } from "node:module";
import fs from "node:fs";
import path from "node:path";

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_CORE || "playwright-core");

const BASE = process.env.GMCS_WEB_URL || "http://127.0.0.1:4173/";
const OUT = path.resolve("screenshots");
const CHROME = process.env.CHROME_PATH || "/usr/local/bin/google-chrome";

fs.mkdirSync(OUT, { recursive: true });

const browser = await chromium.launch({
  executablePath: CHROME,
  headless: true,
  args: ["--no-sandbox", "--disable-dev-shm-usage", "--enable-unsafe-swiftshader"],
});

async function freshPage() {
  const context = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 1,
  });
  const page = await context.newPage();
  page.setDefaultTimeout(20000);
  await page.goto(BASE, { waitUntil: "domcontentloaded" });
  await hideBanner(page);
  return { context, page };
}

async function hideBanner(page) {
  await page.addStyleTag({
    content:
      ".firebase-emulator-warning{display:none!important} body{margin:0}",
  }).catch(() => {});
}

async function shot(page, name) {
  await hideBanner(page);
  await page.waitForTimeout(700);
  const file = path.join(OUT, `${name}.png`);
  await page.screenshot({ path: file });
  console.log("saved", file);
}

async function waitText(page, text) {
  await page.getByText(text, { exact: false }).first().waitFor({ timeout: 25000 });
}

async function clickText(page, text) {
  const target = page.getByText(text, { exact: false }).first();
  await target.scrollIntoViewIfNeeded().catch(() => {});
  await target.click();
  await page.waitForTimeout(900);
}

async function back(page) {
  const btn = page.getByRole("button", { name: "Back" });
  if (await btn.count()) {
    await btn.first().click();
  } else {
    await page.keyboard.press("Escape");
  }
  await page.waitForTimeout(700);
}

async function latestCode(phone) {
  const res = await fetch(
    "http://127.0.0.1:9099/emulator/v1/projects/demo-gmcs/verificationCodes",
  );
  const body = await res.json();
  const matches = (body.verificationCodes || []).filter((c) =>
    String(c.phoneNumber).endsWith(phone),
  );
  if (!matches.length) throw new Error(`No OTP for ${phone}`);
  return matches[matches.length - 1].code;
}

async function acceptTerms(page) {
  await waitText(page, "House rules");
  await page.getByRole("button", { name: "I agree" }).click();
  await waitText(page, "Send OTP");
}

async function sendOtp(page, phone) {
  const box = page.getByRole("textbox").first();
  await box.click();
  await box.fill(phone);
  await page.getByRole("button", { name: "Send OTP" }).click();
  await page.getByRole("textbox", { name: "6-digit OTP" }).waitFor();
}

async function verifyOtp(page, phone) {
  const code = await latestCode(phone);
  const box = page.getByRole("textbox", { name: "6-digit OTP" });
  await box.click();
  await box.fill("");
  await box.pressSequentially(code, { delay: 40 });
  const verify = page.getByRole("button", { name: "Verify" });
  if (await verify.count()) {
    await verify.click().catch(() => {});
  }
  await page.waitForTimeout(1500);
}

async function signIn(page, phone) {
  await acceptTerms(page);
  await sendOtp(page, phone);
  await verifyOtp(page, phone);
}

async function dismissIntro(page) {
  const explore = page.getByRole("button", { name: "Explore v5.0" });
  try {
    await explore.waitFor({ timeout: 8000 });
    await shot(page, "v5_intro");
    await explore.click();
    await page.waitForTimeout(600);
  } catch {
    // Intro already dismissed for this browser profile.
  }
}

// --- Onboarding states -------------------------------------------------------
{
  const { context, page } = await freshPage();
  await waitText(page, "House rules");
  await shot(page, "terms");
  await acceptTerms(page);
  await shot(page, "phone");
  await sendOtp(page, "9000000004");
  await shot(page, "otp");
  await verifyOtp(page, "9000000004");
  await waitText(page, "Pick a fake name");
  await shot(page, "name");
  await context.close();
}

{
  const { context, page } = await freshPage();
  await signIn(page, "9000000005");
  await waitText(page, "This number is banned.");
  await shot(page, "banned");
  await context.close();
}

{
  const { context, page } = await freshPage();
  await acceptTerms(page);
  await sendOtp(page, "9000000001");
  await verifyOtp(page, "9000000001");
  await page.waitForTimeout(250);
  await shot(page, "boot");
  await dismissIntro(page);
  await waitText(page, "Signed in as NightOwl");
  await shot(page, "home");
  await page.mouse.wheel(0, 900);
  await page.waitForTimeout(500);
  await shot(page, "home_v5_hub");
  await page.mouse.wheel(0, 900);
  await page.waitForTimeout(500);
  await shot(page, "home_v6_hub");
  await page.mouse.wheel(0, -2000);
  await page.waitForTimeout(400);

  await clickText(page, "Anonymous chitchats");
  await waitText(page, "Anyone else still in the anatomy lab?");
  await shot(page, "chitchat");
  await back(page);

  await clickText(page, "After Hours");
  await page.waitForTimeout(1200);
  await shot(page, "after_hours");
  await back(page);

  await clickText(page, "Chat with your college stranger");
  await waitText(page, "ChaiWala");
  await shot(page, "strangers");
  await clickText(page, "ChaiWala");
  await waitText(page, "I'll bring the physiology notes.");
  await shot(page, "dm");
  await page.getByRole("button", { name: "E2EE safety number" }).click();
  await waitText(page, "E2EE Safety Number");
  await shot(page, "safety_number");
  await page.getByRole("button", { name: "Close" }).click().catch(async () => {
    await page.keyboard.press("Escape");
  });
  await back(page);
  await back(page);

  await clickText(page, "Confessions & Polls");
  await waitText(page, "2 replies");
  await shot(page, "confessions");
  await page.getByRole("button", { name: /Polls/ }).click();
  await page.waitForTimeout(900);
  await shot(page, "confession_polls");
  await page.getByRole("button", { name: "Confessions", exact: true }).click();
  await page.waitForTimeout(700);
  await clickText(page, "2 replies");
  await waitText(page, "Replies");
  await page.waitForTimeout(800);
  await shot(page, "confession_replies");
  await back(page);
  await back(page);

  await clickText(page, "Hot Seat AMAs");
  await page.getByRole("button", { name: "Back" }).waitFor();
  await page.waitForTimeout(1200);
  await shot(page, "ama_feed");
  await page.mouse.click(195, 220);
  await page.waitForTimeout(1200);
  await shot(page, "ama_detail");
  await back(page);
  await back(page);

  await page.mouse.wheel(0, 700);
  await clickText(page, "Chai Table Audio");
  await waitText(page, "Midnight chai debrief");
  await shot(page, "chai_table_lobby");
  await page.getByText("Midnight chai debrief").click({ force: true });
  try {
    await page.getByText("Leave", { exact: true }).waitFor({ timeout: 12000 });
  } catch {
    await page.waitForTimeout(2000);
  }
  await shot(page, "chai_table_stage");
  const leave = page.getByText("Leave", { exact: true });
  if (await leave.count()) await leave.first().click();
  else await back(page);
  await page.waitForTimeout(600);
  await back(page);

  await clickText(page, "Crush Radar");
  await page.waitForTimeout(1200);
  await shot(page, "crush_radar");
  await back(page);

  await clickText(page, "Campus Pulse Heatmap");
  await waitText(page, "Campus Pulse");
  await page.waitForTimeout(1000);
  await shot(page, "campus_pulse");
  await back(page);

  await clickText(page, "Pop-Up 24h Rooms");
  await page.getByRole("button", { name: "Back" }).waitFor();
  await page.waitForTimeout(1200);
  await shot(page, "popup_rooms");
  await page.mouse.click(195, 240);
  await page.waitForTimeout(1200);
  await shot(page, "popup_room_chat");
  await back(page);
  await back(page);

  await clickText(page, "Campus Karma & Vault");
  await page.waitForTimeout(1000);
  await shot(page, "karma_vault");
  await back(page);

  await page.mouse.wheel(0, 800);
  await clickText(page, "Notes & Viva PYQ Vault");
  await page.getByRole("button", { name: "Back" }).waitFor();
  await page.waitForTimeout(1200);
  await shot(page, "notes_vault");
  await back(page);

  await clickText(page, "75% Bunk Calculator");
  await page.waitForTimeout(800);
  await shot(page, "attendance");
  await back(page);

  await clickText(page, "Campus Buy/Sell & Lost-Found");
  await page.waitForTimeout(1000);
  await shot(page, "marketplace");
  await back(page);

  await clickText(page, "Midnight Quiz Duel");
  await waitText(page, "Start 2-Min Duel");
  await shot(page, "quiz");
  await page.getByRole("button", { name: "Start 2-Min Duel" }).click();
  await page.waitForTimeout(800);
  await shot(page, "quiz_question");
  await back(page);

  await clickText(page, "Campus Time Capsule");
  await page.waitForTimeout(1200);
  await shot(page, "time_capsule");
  await back(page);

  await page.mouse.wheel(0, 600);
  await clickText(page, "Profile & Themes");
  await waitText(page, "NightOwl");
  await shot(page, "profile");
  await clickText(page, "Privacy Lock, Decoy PIN & Smart Push");
  await waitText(page, "Privacy & Smart Push");
  await shot(page, "privacy_settings");
  await back(page);
  await back(page);
  await context.close();
}

{
  const { context, page } = await freshPage();
  await signIn(page, "9000000006");
  await dismissIntro(page);
  await waitText(page, "Owner Command Center");
  await shot(page, "home_owner");
  await clickText(page, "Owner Command Center");
  await page.waitForTimeout(1200);
  await shot(page, "owner_dashboard");
  await context.close();
}

await browser.close();
console.log("done");
